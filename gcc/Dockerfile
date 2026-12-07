# agenticon-harness machine profile `gcc`: Ubuntu 24.04, GCC and OpenMPI
# from apt, CPU only. See ../README.md.
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential gfortran cmake make pkg-config git ca-certificates curl \
        rsync ksh procps less vim-tiny \
        libopenmpi-dev openmpi-bin \
        libnetcdf-dev libnetcdff-dev libhdf5-dev libeccodes-dev \
        libfyaml-dev libxml2-dev libblas-dev liblapack-dev \
        python3 python3-dev python3-venv \
    && rm -rf /var/lib/apt/lists/*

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

# Root here is your own user on the host under rootless Docker. OpenMPI
# refuses root unless told; oversubscribe because the harness sizes jobs
# from the core count.
ENV OMPI_ALLOW_RUN_AS_ROOT=1 \
    OMPI_ALLOW_RUN_AS_ROOT_CONFIRM=1 \
    OMPI_MCA_rmaps_base_oversubscribe=1

WORKDIR /work
