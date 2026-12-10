#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ROOTFS="$ROOT_DIR/rootfs"
OUT="$ROOT_DIR/out"
PANEL_VARIANT="${PANEL_VARIANT:-huaxing}"
KREL=$(cat "$OUT/kernel/kernelrelease.txt")

echo "=== [05] Installing kernel modules ($KREL) into rootfs ==="
sudo mkdir -p "$ROOTFS/usr/lib/modules" "$ROOTFS/boot"
sudo rm -rf "$ROOTFS/usr/lib/modules/$KREL"
sudo cp -a "$OUT/kernel-modules/lib/modules/$KREL" "$ROOTFS/usr/lib/modules/"
sudo cp "$OUT/kernel/Image.gz" "$ROOTFS/boot/vmlinuz-$KREL"
sudo cp "$OUT/kernel/sm7125-xiaomi-joyeuse-${PANEL_VARIANT}.dtb" "$ROOTFS/boot/sm7125-xiaomi-joyeuse-${PANEL_VARIANT}.dtb"

echo "=== [05] Running depmod & generating dracut initramfs (aarch64) ==="
PANEL_MOD="panel-huaxing-ft8756 ft8756"
[ "$PANEL_VARIANT" = "tianma" ] && PANEL_MOD="panel-tianma-nt36672a novatek-nvt-ts"

sudo podman run --rm --privileged --arch=arm64 \
  -v "$ROOTFS":/target:Z \
  registry.fedoraproject.org/fedora:44 \
  chroot /target /bin/bash -euc "
    depmod -a '$KREL'
    dracut --force --no-hostonly --kver '$KREL' \
      --add-drivers '$PANEL_MOD qcom_q6v5_pas' \
      '/boot/initramfs-$KREL.img'
  "

sudo cp "$ROOTFS/boot/initramfs-$KREL.img" "$OUT/kernel/initramfs-$KREL.img"

echo "=== [05] Building Android boot.img (non-overlapping ramdisk_offset=0x02000000) ==="
cat "$OUT/kernel/Image.gz" "$OUT/kernel/sm7125-xiaomi-joyeuse-${PANEL_VARIANT}.dtb" > "$OUT/kernel/Image.gz-dtb"
sudo mkbootimg \
  --kernel "$OUT/kernel/Image.gz-dtb" \
  --ramdisk "$OUT/kernel/initramfs-$KREL.img" \
  --pagesize 4096 \
  --base 0x00000000 \
  --kernel_offset 0x00008000 \
  --ramdisk_offset 0x02000000 \
  --second_offset 0x00000000 \
  --tags_offset 0x00000100 \
  --cmdline "root=LABEL=fedora-miatoll rootfstype=ext4 rw rootwait console=tty0" \
  -o "$OUT/boot.img"
sudo chown "$(id -un):$(id -gn)" "$OUT/boot.img"

echo "=== [05] Building 4096B ext4 rootfs image & Android sparse image ==="
USED_MB=$(sudo du -sm "$ROOTFS" | awk '{print $1}')
IMG_MB=$((USED_MB + 2048))
echo "Rootfs used: ${USED_MB} MiB -> creating ${IMG_MB} MiB ext4 image..."

RAW_IMG="$OUT/rootfs-raw.img"
SPARSE_IMG="$OUT/rootfs-sparse.img"
sudo rm -f "$RAW_IMG" "$SPARSE_IMG"
truncate -s "${IMG_MB}M" "$RAW_IMG"
sudo mkfs.ext4 -F -b 4096 -L fedora-miatoll -d "$ROOTFS" "$RAW_IMG"
sudo e2fsck -fy "$RAW_IMG" || true
sudo chown "$(id -un):$(id -gn)" "$RAW_IMG"

img2simg "$RAW_IMG" "$SPARSE_IMG"
rm -f "$RAW_IMG"

cp "$ROOT_DIR/scripts/flash_fedora.sh" "$OUT/flash_fedora.sh"
chmod +x "$OUT/flash_fedora.sh"

(cd "$OUT" && sha256sum boot.img rootfs-sparse.img flash_fedora.sh > SHA256SUMS)
ls -lh "$OUT/boot.img" "$OUT/rootfs-sparse.img" "$OUT/SHA256SUMS"
echo "=== [05] Image packaging complete ==="
