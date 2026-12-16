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
WORKDIR=${WORKDIR:-$(pwd)}
AGENT_VOL=${AGENT_VOL:-pi-agent-data}
UV_CACHE_VOL=${UV_CACHE_VOL:-pi-uv-cache}
if [ -z "${NVM_VOL:-}" ]; then
    if [ -n "${XBUILD_PLATFORM:-}" ]; then
        nvm_platform=$XBUILD_PLATFORM
    else
        host_arch=$(uname -m)
        case "$host_arch" in
            x86_64|amd64|AMD64) host_arch=amd64 ;;
            aarch64|arm64|ARM64) host_arch=arm64 ;;
        esac
        nvm_platform=linux/$host_arch
    fi
    NVM_VOL=pi-nvm-$(printf '%s' "$nvm_platform" | tr / -)
fi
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

mkdir -p "$WORKDIR"
docker volume create "$AGENT_VOL" >/dev/null
docker volume create "$UV_CACHE_VOL" >/dev/null
docker volume create "$NVM_VOL" >/dev/null

set -- run
if [ -n "${XBUILD_PLATFORM:-}" ]; then
    set -- "$@" --platform "$XBUILD_PLATFORM"
fi
set -- "$@" \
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
    -v "$AGENT_VOL:/home/pi/.pi/agent" \
    -v "$UV_CACHE_VOL:/home/pi/.cache/uv" \
    -v "$NVM_VOL:/home/pi/.nvm" \
    -v "$MODELS_JSON:/home/pi/.pi/agent/models.json:ro" \
    -v "$SETTINGS_JSON:/home/pi/.pi/agent/settings.json" \
    "$IMAGE_NAME:$IMAGE_TAG"

exec docker "$@"
