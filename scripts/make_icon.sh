#!/bin/bash
# Renders the custom vector mark into app, menu bar, and wordmark-companion artwork.
set -euo pipefail
cd "$(dirname "$0")/.."

ICON_TMP=$(mktemp -d)
trap 'rm -rf "$ICON_TMP"' EXIT
export SWIFT_MODULECACHE_PATH="${SWIFT_MODULECACHE_PATH:-$ICON_TMP/swift-cache}"
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$ICON_TMP/clang-cache}"
swift scripts/Icon.swift "$ICON_TMP/icon.png" Resources/MenuBarIcon.pdf "$ICON_TMP/mark.png" >/dev/null
# The dot-less tile sits beside the "Pasteds." wordmark, which already carries the dot.
sips -z 256 256 "$ICON_TMP/mark.png" --out Resources/AppMark.png >/dev/null
ICON_SET="$ICON_TMP/AppIcon.iconset"
mkdir -p "$ICON_SET"
for s in 16 32 128 256 512; do
  sips -z "$s" "$s" "$ICON_TMP/icon.png" --out "$ICON_SET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z "$d" "$d" "$ICON_TMP/icon.png" --out "$ICON_SET/icon_${s}x${s}@2x.png" >/dev/null
done

# ICNS is a container of size-specific PNGs. Packing it directly also works on
# macOS installations whose iconutil rejects otherwise valid iconset folders.
python3 - "$ICON_SET" Resources/AppIcon.icns <<'PY'
import pathlib, struct, sys
folder, destination = map(pathlib.Path, sys.argv[1:])
representations = [
    (b'icp4', 'icon_16x16.png'),
    (b'icp5', 'icon_32x32.png'),
    (b'icp6', 'icon_32x32@2x.png'),
    (b'ic07', 'icon_128x128.png'),
    (b'ic08', 'icon_256x256.png'),
    (b'ic09', 'icon_512x512.png'),
    (b'ic10', 'icon_512x512@2x.png'),
    (b'ic11', 'icon_16x16@2x.png'),
    (b'ic12', 'icon_32x32@2x.png'),
    (b'ic13', 'icon_128x128@2x.png'),
    (b'ic14', 'icon_256x256@2x.png'),
]
chunks = []
for kind, filename in representations:
    data = (folder / filename).read_bytes()
    chunks.append(kind + struct.pack('>I', len(data) + 8) + data)
body = b''.join(chunks)
destination.write_bytes(b'icns' + struct.pack('>I', len(body) + 8) + body)
PY
cp "$ICON_TMP/icon.png" Resources/AppIcon.png
echo "Icon → Resources/AppIcon.icns"
echo "Menu bar → Resources/MenuBarIcon.pdf"
echo "Wordmark companion → Resources/AppMark.png"
