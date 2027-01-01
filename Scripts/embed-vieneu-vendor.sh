#!/bin/sh
# Purpose: embed and sign the bundled VieNeu native engines in the app.
set -eu

ROOT="${SRCROOT:-$(pwd)}"
VENDOR="$ROOT/VendorGenerated"
FRAMEWORKS="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH"
RESOURCES="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
mkdir -p "$FRAMEWORKS" "$RESOURCES/VieNeuLicenses"

# Purpose: copy engines beside the executable's Frameworks search path.
cp "$VENDOR/onnxruntime/lib/libonnxruntime.dylib" "$FRAMEWORKS/libonnxruntime.dylib"
cp "$VENDOR/sea-g2p/libsea_g2p_rs.dylib" "$FRAMEWORKS/libsea_g2p_rs.dylib"
install_name_tool -id "@rpath/libonnxruntime.dylib" "$FRAMEWORKS/libonnxruntime.dylib"
install_name_tool -id "@rpath/libsea_g2p_rs.dylib" "$FRAMEWORKS/libsea_g2p_rs.dylib"

# Purpose: ship upstream licence notices with the engines.
cp "$VENDOR/onnxruntime/LICENSE" "$RESOURCES/VieNeuLicenses/ONNXRuntime-LICENSE.txt" 2>/dev/null || true
cp "$VENDOR/onnxruntime/ThirdPartyNotices.txt" "$RESOURCES/VieNeuLicenses/ONNXRuntime-ThirdPartyNotices.txt" 2>/dev/null || true
cp "$VENDOR/sea-g2p/LICENSE" "$RESOURCES/VieNeuLicenses/sea-g2p-LICENSE.txt" 2>/dev/null || true

# Purpose: sign nested engines with the app identity before app signing.
IDENTITY="${EXPANDED_CODE_SIGN_IDENTITY:-}"
if [ -n "$IDENTITY" ] && [ "$IDENTITY" != "-" ]; then
  codesign --force --sign "$IDENTITY" --timestamp=none "$FRAMEWORKS/libonnxruntime.dylib"
  codesign --force --sign "$IDENTITY" --timestamp=none "$FRAMEWORKS/libsea_g2p_rs.dylib"
else
  codesign --force --sign - "$FRAMEWORKS/libonnxruntime.dylib"
  codesign --force --sign - "$FRAMEWORKS/libsea_g2p_rs.dylib"
fi
codesign --verify --strict "$FRAMEWORKS/libonnxruntime.dylib"
codesign --verify --strict "$FRAMEWORKS/libsea_g2p_rs.dylib"
