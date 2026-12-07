# esm-agents-containers

The sandbox for [agenticon-harness](https://github.com/stibrew/agenticon-harness):
container images that hold the toolchain of a harness machine profile, and
a launcher that starts Claude Code or opencode inside one, on one harness
clone, without sudo, keys or your home directory.

The harness owns everything about ICON: the configure wrappers, `build-icon.sh`,
the mkexp environments and experiments, verification. This repository owns
only the box they run in. [CONTRACT.md](CONTRACT.md) is the interface
between the two.

```
images/gb10/Dockerfile      NVHPC 25.9 + CUDA 13, nvfortran NetCDF-Fortran   (icon.machine = gb10)
images/gcc/Dockerfile       Ubuntu 24.04, GCC + OpenMPI from apt              (icon.machine = gcc)
images/common/              shared by both: agent CLIs, user without sudo, Python deps
bin/sandbox                 build | run | check | machines
tests/smoke.sh              the contract, checked inside an image (sandbox check)
CONTRACT.md                 what the harness may rely on inside
```

## Quick start

```bash
git clone https://github.com/stibrew/esm-agents-containers
git clone https://github.com/stibrew/agenticon-harness my-task
(cd my-task && ./agenticon init && $EDITOR solve.json)   # icon.machine: gb10

esm-agents-containers/bin/sandbox build gb10
esm-agents-containers/bin/sandbox check gb10             # the contract holds?
esm-agents-containers/bin/sandbox run gb10 \
    --task my-task --icon ~/src/icon --pool /pool/data   # starts claude in /work
```

- `--agent opencode` starts opencode instead, `--agent shell` a shell.
  Arguments after `--` go to the agent.
- `--icon DIR` mounts your ICON checkout at
  `my-task/workspace/repo/icon`, where `solve.json`'s default
  `icon.source-dir` points. Builds land in `my-task/workspace/runtime/`.
- `--pool DIR` mounts the input pool read-only at `/pool/data`, the
  harness's default `icon.input-root`.
- `--env NAME` passes one variable from your shell for this session only,
  e.g. `--env HARNESS_OPENCODE_API_KEY` or a fine-grained `--env GH_TOKEN`.
- Logins live in the `agenticon-sandbox-home` volume; log in once from the
  first session (`claude` asks, or `opencode auth login` in `--agent shell`).
- `SANDBOX_ENGINE=podman` uses podman; untested.

`build` bakes your uid/gid into the image, so files the agent writes into
the clone are yours. `build --no-agents` leaves out the agent CLIs (CI,
offline builds).

## What `run` does

```
docker run --rm -it --hostname sandbox-gb10
    --cap-drop ALL --security-opt no-new-privileges
    --shm-size 8g --gpus all
    --add-host host.docker.internal:host-gateway
    -v agenticon-sandbox-home:/home/agent
    -v my-task:/work -w /work
    -v ~/src/icon:/work/workspace/repo/icon
    -v /pool/data:/pool/data:ro
    agenticon-sandbox:gb10 claude
```

Why each flag is there is in [CONTRACT.md](CONTRACT.md#what-the-host-provides-at-run).
The short form: `/dev/shm` below 1 GB segfaults MPI, `host.docker.internal`
is how opencode reaches the [llm-ops](https://github.com/stibrew/llm-ops)
gateway tunnels on the host, and nothing from your home goes in.

## Image traps already walked into

ICON build and run traps (`ccnative`, the checkpoint floor, mkexp ids) are in
the harness's `machines/<name>/README.md`. These are the image's own:

- **`CUDA_HOME` must be the versioned toolkit** (`.../cuda/13.0`). The SDK's
  aggregate `cuda/` has no `targets/`, and CMake's FindCUDAToolkit fails with
  "Imported target CUDA::cudart includes non-existent path".
- **NetCDF-Fortran cannot come from apt on gb10.** `.mod` files are
  compiler-specific; the image builds it with nvfortran.
- **The SDK's Open MPI is relocated.** Without `OPAL_PREFIX` every
  diagnostic turns into "couldn't open the help file".
- **`rtc=^hwloc` and `coll_hcoll_enable=0`** silence a memory-binding warning
  per launch and an HCA error per rank per communicator; neither applies to
  one node without InfiniBand.
- **Dolpung's `UCX_TLS` names InfiniBand transports** that make UCX fail to
  initialise here; the image sets the one-node list.
- **Ubuntu 24.04 images ship a user `ubuntu` with uid 1000**, the usual host
  uid; `setup-user.sh` removes it.

## Layout changes from the earlier repository

`icon/dgx_spark/` (its own `build-icon.sh`, `run-hybrid.sh`, mkexp
environment and an inlined `cpl_r2b4` config) is superseded by the harness's
`tools/build_and_run_icon/`. `icon/generic/` became `images/gcc/` with both
agents. `opencode-container/` (generic skills and agents) is gone: the
harness ships and generates its own. All of it is in git history.
