#!/usr/bin/env bash
set -euo pipefail

DIR="${1:-$(cd "$(dirname "$0")" && pwd)}"

# If release chunks (rootfs-sparse.img.zst.part*) exist and rootfs-sparse.img does not, reassemble automatically
if [ ! -f "$DIR/rootfs-sparse.img" ] && ls "$DIR"/rootfs-sparse.img.zst.part* >/dev/null 2>&1; then
  echo "Reassembling & decompressing rootfs-sparse.img from split zstd chunks..."
  cat "$DIR"/rootfs-sparse.img.zst.part* | zstd -d -o "$DIR/rootfs-sparse.img"
fi

for f in "$DIR/boot.img" "$DIR/rootfs-sparse.img"; do
  if [ ! -f "$f" ]; then
    echo "ERROR: Missing $f"
    exit 1
  fi
done

PROD=$(fastboot getvar product 2>&1 | awk '/product:/{print tolower($2)}')
if [ "$PROD" != "joyeuse" ]; then
  echo "ERROR: Expected Fastboot product 'joyeuse' (Redmi Note 9 Pro), got '${PROD:-none}'."
  echo "Make sure your phone is connected in Fastboot mode (Vol Down + Power)."
  exit 1
fi

echo "Flashing Fedora 44 aarch64 (mainline 6.14.7) to Redmi Note 9 Pro (joyeuse)..."
echo "NOTE: This erases 'dtbo' (Android overlay) and flashes ONLY 'boot' and 'userdata'."
fastboot erase dtbo
fastboot flash boot "$DIR/boot.img"
fastboot flash userdata "$DIR/rootfs-sparse.img"
echo "Flash complete! Rebooting into Fedora 44 + KDE Plasma Mobile..."
fastboot reboot
