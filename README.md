# pi-dev-caged

## Prerequisites

- Docker (Docker Engine on Linux, Docker Desktop on Windows/macOS)
- GNU Make
- `models.json` and `settings.json` in this repository root
- Academic Cloud API key: https://saia.gwdg.de/keys

Set your key in `models.json`, for example:

```json
"academiccloud": {
  "baseUrl": "https://chat-ai.academiccloud.de/v1",
  "api": "openai-completions",
  "apiKey": "REDACTED",
  "compat": {
    "supportsDeveloperRole": false
  }
}
```

## Build image

### Linux

```bash
make build
```

### Windows

Use **WSL2** or **Git Bash**:

```bash
make build
```

### macOS

```bash
make build
```

## Cross-build (for example: build linux/arm64 on linux/amd64)

On Linux hosts, install QEMU/binfmt support once before the first cross-build:

```bash
make xbuild-setup XBUILD_PLATFORM=linux/arm64
```

This registers the requested architecture with the host kernel and requires Docker permission to run a privileged container. Skip this step if your host already has emulation configured or is native to the target architecture.

```bash
make xbuild XBUILD_PLATFORM=linux/arm64
```

This uses `docker buildx build --platform ... --load` and loads the single-platform image into your local Docker image store.

After setting up binfmt/QEMU and building, run or open a shell in the ARM64 image on an AMD64 host with:

```bash
make xrun XBUILD_PLATFORM=linux/arm64
make xshell XBUILD_PLATFORM=linux/arm64
```

These targets run the image with Docker's `--platform` option and use the same mounts and runtime safety flags as `run` and `shell`.

Node and nvm installations persist in platform-specific Docker volumes, such as `pi-nvm-linux-amd64` and `pi-nvm-linux-arm64`, so binaries from one architecture do not mask those in the other image. Existing `pi-nvm-data` volumes are not deleted or migrated. Set `NVM_VOL` explicitly to use a different volume; use a separate volume for each platform. `make clean-vol` removes the native platform's NVM volume (or the volume selected by `NVM_VOL`), along with the agent and uv volumes.

## Push a multi-platform image

Create a multi-platform Buildx builder once (skip this if `pi-multi` already exists), and log in to the registry:

```bash
make xpush-setup
docker login
```

Ensure emulation is available for any non-native platform, as described above. Then build and push both AMD64 and ARM64 under the same tag:

```bash
make xpush
docker buildx imagetools inspect ollitex/pi-agent-ubuntu26:latest
```

`xpush` builds and pushes directly to the registry; it does not load the image locally. Override `XPUSH_BUILDER`, `XPUSH_PLATFORMS` (a comma-separated list), `IMAGE_NAME`, or `IMAGE_TAG` as needed. The image is built with the build host's UID and GID.

Do not run `make push` afterward for the same tag unless you intend to replace the multi-platform registry image with the locally tagged image.

## Run without Make

Use the POSIX shell script on Linux or macOS:

```bash
./pi-agent.sh run
./pi-agent.sh shell
XBUILD_PLATFORM=linux/arm64 ./pi-agent.sh run
```

Use the PowerShell script on Windows:

```powershell
.\pi-agent.ps1 run
.\pi-agent.ps1 shell
.\pi-agent.ps1 run -Platform linux/arm64
```

The scripts create the same Docker volumes and mounts as the Make targets. Set `WORKDIR`, `MODELS_JSON`, `SETTINGS_JSON`, `IMAGE_NAME`, `IMAGE_TAG`, `XBUILD_PLATFORM`, or the volume-name environment variables to override their defaults.

## Run agent (`make run`)

Run from the repository directory (or pass `WORKDIR=/path/to/project`):

### Linux

```bash
make run
```

### Windows (WSL2 / Git Bash)

```bash
make run
```

### macOS

```bash
make run
```

## Open shell (`make shell`)

### Linux

```bash
make shell
```

### Windows (WSL2 / Git Bash)

```bash
make shell
```

### macOS

```bash
make shell
```
