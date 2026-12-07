#!/bin/bash
# Creates the unprivileged user the agent runs as. Runs as root at image
# build time.
#
#   setup-user.sh UID GID
#
# The uid and gid are the host user's (bin/sandbox build passes them), so
# files the agent writes into the bind-mounted harness clone and ICON
# checkout belong to that user, and git does not refuse the checkout as
# "dubious ownership". There is no sudo and no sudoers rule: the harness
# forbids sudo to the agent, and the container is the boundary that makes
# that hold (agenticon-harness docs/security.md, "The machine").
set -euo pipefail

uid="${1:?usage: $0 UID GID}"
gid="${2:?usage: $0 UID GID}"

# Ubuntu 24.04 images ship a user `ubuntu` with uid/gid 1000, the usual
# host uid; remove it rather than fail on the collision.
if getent passwd ubuntu >/dev/null; then userdel --remove ubuntu 2>/dev/null || userdel ubuntu; fi
if getent group ubuntu >/dev/null; then groupdel ubuntu; fi

getent group "${gid}" >/dev/null || groupadd --gid "${gid}" agent
useradd --create-home --home-dir /home/agent --shell /bin/bash \
        --uid "${uid}" --gid "${gid}" agent

# System-wide git settings: the home directory is a volume at run time, so
# anything written to ~/.gitconfig here would be hidden.
#  - ICON's submodules are declared relative to an ssh origin
#    (git@gitlab.dkrz.de:); the sandbox has no ssh key, and every submodule
#    a build needs is readable over https.
#  - The ICON checkout is mounted from the host; safe.directory keeps git
#    working when its owner differs from the agent's uid.
git config --system url."https://gitlab.dkrz.de/".insteadOf "git@gitlab.dkrz.de:"
git config --system --add safe.directory '*'

cat >> /etc/bash.bashrc <<'RC'
PS1='\[\e[1;32m\]\u@sandbox-${AGENTICON_SANDBOX_MACHINE}\[\e[0m\]:\w\$ '
RC
