#!/bin/sh
#
# Download the pinned FPS unlock helper release asset into the SwiftPM
# resources. The binary is deliberately not committed to this repository.
#
# Usage:
#   Scripts/fetch_fps_unlock.sh
#   FPS_UNLOCK_TAG=v0.1.1 Scripts/fetch_fps_unlock.sh
#
set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
REPO="${FPS_UNLOCK_REPO:-git8e/whisky-yaagl-fps-unlock}"
TAG="${FPS_UNLOCK_TAG:-$(tr -d '[:space:]' < "$ROOT/Scripts/fps-unlock-version.txt")}"
PINNED_SHA256="$(tr -d '[:space:]' < "$ROOT/Scripts/fps-unlock-sha256.txt" 2>/dev/null || true)"
DEST="$ROOT/WhiskyKit/Sources/WhiskyKit/Resources/hk4e-fps-unlock.exe"
ASSET="hk4e-fps-unlock.exe"
CHECKSUM_ASSET="$ASSET.sha256"

if [ -z "$TAG" ]; then
    echo "error: helper tag is empty" >&2
    exit 1
fi

if [ -f "$DEST" ]; then
    CURRENT="$(shasum -a 256 "$DEST" 2>/dev/null | awk '{print $1}' || sha256sum "$DEST" | awk '{print $1}')"
    EXPECTED_FILE="$ROOT/.helper-checksum"
    TAG_FILE="$ROOT/.helper-tag"
    if [ -f "$EXPECTED_FILE" ] && [ -f "$TAG_FILE" ] \
        && [ "$(cat "$TAG_FILE")" = "$TAG" ] \
        && [ "$(cat "$EXPECTED_FILE")" = "$CURRENT" ] \
        && { [ -z "$PINNED_SHA256" ] || [ "$PINNED_SHA256" = "$CURRENT" ]; }; then
        echo "==> FPS unlock helper is already up to date"
        exit 0
    fi
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/fps-unlock.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

BASE="https://github.com/$REPO/releases/download/$TAG"
echo "==> Downloading $REPO $TAG"
curl --fail --location --retry 3 --retry-delay 2 \
    "$BASE/$ASSET" -o "$TMP/$ASSET"
curl --fail --location --retry 3 --retry-delay 2 \
    "$BASE/$CHECKSUM_ASSET" -o "$TMP/$CHECKSUM_ASSET"

EXPECTED="$(awk 'NR == 1 {print $1}' "$TMP/$CHECKSUM_ASSET")"
ACTUAL="$(shasum -a 256 "$TMP/$ASSET" 2>/dev/null | awk '{print $1}' || sha256sum "$TMP/$ASSET" | awk '{print $1}')"
if [ -n "$PINNED_SHA256" ] && [ "$EXPECTED" != "$PINNED_SHA256" ]; then
    echo "error: release checksum does not match the pinned checksum" >&2
    echo "release: $EXPECTED" >&2
    echo "pinned:  $PINNED_SHA256" >&2
    exit 1
fi
if [ -n "$PINNED_SHA256" ]; then
    EXPECTED="$PINNED_SHA256"
fi
if [ -z "$EXPECTED" ] || [ "$EXPECTED" != "$ACTUAL" ]; then
    echo "error: checksum mismatch for $ASSET" >&2
    echo "expected: $EXPECTED" >&2
    echo "actual:   $ACTUAL" >&2
    exit 1
fi

mkdir -p "$(dirname "$DEST")"
cp "$TMP/$ASSET" "$DEST"
chmod 0755 "$DEST"
printf '%s\n' "$ACTUAL" > "$ROOT/.helper-checksum"
printf '%s\n' "$TAG" > "$ROOT/.helper-tag"
echo "==> Installed $DEST ($ACTUAL)"
