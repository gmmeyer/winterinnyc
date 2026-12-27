#!/bin/bash
# Builds the engine and game (web/blood) into web/public/winter.wasm.
set -euo pipefail
cd "$(dirname "$0")"
root=$(git rev-parse --path-format=absolute --git-common-dir)/..   # the main checkout, also from a worktree
export PATH="$root/.tools/blood/bin:$PATH"
: "${BLOOD_WASM_LD:=$(ls -d "$(rustc --print sysroot)"/lib/rustlib/*/bin/gcc-ld/wasm-ld)}"; export BLOOD_WASM_LD
blood build winter --cdylib --target wasm32-unknown-unknown -o public/winter.wasm "$@"
