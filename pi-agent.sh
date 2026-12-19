#!/bin/sh
set -eu

usage() {
    echo "Usage: $0 run|shell"
    echo "Set XBUILD_PLATFORM=linux/arm64 to run a cross-built image under emulation."
}

case "${1:-}" in
    run|shell)
        action=$1
        ;;
    *)
        usage >&2
        exit 2
        ;;
esac

if [ "$#" -ne 1 ]; then
    usage >&2
    exit 2
fi

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
IMAGE_NAME=${IMAGE_NAME:-ollitex/pi-agent-ubuntu26}
IMAGE_TAG=${IMAGE_TAG:-latest}

# Everything lives in sub-folders of BASE_DIR
BASE_DIR=${BASE_DIR:-"$SCRIPT_DIR/data"}
WORKDIR=${WORKDIR:-"$BASE_DIR/workspace"}
AGENT_DIR=${AGENT_DIR:-"$BASE_DIR/agent"}
CACHE_DIR=${CACHE_DIR:-"$BASE_DIR/cache"}

if [ -n "${XBUILD_PLATFORM:-}" ]; then
    run_platform=$XBUILD_PLATFORM
else
    host_arch=$(uname -m)
    case "$host_arch" in
        x86_64|amd64|AMD64) host_arch=amd64 ;;
        aarch64|arm64|ARM64) host_arch=arm64 ;;
    esac
    run_platform=linux/$host_arch
fi

# nvm is per-platform because the Node binaries differ
NVM_HOST_DIR=${NVM_HOST_DIR:-"$BASE_DIR/nvm-$(printf '%s' "$run_platform" | tr / -)"}

MODELS_JSON=${MODELS_JSON:-"$SCRIPT_DIR/models.json"}
SETTINGS_JSON=${SETTINGS_JSON:-"$SCRIPT_DIR/settings.json"}

if [ ! -f "$MODELS_JSON" ]; then
    echo "Missing $MODELS_JSON" >&2
    exit 1
fi
if [ ! -f "$SETTINGS_JSON" ]; then
    echo "Missing $SETTINGS_JSON" >&2
    exit 1
fi

# Create the folders as the current user, so they are not root-owned
mkdir -p "$WORKDIR" "$AGENT_DIR" "$CACHE_DIR" "$NVM_HOST_DIR"

# Pre-create mount points for the nested file mounts, for the same reason
[ -e "$AGENT_DIR/models.json" ] || : > "$AGENT_DIR/models.json"
[ -e "$AGENT_DIR/settings.json" ] || : > "$AGENT_DIR/settings.json"

# Seed the host nvm folder from the image on first use
if [ -z "$(ls -A "$NVM_HOST_DIR" 2>/dev/null || true)" ]; then
    echo "Seeding $NVM_HOST_DIR from $IMAGE_NAME:$IMAGE_TAG ..." >&2
    docker run --rm --platform "$run_platform" \
        --entrypoint cp \
        -v "$NVM_HOST_DIR:/seed" \
        "$IMAGE_NAME:$IMAGE_TAG" -a /home/pi/.nvm/. /seed/
fi

set -- run --platform "$run_platform" \
    --rm \
    -it \
    --init \
    --cap-drop=ALL \
    --security-opt=no-new-privileges:true \
    --pids-limit=512 \
    --memory=8g \
    --cpus=4

if [ "$action" = shell ]; then
    set -- "$@" --entrypoint /bin/bash
fi

set -- "$@" \
    -v "$WORKDIR:/workspace" \
    -v "$AGENT_DIR:/home/pi/.pi/agent" \
    -v "$CACHE_DIR:/home/pi/.cache" \
    -v "$NVM_HOST_DIR:/home/pi/.nvm" \
    -v "$MODELS_JSON:/home/pi/.pi/agent/models.json:ro" \
    -v "$SETTINGS_JSON:/home/pi/.pi/agent/settings.json" \
    "$IMAGE_NAME:$IMAGE_TAG"

exec docker "$@"
