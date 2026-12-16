#!/bin/sh
set -eu

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tmpdir=$(mktemp -d)
trap 'rm -f "$tmpdir/docker" "$tmpdir/uname"; rmdir "$tmpdir"' EXIT

cat > "$tmpdir/docker" <<'EOF'
#!/bin/sh
printf '%s\n' "$@"
EOF
cat > "$tmpdir/uname" <<'EOF'
#!/bin/sh
printf '%s\n' "${TEST_ARCH:?}"
EOF
chmod +x "$tmpdir/docker" "$tmpdir/uname"
PATH="$tmpdir:$PATH"
export PATH
unset NVM_VOL NVM_PLATFORM XBUILD_PLATFORM

check_volume() {
    expected=$1
    shift
    output=$("$@")
    printf '%s\n' "$output" | grep -Fx -- "$expected:/home/pi/.nvm" >/dev/null || {
        printf 'Expected volume %s in:\n%s\n' "$expected" "$output" >&2
        exit 1
    }
}

cd "$repo"
TEST_ARCH=x86_64
export TEST_ARCH
check_volume pi-nvm-linux-amd64 ./pi-agent.sh run
check_volume pi-nvm-linux-amd64 make -s run
XBUILD_PLATFORM=linux/arm64
export XBUILD_PLATFORM
check_volume pi-nvm-linux-arm64 ./pi-agent.sh run
check_volume pi-nvm-linux-arm64 ./pi-agent.sh shell
check_volume pi-nvm-linux-arm64 make -s xrun
check_volume pi-nvm-linux-arm64 make -s xshell
XBUILD_PLATFORM=linux/arm64/v8
check_volume pi-nvm-linux-arm64-v8 ./pi-agent.sh run
check_volume pi-nvm-linux-arm64-v8 make -s xrun
unset XBUILD_PLATFORM
TEST_ARCH=aarch64
check_volume pi-nvm-linux-arm64 ./pi-agent.sh run
check_volume pi-nvm-linux-arm64 make -s run
XBUILD_PLATFORM=linux/arm64
export XBUILD_PLATFORM
NVM_VOL=custom-nvm
export NVM_VOL
check_volume custom-nvm ./pi-agent.sh run
check_volume custom-nvm make -s xrun
