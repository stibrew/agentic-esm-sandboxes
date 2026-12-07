# syntax=docker/dockerfile:1
#
# Sandbox for agenticon-harness machine profile `gcc`
# (tools/build_and_run_icon/machines/gcc): Ubuntu 24.04, GCC/gfortran and
# OpenMPI from apt, CPU only. x86_64 or aarch64.
#
# Build from the repository root (bin/sandbox build gcc does this):
#     docker build -f images/gcc/Dockerfile \
#         --build-arg AGENT_UID="$(id -u)" --build-arg AGENT_GID="$(id -g)" \
#         -t agenticon-sandbox:gcc .
#
# The image provides the toolchain only. Building and running ICON is the
# harness's job (`icon build`, `icon run`); CONTRACT.md lists what it may
# rely on here.

FROM ubuntu:24.04

SHELL ["/bin/bash", "-o", "pipefail", "-c"]
ENV DEBIAN_FRONTEND=noninteractive

# The package set of machines/gcc/README.md, plus what the sandbox itself
# needs: tini (Ctrl-C reaches mpirun and its ranks), curl (agent installers,
# hiopy), ksh and rsync (ICON run scripts), procps (the harness reads the
# load), numactl.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential gfortran cmake make m4 pkg-config file \
        git ca-certificates curl unzip bzip2 rsync ksh less vim-tiny \
        procps numactl tini openssh-client \
        libopenmpi-dev openmpi-bin \
        libnetcdf-dev libnetcdff-dev libhdf5-dev hdf5-filter-plugin-blosc-serial \
        libeccodes-dev libfyaml-dev libxml2-dev libblas-dev liblapack-dev \
        python3 python3-dev python3-venv \
    && rm -rf /var/lib/apt/lists/*

COPY images/common/python-requirements.txt /tmp/python-requirements.txt
ENV VIRTUAL_ENV=/opt/venv
RUN python3 -m venv "${VIRTUAL_ENV}" \
    && "${VIRTUAL_ENV}/bin/pip" install --quiet --no-cache-dir --upgrade pip \
    && "${VIRTUAL_ENV}/bin/pip" install --quiet --no-cache-dir -r /tmp/python-requirements.txt \
    && rm /tmp/python-requirements.txt
ENV PATH=${VIRTUAL_ENV}/bin:${PATH}

# Oversubscription: `icon experiment` sizes the job from the core count, and
# OpenMPI otherwise counts only physical cores. A 64 MB /dev/shm (a container
# started without --shm-size) is handled by the harness's mkexp environment.
ENV OMPI_MCA_rmaps_base_oversubscribe=1 \
    PRTE_MCA_rmaps_default_mapping_policy=:oversubscribe \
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

ENV AGENTICON_SANDBOX_MACHINE=gcc \
    ICON_INPUT_ROOT=/pool/data \
    DISABLE_AUTOUPDATER=1
LABEL org.agenticon.sandbox.machine=gcc

USER agent
WORKDIR /work
ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["/bin/bash"]
