#!/bin/sh
# Purpose: fetch/build pinned VieNeu native engines into VendorGenerated.
set -eu
# Purpose: Xcode script phases get a minimal PATH without cargo/homebrew.
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
# Purpose: surface the failing exit code through xcbeautify-filtered logs.
trap 'rc=$?; if [ "$rc" -ne 0 ]; then echo "error: fetch-vieneu-vendor.sh failed with exit code $rc" >&2; fi' EXIT

ROOT="${SRCROOT:-$(pwd)}"
VENDOR="$ROOT/VendorGenerated"
ORT_VERSION="1.23.2"
ORT_ARCHIVE="onnxruntime-osx-universal2-$ORT_VERSION.tgz"
ORT_URL="https://github.com/microsoft/onnxruntime/releases/download/v$ORT_VERSION/$ORT_ARCHIVE"
ORT_SHA256="49ae8e3a66ccb18d98ad3fe7f5906b6d7887df8a5edd40f49eb2b14e20885809"
SEA_COMMIT="3c5acd8135d64c4ce62ebe965c70c67fd9d01d1c"

mkdir -p "$VENDOR/downloads" "$VENDOR/onnxruntime" "$VENDOR/sea-g2p"

# Purpose: reuse a verified ORT archive across local/CI builds.
if [ ! -f "$VENDOR/onnxruntime/lib/libonnxruntime.dylib" ]; then
  if [ ! -f "$VENDOR/downloads/$ORT_ARCHIVE" ]; then
    curl -fL --retry 3 -o "$VENDOR/downloads/$ORT_ARCHIVE.part" "$ORT_URL"
    mv "$VENDOR/downloads/$ORT_ARCHIVE.part" "$VENDOR/downloads/$ORT_ARCHIVE"
  fi
  echo "$ORT_SHA256  $VENDOR/downloads/$ORT_ARCHIVE" | shasum -a 256 -c -
  rm -rf "$VENDOR/onnxruntime-extract"
  mkdir -p "$VENDOR/onnxruntime-extract"
  tar -xzf "$VENDOR/downloads/$ORT_ARCHIVE" -C "$VENDOR/onnxruntime-extract"
  ORT_SRC="$(find "$VENDOR/onnxruntime-extract" -type d -name include | head -1 | xargs dirname)"
  mkdir -p "$VENDOR/onnxruntime/include" "$VENDOR/onnxruntime/lib"
  cp "$ORT_SRC/include/"*.h "$VENDOR/onnxruntime/include/"
  cp "$ORT_SRC/lib/libonnxruntime.$ORT_VERSION.dylib" "$VENDOR/onnxruntime/lib/libonnxruntime.dylib"
  cp "$ORT_SRC/LICENSE" "$VENDOR/onnxruntime/LICENSE" 2>/dev/null || true
  cp "$ORT_SRC/ThirdPartyNotices.txt" "$VENDOR/onnxruntime/ThirdPartyNotices.txt" 2>/dev/null || true
fi

# Purpose: build sea-g2p universal from the pinned v0.13.0 commit.
if [ ! -f "$VENDOR/sea-g2p/libsea_g2p_rs.dylib" ]; then
  if [ ! -d "$VENDOR/sea-g2p-src/.git" ]; then
    git clone --filter=blob:none https://github.com/pnnbao97/sea-g2p.git "$VENDOR/sea-g2p-src"
  fi
  git -C "$VENDOR/sea-g2p-src" fetch --depth 1 origin "$SEA_COMMIT"
  git -C "$VENDOR/sea-g2p-src" checkout --detach "$SEA_COMMIT"
  test "$(git -C "$VENDOR/sea-g2p-src" rev-parse HEAD)" = "$SEA_COMMIT"
  # Purpose: fail with a readable error if the Rust toolchain is missing.
  command -v rustup >/dev/null 2>&1 || { echo "error: rustup not found in PATH=$PATH" >&2; exit 127; }
  command -v cargo >/dev/null 2>&1 || { echo "error: cargo not found in PATH=$PATH" >&2; exit 127; }
  rustup target add aarch64-apple-darwin x86_64-apple-darwin
  export MACOSX_DEPLOYMENT_TARGET=15.0
  cargo build --manifest-path "$VENDOR/sea-g2p-src/Cargo.toml" --release --locked \
    --no-default-features --features capi --target aarch64-apple-darwin
  cargo build --manifest-path "$VENDOR/sea-g2p-src/Cargo.toml" --release --locked \
    --no-default-features --features capi --target x86_64-apple-darwin
  lipo -create \
    "$VENDOR/sea-g2p-src/target/aarch64-apple-darwin/release/libsea_g2p_rs.dylib" \
    "$VENDOR/sea-g2p-src/target/x86_64-apple-darwin/release/libsea_g2p_rs.dylib" \
    -output "$VENDOR/sea-g2p/libsea_g2p_rs.dylib"
  cp "$VENDOR/sea-g2p-src/LICENSE" "$VENDOR/sea-g2p/LICENSE" 2>/dev/null || true
fi

# Purpose: fail the build if either engine lost a required architecture.
for lib in "$VENDOR/onnxruntime/lib/libonnxruntime.dylib" "$VENDOR/sea-g2p/libsea_g2p_rs.dylib"; do
  archs="$(lipo -archs "$lib")"
  case "$archs" in *arm64*) ;; *) echo "missing arm64 in $lib: $archs" >&2; exit 1;; esac
  case "$archs" in *x86_64*) ;; *) echo "missing x86_64 in $lib: $archs" >&2; exit 1;; esac
done
