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
unset NVM_VOL NVM_PLATFORM NATIVE_PLATFORM XBUILD_PLATFORM

check_platform_and_volume() {
    expected_platform=$1
    expected_volume=$2
    shift 2
    output=$("$@")
    printf '%s\n' "$output" | awk -v expected="$expected_platform" '
        previous == "--platform" && $0 == expected { found = 1 }
        { previous = $0 }
        END { exit !found }
    ' || {
        printf 'Expected platform %s in:\n%s\n' "$expected_platform" "$output" >&2
        exit 1
    }
    printf '%s\n' "$output" | grep -Fx -- "$expected_volume:/home/pi/.nvm" >/dev/null || {
        printf 'Expected volume %s in:\n%s\n' "$expected_volume" "$output" >&2
        exit 1
    }
}

cd "$repo"
TEST_ARCH=x86_64
export TEST_ARCH
check_platform_and_volume linux/amd64 pi-nvm-linux-amd64 ./pi-agent.sh run
check_platform_and_volume linux/amd64 pi-nvm-linux-amd64 ./pi-agent.sh shell
check_platform_and_volume linux/amd64 pi-nvm-linux-amd64 make -s run
check_platform_and_volume linux/amd64 pi-nvm-linux-amd64 make -s shell
XBUILD_PLATFORM=linux/arm64
export XBUILD_PLATFORM
check_platform_and_volume linux/arm64 pi-nvm-linux-arm64 ./pi-agent.sh run
check_platform_and_volume linux/arm64 pi-nvm-linux-arm64 ./pi-agent.sh shell
check_platform_and_volume linux/arm64 pi-nvm-linux-arm64 make -s xrun
check_platform_and_volume linux/arm64 pi-nvm-linux-arm64 make -s xshell
XBUILD_PLATFORM=linux/arm64/v8
check_platform_and_volume linux/arm64/v8 pi-nvm-linux-arm64-v8 ./pi-agent.sh run
check_platform_and_volume linux/arm64/v8 pi-nvm-linux-arm64-v8 make -s xrun
unset XBUILD_PLATFORM
TEST_ARCH=aarch64
check_platform_and_volume linux/arm64 pi-nvm-linux-arm64 ./pi-agent.sh run
check_platform_and_volume linux/arm64 pi-nvm-linux-arm64 make -s run
XBUILD_PLATFORM=linux/arm64
export XBUILD_PLATFORM
NVM_VOL=custom-nvm
export NVM_VOL
check_platform_and_volume linux/arm64 custom-nvm ./pi-agent.sh run
check_platform_and_volume linux/arm64 custom-nvm make -s xrun
