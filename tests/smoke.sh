#!/bin/bash
# Checks the sandbox contract (CONTRACT.md) from inside a running image.
# Installed in every image as /usr/local/bin/sandbox-smoke; run it with
#     bin/sandbox check MACHINE
#
# Exit status 0 when every required check passes. A WARN does not fail: it
# names something the host has to provide at `docker run` time (a GPU, a
# large /dev/shm) rather than the image.
set -uo pipefail

fails=0
pass() { printf 'ok    %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1"; fails=$((fails + 1)); }
warn() { printf 'WARN  %s\n' "$1"; }
check() { local what="$1"; shift; if "$@" >/dev/null 2>&1; then pass "${what}"; else fail "${what}"; fi; }

machine="${AGENTICON_SANDBOX_MACHINE:-}"
case "${machine}" in
    gb10|gcc) pass "AGENTICON_SANDBOX_MACHINE=${machine}" ;;
    *) fail "AGENTICON_SANDBOX_MACHINE is '${machine}', expected gb10 or gcc"; machine=unknown ;;
esac

# --- Privilege: the container is the harness's security boundary ----------
if [ "$(id -u)" -ne 0 ]; then pass "runs as uid $(id -u), not root"; else fail "runs as root"; fi
if command -v sudo >/dev/null; then fail "sudo is installed"; else pass "no sudo"; fi
if [ -e "${HOME}/.ssh" ] && [ -n "$(ls -A "${HOME}/.ssh" 2>/dev/null)" ]; then
    fail "${HOME}/.ssh is not empty"
else
    pass "no ssh keys in ${HOME}/.ssh"
fi
if [ -S /var/run/docker.sock ]; then fail "docker socket is mounted"; else pass "no docker socket"; fi

# --- Tools the harness and build-icon.sh call ------------------------------
tools=(git make cmake python3 curl rsync tini mpirun)
if [ "${AGENTICON_SANDBOX_AGENTS:-1}" = 1 ]; then tools+=(claude opencode); else warn "built without agent CLIs (INSTALL_AGENTS=0)"; fi
for tool in "${tools[@]}"; do
    check "${tool} on PATH" command -v "${tool}"
done
check "python3 is /opt/venv" test "$(command -v python3)" = /opt/venv/bin/python3
check "python imports numpy xarray zarr netCDF4 yaml jinja2" \
    python3 -c 'import numpy, xarray, zarr, netCDF4, yaml, jinja2'
check "git rewrites gitlab.dkrz.de ssh to https" \
    test "$(git config --get url.https://gitlab.dkrz.de/.insteadof)" = "git@gitlab.dkrz.de:"

# --- The machine profile's compilers and libraries -------------------------
case "${machine}" in
    gcc)
        for tool in mpicc mpicxx mpif90 gfortran nc-config nf-config; do
            check "${tool} on PATH" command -v "${tool}"
        done
        fc=mpif90
        fflags="$(nf-config --fflags 2>/dev/null)"
        flibs="$(nf-config --flibs 2>/dev/null)"
        ;;
    gb10)
        for tool in nvfortran nvc nvc++ mpifort mpicc nc-config; do
            check "${tool} on PATH" command -v "${tool}"
        done
        check "NVHPC_ROOT ${NVHPC_ROOT:-unset} exists" test -d "${NVHPC_ROOT:-/nonexistent}"
        check "CUDA_HOME has targets/" test -d "${CUDA_HOME:-/nonexistent}/targets"
        check "netcdf.mod in ${NETCDFF_ROOT:-unset}" test -f "${NETCDFF_ROOT:-/nonexistent}/include/netcdf.mod"
        fc=mpifort
        fflags="-I${NETCDFF_ROOT:-}/include"
        flibs="-L${NETCDFF_ROOT:-}/lib -lnetcdff -L$(nc-config --libdir 2>/dev/null) -lnetcdf"
        ;;
esac

# --- Compile and run: Fortran + NetCDF-Fortran + MPI, two ranks ------------
if [ "${machine}" != unknown ]; then
    work="$(mktemp -d)"
    cat > "${work}/hello.f90" <<'F90'
program hello
  use mpi
  use netcdf
  implicit none
  integer :: ierr, rank, size
  call MPI_Init(ierr)
  call MPI_Comm_rank(MPI_COMM_WORLD, rank, ierr)
  call MPI_Comm_size(MPI_COMM_WORLD, size, ierr)
  if (rank == 0) print '(a,i0,2a)', 'ranks=', size, ' netcdf=', trim(nf90_inq_libvers())
  call MPI_Finalize(ierr)
end program hello
F90
    # shellcheck disable=SC2086  # flags are word lists
    if (cd "${work}" && ${fc} ${fflags} -o hello hello.f90 ${flibs}) >"${work}/build.log" 2>&1; then
        pass "${fc} compiles Fortran using mpi and netcdf"
        if out="$(cd "${work}" && mpirun -n 2 ./hello 2>&1)" && grep -q 'ranks=2' <<<"${out}"; then
            pass "mpirun -n 2 runs it (${out//$'\n'/ })"
        else
            fail "mpirun -n 2 ./hello: ${out}"
        fi
    else
        fail "${fc} compile: $(tail -5 "${work}/build.log")"
    fi
    rm -rf "${work}"
fi

# --- What the host provides at run time ------------------------------------
shm_kb="$(df -k --output=size /dev/shm 2>/dev/null | tail -1 | tr -d ' ')"
if [ -n "${shm_kb}" ] && [ "${shm_kb}" -ge $((1024 * 1024)) ]; then
    pass "/dev/shm is $((shm_kb / 1024)) MB"
else
    warn "/dev/shm is ${shm_kb:-?} kB; start with --shm-size=8g (bin/sandbox run does)"
fi
if [ "${machine}" = gb10 ]; then
    if nvidia-smi -L >/dev/null 2>&1; then
        pass "GPU visible: $(nvidia-smi -L | head -1)"
    else
        warn "no GPU visible; start with --gpus all (bin/sandbox run does)"
    fi
fi
if [ -d /pool/data ]; then pass "/pool/data mounted"; else warn "/pool/data not mounted (sandbox run --pool DIR)"; fi

echo
if [ "${fails}" -eq 0 ]; then echo "sandbox ${machine}: contract holds"; else echo "sandbox ${machine}: ${fails} check(s) failed"; fi
exit $((fails > 0))
