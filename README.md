# pi-dev-caged

## Prerequisites

- Docker with Linux container support, and Git
- An Academic Cloud API key: https://saia.gwdg.de/keys
- GNU Make only if you want to use the Make targets or build the image using the instructions below

### Linux

1. Install [Docker Engine](https://docs.docker.com/engine/install/) for your distribution and start its service. Alternatively, use Docker Desktop for Linux.
2. Ensure your user can run Docker commands. See Docker's [Linux post-install instructions](https://docs.docker.com/engine/install/linux-postinstall/); membership in the `docker` group grants root-level privileges.
3. Install Git, clone this repository, and check that Docker is running:

   ```sh
   git clone https://github.com/OlliTeX/pi-dev-caged.git
   cd pi-dev-caged
   docker info
   ```

### Windows

1. Install [Docker Desktop for Windows](https://docs.docker.com/desktop/setup/install/windows-install/) using **Install for all users**, then start it. For the setup described here, sign in to Windows with the personal Windows account that will use Docker Desktop, and run Docker Desktop in that same account's session. Follow its WSL 2 setup instructions if using the WSL 2 backend.
2. Install [Git for Windows](https://git-scm.com/install/windows), open PowerShell in that same account, and check that Docker Desktop's engine is running. `docker info` must show a **Server** section; if it reports that it cannot connect to the Docker API, start Docker Desktop in this account first.

   ```powershell
   git clone https://github.com/OlliTeX/pi-dev-caged.git
   cd pi-dev-caged
   docker info
   ```

   The PowerShell launcher does not need Make. If your execution policy blocks local scripts, consult the [PowerShell execution policy documentation](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_execution_policies) and your organization's policy.

### macOS (OS X)

1. Install and start [Docker Desktop for Mac](https://docs.docker.com/desktop/setup/install/mac-install/), choosing the installer for your Mac's processor.
2. Install Git, open Terminal, and check that Docker is running:

   ```sh
   git clone https://github.com/OlliTeX/pi-dev-caged.git
   cd pi-dev-caged
   docker info
   ```

### Configure the API key

The repository includes `models.json` and `settings.json`. The launcher mounts the model configuration read-only and the settings file read-write. Since `models.json` is tracked by Git, keep your API key in a separate copy and **do not commit it**.

On Linux or macOS:

```sh
mkdir -p "$HOME/.config/pi-dev-caged"
test -e "$HOME/.config/pi-dev-caged/models.json" || cp models.json "$HOME/.config/pi-dev-caged/models.json"
chmod 600 "$HOME/.config/pi-dev-caged/models.json"
export MODELS_JSON="$HOME/.config/pi-dev-caged/models.json"
```

In PowerShell on Windows:

```powershell
New-Item -ItemType Directory -Force -Path "$HOME\.config\pi-dev-caged" | Out-Null
if (-not (Test-Path "$HOME\.config\pi-dev-caged\models.json")) {
    Copy-Item models.json "$HOME\.config\pi-dev-caged\models.json"
}
$env:MODELS_JSON = Join-Path $HOME ".config\pi-dev-caged\models.json"
```

Edit the copied file and set your key in the `providers.academiccloud` entry, for example:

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

Keep the rest of the configuration, including its `models` list. Set `MODELS_JSON` again in each new terminal session. Protect the copied file with appropriate file permissions.

### Pull and run

From the repository directory, download the image for your host's architecture:

```sh
docker pull ollitex/pi-agent-ubuntu26:latest
```

Run `./pi-agent.sh run` on Linux/macOS, or `.\pi-agent.ps1 run` in Windows PowerShell. Use `shell` instead of `run` to open a shell. The current directory is mounted at `/workspace` by default; set `WORKDIR` (or use `-Workdir` with PowerShell) to mount a different project.

The launchers and `make run`/`make shell` explicitly request the native platform. The same image tag can point to different platforms locally; if the native image is missing, pull it with `make pull` or `docker pull --platform linux/amd64 ollitex/pi-agent-ubuntu26:latest` (use `linux/arm64` on ARM64). Use the cross-platform options below when emulation is intentional.

On Linux, if the container cannot read the key file or write to a mounted project or settings file, the image's `pi` UID/GID may differ from your host user. Build locally as your normal user with `make build` to embed your host UID/GID; existing Docker volumes may retain their previous ownership.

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

If a previous run populated a platform's NVM volume with the wrong architecture, use a new `NVM_VOL` for that platform or inspect the existing volume before migrating its contents. Volumes are not deleted automatically.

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
