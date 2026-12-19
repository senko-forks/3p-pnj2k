#!/usr/bin/env bash

cd "$(dirname "$0")"

# turn on verbose debugging output for logs.
exec 4>&1; export BASH_XTRACEFD=4; set -x
# make errors fatal
set -e
# bleat on references to undefined shell variables
set -u

SOURCE_DIR="pnj2k"

top="$(pwd)"
stage="$top"/stage
mkdir -p "$stage"

# load autobuild provided shell functions and variables
if [ -z "${AUTOBUILD:-}" ]; then
    autobuild="$(command -v autobuild)"
else
    case "${AUTOBUILD_PLATFORM:-}" in
        windows*)
            autobuild="$(cygpath -u "$AUTOBUILD")"
        ;;
        *)
            autobuild="$AUTOBUILD"
        ;;
    esac
fi
source_environment_tempfile="$stage/source_environment.sh"
"$autobuild" source_environment > "$source_environment_tempfile"
. "$source_environment_tempfile"

# Rust is sometimes installed outside the default PATH.
if ! command -v cargo > /dev/null 2>&1; then
    for rust_bin in /opt/rust/toolchains/*/bin /opt/rustup/cargo-bin; do
        if [ -x "$rust_bin/cargo" ]; then
            case ":$PATH:" in
                *":$rust_bin:"*) ;;
                *) export PATH="$rust_bin:$PATH" ;;
            esac
            break
        fi
    done
fi

VERSION="$(sed -n 's/^version = "\([^"]*\)"/\1/p' "${SOURCE_DIR}/Cargo.toml" | head -n 1)"
build=${AUTOBUILD_BUILD_ID:=0}
echo "${VERSION}.${build}" > "${stage}/VERSION.txt"

mkdir -p "$stage/lib/release" "$stage/include" "$stage/LICENSES"

cargo_args=(build --release --locked --package pnj2k-capi)
cargo_args+=(--features parallel)

pushd "$SOURCE_DIR"
    case "$AUTOBUILD_PLATFORM" in
        linux*)
            cargo "${cargo_args[@]}"
            cp target/release/libpnj2k_capi.a "$stage/lib/release/"
            cp target/release/libpnj2k_capi.so "$stage/lib/release/"
        ;;
        darwin*)
            cargo "${cargo_args[@]}"
            cp target/release/libpnj2k_capi.a "$stage/lib/release/"
            cp target/release/libpnj2k_capi.dylib "$stage/lib/release/"
        ;;
        windows*)
            cargo "${cargo_args[@]}"
            cp target/release/pnj2k_capi.lib "$stage/lib/release/"
            cp target/release/pnj2k_capi.dll "$stage/lib/release/"
            cp target/release/pnj2k_capi.dll.lib "$stage/lib/release/"
        ;;
        *)
            echo "Unsupported platform: $AUTOBUILD_PLATFORM" >&2
            exit 1
        ;;
    esac
    cp crates/pnj2k-capi/include/pnj2k.h "$stage/include/pnj2k.h"
    mkdir -p "$stage/LICENSES"
    {
        cat LICENSE-APACHE
        printf '\n\n'
        cat LICENSE-MIT
    } > "$stage/LICENSES/pnj2k.txt"
popd
