# agenticon-harness machine profile `gb10`: one NVIDIA GB10 (DGX Spark),
# atmosphere on the GPU, ocean on the CPU, NVHPC. aarch64. See ../README.md.
#
# NVHPC 25.9 / CUDA 13.0: the CUDA 12.9 toolkit does not target GB10.
FROM nvcr.io/nvidia/nvhpc:25.9-devel-cuda13.0-ubuntu24.04

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        cmake make m4 pkg-config git ca-certificates curl rsync ksh procps less vim-tiny \
        libblas-dev liblapack-dev libfyaml-dev libhdf5-dev libnetcdf-dev libxml2-dev \
        python3 python3-dev python3-venv \
    && rm -rf /var/lib/apt/lists/*

# The paths machines/gb10/configure defaults to. CUDA_HOME is the versioned
# directory: the aggregate cuda/ has no targets/, which CMake's
# FindCUDAToolkit needs.
RUN ln -s "$(uname -m | sed 's/^/Linux_/')/25.9" /opt/nvidia/hpc_sdk/current
ENV NVHPC_ROOT=/opt/nvidia/hpc_sdk/current \
    MPI_ROOT=/opt/nvidia/hpc_sdk/current/comm_libs/mpi \
    CUDA_HOME=/opt/nvidia/hpc_sdk/current/cuda/13.0 \
    NETCDFF_ROOT=/opt/netcdf-fortran
ENV PATH=${MPI_ROOT}/bin:${PATH} \
    LD_LIBRARY_PATH=${NETCDFF_ROOT}/lib:${LD_LIBRARY_PATH}

# NetCDF-Fortran built with nvfortran: apt's .mod files are gfortran's.
RUN mkdir /tmp/nf && cd /tmp/nf \
    && curl -fsSLO https://downloads.unidata.ucar.edu/netcdf-fortran/4.6.1/netcdf-fortran-4.6.1.tar.gz \
    && echo "b50b0c72b8b16b140201a020936aa8aeda5c79cf265c55160986cd637807a37a  netcdf-fortran-4.6.1.tar.gz" | sha256sum -c \
    && tar -xzf netcdf-fortran-4.6.1.tar.gz && cd netcdf-fortran-4.6.1 \
    && ./configure --prefix="${NETCDFF_ROOT}" --disable-static \
        CC=nvc FC=nvfortran F77=nvfortran CFLAGS='-O2 -fPIC' FCFLAGS='-O2 -fPIC' FFLAGS='-O2 -fPIC' \
        CPPFLAGS="$(nc-config --cflags)" LDFLAGS="-L$(nc-config --libdir)" LIBS=-lnetcdf \
    && make -j"$(nproc)" install \
    && rm -rf /tmp/nf

# What the harness CLIs and `icon verify` import.
RUN python3 -m venv /opt/venv \
    && /opt/venv/bin/pip install --no-cache-dir numpy xarray zarr netCDF4 pyyaml jinja2
ENV PATH=/opt/venv/bin:${PATH}

# Claude Code and opencode, copied out of their installers' scratch home so
# that a volume on /root (logins) does not hide them.
RUN export HOME=/tmp/agents \
    && curl -fsSL https://claude.ai/install.sh | bash \
    && curl -fsSL https://opencode.ai/install | bash -s -- --no-modify-path \
    && cp -L "${HOME}/.local/bin/claude" "${HOME}/.opencode/bin/opencode" /usr/local/bin/ \
    && rm -rf "${HOME}"
ENV DISABLE_AUTOUPDATER=1

# OpenMPI in a one-node container. Root here is your own user on the host
# under rootless Docker; OpenMPI refuses root unless told.
#   OPAL_PREFIX     the SDK's Open MPI is relocated; without it every
#                   diagnostic is "couldn't open the help file"
#   rtc=^hwloc      memory binding fails in a container, warns on every launch
#   hcoll off       wants an InfiniBand HCA; errors per rank per communicator
#   UCX_TLS         one-node transports; Dolpung's InfiniBand list fails here
ENV OMPI_ALLOW_RUN_AS_ROOT=1 OMPI_ALLOW_RUN_AS_ROOT_CONFIRM=1 \
    PRTE_ALLOW_RUN_AS_ROOT=1 PRTE_ALLOW_RUN_AS_ROOT_CONFIRM=1 \
    OMPI_MCA_rmaps_base_oversubscribe=1 \
    OPAL_PREFIX=/opt/nvidia/hpc_sdk/current/comm_libs/mpi \
    OMPI_MCA_rtc=^hwloc \
    OMPI_MCA_coll_hcoll_enable=0 \
    UCX_TLS=self,sm,cuda_copy,cuda_ipc

WORKDIR /work
