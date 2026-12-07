# syntax=docker/dockerfile:1
#
# Sandbox for agenticon-harness machine profile `gb10`
# (tools/build_and_run_icon/machines/gb10): one NVIDIA GB10 (DGX Spark),
# atmosphere on the GPU and ocean on the CPU cores in one OpenMPI job,
# coupled through YAC. aarch64.
#
# Build from the repository root (bin/sandbox build gb10 does this):
#     docker build -f images/gb10/Dockerfile \
#         --build-arg AGENT_UID="$(id -u)" --build-arg AGENT_GID="$(id -g)" \
#         -t agenticon-sandbox:gb10 .
#
# The image provides the toolchain only. Building and running ICON is the
# harness's job (`icon build`, `icon run`, with machines/gb10/configure and
# its mkexp environment); CONTRACT.md lists what it may rely on here.
#
# Base: nvcr.io/nvidia/nvhpc *-devel-* carries nvfortran (ICON's OpenACC is
# nvfortran-specific), nvc/nvc++, CUDA and a CUDA-aware OpenMPI, for aarch64.
# CUDA 13 because the 12.9 toolkit does not target GB10; 25.9 is the SDK
# paired with CUDA 13.0.

ARG NVHPC_VERSION=25.9
ARG CUDA_VERSION=13.0
ARG UBUNTU_VERSION=24.04
FROM nvcr.io/nvidia/nvhpc:${NVHPC_VERSION}-devel-cuda${CUDA_VERSION}-ubuntu${UBUNTU_VERSION}

ARG NVHPC_VERSION
ARG CUDA_VERSION
ARG NETCDF_FORTRAN_VERSION=4.6.1
ARG NETCDF_FORTRAN_SHA256=b50b0c72b8b16b140201a020936aa8aeda5c79cf265c55160986cd637807a37a

SHELL ["/bin/bash", "-o", "pipefail", "-c"]
ENV DEBIAN_FRONTEND=noninteractive

