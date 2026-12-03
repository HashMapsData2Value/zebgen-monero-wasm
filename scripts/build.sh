#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

cargo build --target wasm32-unknown-unknown --release
WASM=target/wasm32-unknown-unknown/release/zebgen_monero_wasm.wasm

# The bindgen CLI must match the wasm-bindgen crate locked in Cargo.lock exactly.
BINDGEN_VERSION=$(awk '/^name = "wasm-bindgen"$/ { getline; gsub(/version = |"/, ""); print }' Cargo.lock)
BINDGEN=.tools/bin/wasm-bindgen
if [ ! -x "$BINDGEN" ] || [ "$("$BINDGEN" --version)" != "wasm-bindgen $BINDGEN_VERSION" ]; then
  cargo install wasm-bindgen-cli --version "$BINDGEN_VERSION" --locked --root .tools
fi

rm -rf pkg pkg-node
"$BINDGEN" --target web --out-dir pkg "$WASM"
"$BINDGEN" --target nodejs --out-dir pkg-node "$WASM"

VERSION=$(sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -n 1)
cat > pkg/package.json <<EOF
{
  "name": "zebgen-monero-wasm",
  "version": "$VERSION",
  "description": "Monero wallet scanning and signing in WebAssembly, built on monero-oxide",
  "license": "MIT",
  "repository": {
    "type": "git",
    "url": "git+https://github.com/HashMapsData2Value/zebgen-monero-wasm.git"
  },
  "homepage": "https://github.com/HashMapsData2Value/zebgen-monero-wasm#readme",
  "keywords": ["monero", "wasm", "wallet", "monero-oxide"],
  "type": "module",
  "main": "zebgen_monero_wasm.js",
  "types": "zebgen_monero_wasm.d.ts",
  "files": ["zebgen_monero_wasm.js", "zebgen_monero_wasm.d.ts", "zebgen_monero_wasm_bg.wasm", "zebgen_monero_wasm_bg.wasm.d.ts"],
  "sideEffects": false
}
EOF
cp LICENSE README.md pkg/

# zebgen's MV3 CSP forbids eval; fail the build if the generated glue ever uses it.
if grep -nE 'new Function|[^.a-zA-Z_]eval\(' pkg/*.js pkg-node/*.js; then
  echo "error: generated JS uses eval/new Function" >&2
  exit 1
fi
