# Sandbox contract

What [agenticon-harness](https://github.com/stibrew/agenticon-harness) may
rely on inside an `agenticon-sandbox:<machine>` image started with
`bin/sandbox run`. `tests/smoke.sh` (`bin/sandbox check MACHINE`) checks
every line marked *checked*.

## One image per machine profile

| Image | Harness profile (`solve.json` `icon.machine`) | Base | Arch |
|---|---|---|---|
| `agenticon-sandbox:gb10` | `tools/build_and_run_icon/machines/gb10` | `nvcr.io/nvidia/nvhpc:25.9-devel-cuda13.0-ubuntu24.04` | aarch64 |
| `agenticon-sandbox:gcc` | `tools/build_and_run_icon/machines/gcc` | `ubuntu:24.04` | x86_64, aarch64 |

`AGENTICON_SANDBOX_MACHINE` and the label `org.agenticon.sandbox.machine`
name the profile the image was built for (*checked*).

A new harness machine profile gets a new `images/<machine>/Dockerfile` and a
`case` branch in `tests/smoke.sh`. The machine's `configure`, `env.sh`, mkexp
environment and experiments stay in the harness.

## Paths

| Path | What | Access |
|---|---|---|
| `/work` | the harness clone (one task), the working directory | read-write |
| `/work/workspace/repo/icon` | the ICON checkout, when `run --icon` is given; else whatever the clone holds there. `solve.json`'s default `icon.source-dir` | read-write |
| `/pool/data` | ICON input pool, when `run --pool` is given; `ICON_INPUT_ROOT` points here | read-only |
| `/home/agent` | the agent's home: a named volume (`agenticon-sandbox-home`) that keeps the Claude Code and opencode logins between sessions. Never the host's home | read-write |
| `/opt/venv` | Python 3.12 venv, first on `PATH` | read-only |
| `/usr`, `/opt` | toolchain | read-only |

## User and privilege

- Runs as `agent`, uid/gid of the host user who built the image, so files
  written into `/work` belong to that user (*checked*: not root).
- No `sudo`, no sudoers rule (*checked*). No SSH keys (*checked*), no push
  credentials, no Docker socket (*checked*).
- `--cap-drop ALL`, `--security-opt no-new-privileges`.
- Environment variables reach the container only when named with
  `run --env NAME`, for that one session.

This is the "machine" layer of the harness's security model
(`docs/security.md`); the harness's guard and hard rules sit inside it.

## Tools

On `PATH` in every image (*checked*): `git`, `make`, `cmake`, `python3`
(`/opt/venv`, with numpy, xarray, zarr, netCDF4, PyYAML, jinja2), `curl`,
`rsync`, `tini`, `mpirun`, `claude`, `opencode`.

Per profile (*checked*, including a Fortran program that uses `mpi` and
`netcdf`, compiled and run on two ranks):

- **gcc**: `mpicc`, `mpicxx`, `mpif90`, `gfortran`, `nc-config`, `nf-config`
  from apt (OpenMPI, NetCDF-C/Fortran, HDF5 serial, eccodes, libfyaml,
  libxml2, BLAS/LAPACK).
- **gb10**: NVHPC 25.9 at `NVHPC_ROOT=/opt/nvidia/hpc_sdk/current`,
  `MPI_ROOT` its OpenMPI, `CUDA_HOME` the versioned CUDA 13.0 directory (has
  `targets/`), NetCDF-Fortran built with nvfortran in
  `NETCDFF_ROOT=/opt/netcdf-fortran`. These are the defaults
  `machines/gb10/configure` reads.

Git rewrites `git@gitlab.dkrz.de:` to https system-wide, so ICON's
submodules populate without a key (*checked*).

The agent CLIs are root-owned binaries with `DISABLE_AUTOUPDATER=1`:
rebuild the image to update them.

## What the host provides at `run`

`bin/sandbox run` adds these; a hand-written `docker run` must too.

- `--shm-size 8g`. Docker's 64 MB `/dev/shm` makes UCX segfault in
  `MPI_Init` (*warned* by the smoke test).
- `--gpus all` on gb10 (*warned*).
- `--add-host host.docker.internal:host-gateway`: the harness's opencode
  providers are `http://host.docker.internal:18080/v1` and `:18081/v1`, the
  host ends of the ssh tunnels to an [llm-ops](https://github.com/stibrew/llm-ops)
  gateway. The tunnels must listen on an address the container can reach
  (`ssh -L 0.0.0.0:18080:...`, or the docker bridge address), not only
  `127.0.0.1`.
- Network egress: the agent's model API, and at build time gitlab.dkrz.de
  (submodules, hiopy) and PyPI. ICON itself needs none at run time.