# ICON's Ubuntu dependencies minus compilers and MPI (from the SDK), plus
# libfyaml and libxml2 for YAC. eccodes is left out: machines/gb10/configure
# does not enable GRIB output. NetCDF-Fortran cannot come from apt (its .mod
# files are gfortran's), so it is built below.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bzip2 ca-certificates cmake curl file git ksh less m4 make \
        numactl openssh-client perl pkg-config procps rsync tini unzip vim-tiny \
        libblas-dev liblapack-dev libfyaml-dev libhdf5-dev libnetcdf-dev libxml2-dev \
        python3 python3-dev python3-venv \
    && rm -rf /var/lib/apt/lists/*

# The SDK's install directory is architecture- and version-specific; resolve
# it once into the stable path machines/gb10/configure defaults to.
RUN set -eu; \
    case "$(uname -m)" in \
        aarch64) nvarch=Linux_aarch64 ;; \
        x86_64)  nvarch=Linux_x86_64 ;; \
        *) echo "unsupported architecture $(uname -m)" >&2; exit 1 ;; \
    esac; \
    test -d "/opt/nvidia/hpc_sdk/${nvarch}/${NVHPC_VERSION}"; \
    ln -s "${nvarch}/${NVHPC_VERSION}" /opt/nvidia/hpc_sdk/current

# CUDA_HOME is the versioned toolkit directory: the aggregate cuda/ has no
# targets/, and CMake's FindCUDAToolkit then fails with "Imported target
# CUDA::cudart includes non-existent path".
ENV NVHPC_ROOT=/opt/nvidia/hpc_sdk/current \
    MPI_ROOT=/opt/nvidia/hpc_sdk/current/comm_libs/mpi \
    CUDA_HOME=/opt/nvidia/hpc_sdk/current/cuda/${CUDA_VERSION} \
    NETCDFF_ROOT=/opt/netcdf-fortran
ENV PATH=${MPI_ROOT}/bin:${NETCDFF_ROOT}/bin:${PATH} \
    LD_LIBRARY_PATH=${NETCDFF_ROOT}/lib:${LD_LIBRARY_PATH}

RUN set -eu; \
    mkdir -p /tmp/nf && cd /tmp/nf; \
    curl -fsSLO "https://downloads.unidata.ucar.edu/netcdf-fortran/${NETCDF_FORTRAN_VERSION}/netcdf-fortran-${NETCDF_FORTRAN_VERSION}.tar.gz"; \
    echo "${NETCDF_FORTRAN_SHA256}  netcdf-fortran-${NETCDF_FORTRAN_VERSION}.tar.gz" | sha256sum --check --strict; \
    tar -xzf "netcdf-fortran-${NETCDF_FORTRAN_VERSION}.tar.gz"; \
    cd "netcdf-fortran-${NETCDF_FORTRAN_VERSION}"; \
    ./configure --prefix="${NETCDFF_ROOT}" --enable-shared --disable-static \
        CC=nvc FC=nvfortran F77=nvfortran \
        CFLAGS='-O2 -fPIC' FCFLAGS='-O2 -fPIC' FFLAGS='-O2 -fPIC' \
        CPPFLAGS="$(nc-config --cflags)" \
        LDFLAGS="-L$(nc-config --libdir)" LIBS='-lnetcdf'; \
    make -j"$(nproc)" && make install; \
    cd / && rm -rf /tmp/nf

COPY images/common/python-requirements.txt /tmp/python-requirements.txt
ENV VIRTUAL_ENV=/opt/venv
RUN python3 -m venv "${VIRTUAL_ENV}" \
    && "${VIRTUAL_ENV}/bin/pip" install --quiet --no-cache-dir --upgrade pip \
    && "${VIRTUAL_ENV}/bin/pip" install --quiet --no-cache-dir -r /tmp/python-requirements.txt \
    && rm /tmp/python-requirements.txt
ENV PATH=${VIRTUAL_ENV}/bin:${PATH}

# OpenMPI inside a one-node container:
#  - OPAL_PREFIX: the SDK's HPC-X Open MPI is relocated; without it every
#    diagnostic becomes "couldn't open the help file".
#  - rtc=^hwloc: memory binding fails in a container that cannot mbind and
#    warns on every launch; on one NUMA domain it is meaningless. Process
#    binding to cores is untouched.
#  - hcoll off: it wants an InfiniBand HCA and prints an error per rank per
#    communicator.
#  - oversubscribe: the harness sizes jobs from the core count.
ENV OPAL_PREFIX=/opt/nvidia/hpc_sdk/current/comm_libs/mpi \
    OMPI_MCA_rtc=^hwloc \
    OMPI_MCA_coll_hcoll_enable=0 \
    OMPI_MCA_rmaps_base_oversubscribe=1 \
    PRTE_MCA_rmaps_default_mapping_policy=:oversubscribe

# Runtime defaults from DKRZ's dolpung GPU configuration. UCX_TLS names the
# one-node transports only: Dolpung's InfiniBand list (rc_x, ud_x) makes UCX
# fail to initialise here rather than fall back. The harness's mkexp
# environment overrides UCX_TLS for its runs (sysv, for a small /dev/shm).
ENV OMP_DYNAMIC=false \
    OMP_SCHEDULE=guided \
    OMP_STACKSIZE=500M \
    UCX_TLS=self,sm,cuda_copy,cuda_ipc \
    UCX_HANDLE_ERRORS=bt \
    NVCOMPILER_ACC_DEFER_UPLOADS=1 \
    NVCOMPILER_ACC_USE_GRAPH=1 \
    NVCOMPILER_TERM=trace \
    MALLOC_CONF=thp:never \
    HDF5_USE_FILE_LOCKING=FALSE

ARG INSTALL_AGENTS=1
ARG CLAUDE_VERSION=latest
ARG OPENCODE_VERSION=
COPY images/common/install-agents.sh /usr/local/lib/sandbox/install-agents.sh
RUN if [ "${INSTALL_AGENTS}" = 1 ]; then \
        CLAUDE_VERSION="${CLAUDE_VERSION}" OPENCODE_VERSION="${OPENCODE_VERSION}" \
        /usr/local/lib/sandbox/install-agents.sh; \
    fi
ENV AGENTICON_SANDBOX_AGENTS=${INSTALL_AGENTS}

ARG AGENT_UID=1000
ARG AGENT_GID=1000
COPY images/common/setup-user.sh /usr/local/lib/sandbox/setup-user.sh
RUN /usr/local/lib/sandbox/setup-user.sh "${AGENT_UID}" "${AGENT_GID}"

COPY tests/smoke.sh /usr/local/bin/sandbox-smoke

ENV AGENTICON_SANDBOX_MACHINE=gb10 \
    ICON_INPUT_ROOT=/pool/data \
    DISABLE_AUTOUPDATER=1
LABEL org.agenticon.sandbox.machine=gb10

USER agent
WORKDIR /work
ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["/bin/bash"]
