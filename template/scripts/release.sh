#!/usr/bin/env bash
# Cross-compiles one binary per release target into dist/, using zig.
# With APPLE_NATIVE=true, Apple targets build only on macOS, natively, and the rest only elsewhere.
# Usage: scripts/release.sh <name> "<target...>" <cc|c++> <compiler argument...>

set -euo pipefail
cd "$(dirname "$0")/.."

zig_target() {
    case "$1" in
        windows-arm64)       echo "aarch64-windows-gnu" ;;
        windows-x86)         echo "x86-windows-gnu" ;;
        windows-x64)         echo "x86_64-windows-gnu" ;;
        linux-arm32)         echo "arm-linux-musleabihf" ;;
        linux-arm64)         echo "aarch64-linux-musl" ;;
        linux-x86)           echo "x86-linux-musl" ;;
        linux-x64)           echo "x86_64-linux-musl" ;;
        macOS-intel)         echo "x86_64-macos" ;;
        macOS-apple-silicon) echo "aarch64-macos" ;;
        *) echo "Unknown release target: $1" >&2; return 1 ;;
    esac
}

# whether this host builds the target, which is always the case unless APPLE_NATIVE splits them
builds_here() {
    if [ "${APPLE_NATIVE:-false}" != true ]; then
        return 0
    fi
    local apple=false on_mac=false
    [[ "$1" == macOS-* ]] && apple=true
    [ "$host" = Darwin ] && on_mac=true
    [ "$apple" = "$on_mac" ]
}

apple_arch() {
    case "$1" in
        macOS-intel)         echo "x86_64" ;;
        macOS-apple-silicon) echo "arm64" ;;
    esac
}

name="$1"
targets="$2"
compiler="$3"
shift 3
host="$(uname -s)"

# Apple's linker warns that -s is obsolete, so native builds are stripped afterwards instead
native_arguments=()
for argument in "$@"; do
    if [ "$argument" != -s ]; then
        native_arguments+=("$argument")
    fi
done

rm -rf dist
mkdir -p dist
for target in $targets; do
    triple="$(zig_target "$target")"
    suffix=""
    if [[ "$target" == windows-* ]]; then
        suffix=".exe"
    fi
    if ! builds_here "$target"; then
        echo "Skipping $target: it is built on the other runner"
        continue
    fi
    echo "Building $target"
    if [ "${APPLE_NATIVE:-false}" = true ] && [ "$host" = Darwin ]; then
        # zig cannot link Apple frameworks, so the Mac uses its own compiler and linker
        "$compiler" -arch "$(apple_arch "$target")" "${native_arguments[@]}" -o "dist/$name-$target"
        strip "dist/$name-$target"
    else
        # Linux builds link musl statically, so they run on any distribution
        zig "$compiler" -target "$triple" "$@" -o "dist/$name-$target$suffix"
    fi
done
