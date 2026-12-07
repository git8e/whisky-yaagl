#!/bin/bash
#
# Builds the universal Dock icon template dylib that Whisky injects into Wine.
#
# Wine replaces its Dock icon with the executable's icon after the window
# appears. The launch beacon cannot control that final tile, so this small
# Objective-C shim wraps -[NSApplication setApplicationIconImage:] and applies
# the same macOS-style template as the Swift launch-beacon renderer.
#
# Usage: Scripts/build_icon_template.sh <output.dylib>

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT="${1:?usage: Scripts/build_icon_template.sh <output.dylib>}"
SOURCE="$ROOT/Scripts/IconTemplate/WhiskyIconTemplate.m"

mkdir -p "$(dirname "$OUTPUT")"
TMPDIR="$(mktemp -d "${TMPDIR:-/tmp}/whisky-icon-template.XXXXXX")"
trap 'rm -rf "$TMPDIR"' EXIT

CLANG="$(xcrun --find clang 2>/dev/null || command -v clang)"
LIPO="$(xcrun --find lipo 2>/dev/null || command -v lipo)"
SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"

for ARCH in arm64 x86_64; do
    "$CLANG" \
        -arch "$ARCH" \
        -isysroot "$SDKROOT" \
        -mmacosx-version-min=14.0 \
        -O2 \
        -Wall \
        -dynamiclib \
        -fobjc-arc \
        -fblocks \
        -framework AppKit \
        -framework CoreGraphics \
        -framework ImageIO \
        -Wl,-install_name,@rpath/WhiskyIconTemplate.dylib \
        -o "$TMPDIR/WhiskyIconTemplate-$ARCH.dylib" \
        "$SOURCE"
done

"$LIPO" -create \
    "$TMPDIR/WhiskyIconTemplate-arm64.dylib" \
    "$TMPDIR/WhiskyIconTemplate-x86_64.dylib" \
    -output "$OUTPUT"

/usr/bin/codesign --force --sign - "$OUTPUT"
/usr/bin/codesign --verify --strict "$OUTPUT"
