# esm-agents-containers

Container images to run [agenticon-harness](https://github.com/stibrew/agenticon-harness)
in: one per harness machine profile (`solve.json` `icon.machine`), each with
the toolchain of that profile, Python for the harness, Claude Code and
opencode. Building and running ICON is the harness's job; these images only
provide the box.

```
gb10/Dockerfile   NVHPC 25.9 + CUDA 13, aarch64 (DGX Spark)
gcc/Dockerfile    Ubuntu 24.04, GCC + OpenMPI from apt
```

## Rootless Docker

Run these with [rootless Docker](https://docs.docker.com/engine/security/rootless/).
The daemon then runs as your user, and root inside a container is your own
user on the host. Files the agent writes into your clone are yours, and it
cannot do anything on the host that you could not. With rootful Docker, root
in the container is real root on every bind mount, so don't use it here.

Setting it up once:

```bash
sudo apt-get install -y uidmap docker-ce-rootless-extras  # Docker's apt repo
dockerd-rootless-setuptool.sh install
systemctl --user enable --now docker
export DOCKER_HOST=unix://$XDG_RUNTIME_DIR/docker.sock    # in ~/.bashrc
```

On the Spark, let rootless Docker use the GPU
([NVIDIA's guide](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html#rootless-mode)):

```bash
nvidia-ctk runtime configure --runtime=docker --config=$HOME/.config/docker/daemon.json
sudo nvidia-ctk config --set nvidia-container-cli.no-cgroups --in-place
systemctl --user restart docker
```

## Build

```bash
docker build -t agenticon:gb10 gb10/     # on the Spark
docker build -t agenticon:gcc gcc/       # anywhere else
```

## Run

From a harness clone (`./agenticon init`, `solve.json` filled in):

```bash
docker run --rm -it --init \
    --shm-size=8g --gpus all \
    -v "$PWD":/work \
    -v ~/src/icon:/work/workspace/repo/icon \
    -v /pool/data:/pool/data:ro \
    -v agenticon-home:/root \
    agenticon:gb10 claude            # or: opencode, bash
```

- `-v "$PWD":/work` is the harness clone, the working directory.
- `~/src/icon` mounts the ICON checkout where `solve.json`'s default
  `icon.source-dir` (`./workspace/repo/icon`) looks. Builds land in
  `workspace/runtime/`.
- `/pool/data` is the input pool, read-only, at the harness's default
  `icon.input-root`.
- `agenticon-home` keeps the Claude Code and opencode logins between runs.
  Your own home, `~/.ssh` and git credentials stay outside. The agent can
  commit; you push from the host.
- `--shm-size=8g`: Docker's 64 MB `/dev/shm` makes UCX segfault in
  `MPI_Init`.
- `--gpus all` on the Spark only; drop it for `agenticon:gcc`.
- A key for one session: `-e HARNESS_OPENCODE_API_KEY` passes it from your
  shell without writing it anywhere.

### opencode and the llm-ops gateway

The harness's opencode config reaches models at
`http://host.docker.internal:18080/v1` and `:18081/v1`, the host ends of ssh
tunnels to an [llm-ops](https://github.com/stibrew/llm-ops) gateway. Add
`--add-host=host.docker.internal:host-gateway` to `docker run`. Rootless
Docker hides the host's loopback from containers by default, so allow it
once:

```bash
mkdir -p ~/.config/systemd/user/docker.service.d
printf '[Service]\nEnvironment=DOCKERD_ROOTLESS_ROOTLESSKIT_DISABLE_HOST_LOOPBACK=false\n' \
    > ~/.config/systemd/user/docker.service.d/override.conf
systemctl --user daemon-reload && systemctl --user restart docker
```

## Image traps already walked into

ICON build and run traps are in the harness's
`tools/build_and_run_icon/machines/<name>/README.md`. These are the image's
own:

- **`CUDA_HOME` must be the versioned toolkit** (`.../cuda/13.0`). The
  aggregate `cuda/` has no `targets/`, and CMake fails with "Imported target
  CUDA::cudart includes non-existent path".
- **NetCDF-Fortran cannot come from apt on gb10.** `.mod` files are
  compiler-specific, so the image builds it with nvfortran.
- **The SDK's Open MPI is relocated.** Without `OPAL_PREFIX` every
  diagnostic turns into "couldn't open the help file".
- **Dolpung's `UCX_TLS` names InfiniBand transports**, and those make UCX
  fail to initialise on one node.
