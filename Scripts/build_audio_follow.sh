#!/bin/bash
#
# Builds the compatibility "follow the macOS system output device" dylib that
# Whisky injects into older Wine runtimes (new runtimes implement this natively).
#
# Wine's CoreAudio driver binds a render stream to the output device that was
# the system default when the stream started. This shim retargets running
# streams when the default changes, so a game keeps making sound after the user
# switches to headphones, AirPods, HDMI, and so on.
#
# Omitted for runtimes with the native implementation; older runtimes always
# receive it. Enabling or disabling audio-follow requires no user setting.
#
# Usage: Scripts/build_audio_follow.sh <output.dylib>

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT="${1:?usage: Scripts/build_audio_follow.sh <output.dylib>}"
SOURCE="$ROOT/Scripts/AudioFollow/WhiskyAudioFollow.c"

mkdir -p "$(dirname "$OUTPUT")"
TMPDIR="$(mktemp -d "${TMPDIR:-/tmp}/whisky-audio-follow.XXXXXX")"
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
        -framework AudioToolbox \
        -framework CoreAudio \
        -Wl,-install_name,@rpath/WhiskyAudioFollow.dylib \
        -o "$TMPDIR/WhiskyAudioFollow-$ARCH.dylib" \
        "$SOURCE"
done

"$LIPO" -create \
    "$TMPDIR/WhiskyAudioFollow-arm64.dylib" \
    "$TMPDIR/WhiskyAudioFollow-x86_64.dylib" \
    -output "$OUTPUT"

/usr/bin/codesign --force --sign - "$OUTPUT"
/usr/bin/codesign --verify --strict "$OUTPUT"
