#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT_DIR/src"
OUT="$ROOT_DIR/out"
KDIR="$SRC/linux-sm7125"
LOG="$OUT/kernel_patches.log"
PANEL_VARIANT="${PANEL_VARIANT:-huaxing}"

mkdir -p "$SRC" "$OUT/kernel" "$OUT/kernel-modules"
: > "$LOG"

echo "=== [01] Cloning sm7125-mainline Linux 6.14.7 ==="
if [ ! -d "$KDIR/.git" ]; then
  git clone --depth 1 -b linux-6.14.7 https://github.com/sm7125-mainline/linux.git "$KDIR"
fi

echo "=== [01] Cloning community sm7125 patch repositories ==="
[ -d "$SRC/pm6150-charger-mainline/.git" ] || git clone --depth 1 https://github.com/asidko/pm6150-charger-mainline.git "$SRC/pm6150-charger-mainline"
[ -d "$SRC/qcom-camss-mainline/.git" ] || git clone --depth 1 https://github.com/asidko/qcom-camss-mainline.git "$SRC/qcom-camss-mainline"

cd "$KDIR"
git checkout -- . 2>/dev/null || true

echo "=== [01] Applying clean community patches ==="
for repo in pm6150-charger-mainline qcom-camss-mainline; do
  if [ -d "$SRC/$repo/patches" ]; then
    for p in "$SRC/$repo/patches"/*.patch; do
      [ -e "$p" ] || continue
      if git apply --check "$p" 2>/dev/null; then
        git apply "$p"
        echo "APPLIED: $repo/$(basename "$p")" | tee -a "$LOG"
      else
        echo "SKIPPED (conflict/already applied): $repo/$(basename "$p")" | tee -a "$LOG"
      fi
    done
  fi
done

# Ensure qcom_qg exposes SCOPE_SYSTEM so UPower DisplayDevice reports battery % and icon
if [ -f drivers/power/supply/qcom_qg.c ]; then
  sed -i 's/POWER_SUPPLY_SCOPE_DEVICE/POWER_SUPPLY_SCOPE_SYSTEM/g' drivers/power/supply/qcom_qg.c
fi

echo "=== [01] Fetching sm7125-mainline kernel defconfig ==="
curl -fsSL -o "$KDIR/.config" \
  "https://raw.githubusercontent.com/sm7125-mainline/pmaports/master/device/testing/linux-postmarketos-qcom-sm7125/config-postmarketos-qcom-sm7125.aarch64"

echo "=== [01] Enabling Fedora, FEX-Emu, and USB RNDIS kernel options ==="
./scripts/config --set-str CONFIG_LOCALVERSION "-fedora-sm7125"
./scripts/config --enable CONFIG_BINFMT_MISC
./scripts/config --enable CONFIG_EXT4_FS
./scripts/config --enable CONFIG_SQUASHFS
./scripts/config --enable CONFIG_OVERLAY_FS
./scripts/config --enable CONFIG_USER_NS
./scripts/config --enable CONFIG_RD_ZSTD
./scripts/config --enable CONFIG_RD_GZIP
./scripts/config --enable CONFIG_USB_ETH
./scripts/config --enable CONFIG_USB_ETH_RNDIS

# Bind-mount to a space-free path if ROOT_DIR contains spaces (Linux Makefile requirement)
BUILD_MNT="/tmp/linux-sm7125-build-$$"
MODS_MNT="/tmp/linux-sm7125-mods-$$"
cleanup() {
  sudo umount "$BUILD_MNT" 2>/dev/null || true
  sudo umount "$MODS_MNT" 2>/dev/null || true
  rmdir "$BUILD_MNT" "$MODS_MNT" 2>/dev/null || true
}
trap cleanup EXIT

mkdir -p "$BUILD_MNT" "$MODS_MNT"
sudo mount --bind "$KDIR" "$BUILD_MNT"
sudo mount --bind "$OUT/kernel-modules" "$MODS_MNT"

echo "=== [01] Cross-compiling kernel, DTBs, and modules (aarch64) ==="
make -C "$BUILD_MNT" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- olddefconfig
make -C "$BUILD_MNT" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" Image.gz dtbs modules

rm -rf "$MODS_MNT/lib"
make -C "$BUILD_MNT" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- INSTALL_MOD_PATH="$MODS_MNT" modules_install

KREL=$(make -s -C "$BUILD_MNT" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- kernelrelease)
echo "$KREL" > "$OUT/kernel/kernelrelease.txt"
cp "$BUILD_MNT/arch/arm64/boot/Image.gz" "$OUT/kernel/Image.gz"
cp "$BUILD_MNT/arch/arm64/boot/dts/qcom/sm7125-xiaomi-joyeuse-${PANEL_VARIANT}.dtb" "$OUT/kernel/sm7125-xiaomi-joyeuse-${PANEL_VARIANT}.dtb"

echo "=== [01] Kernel build complete: $KREL (DTB: joyeuse-${PANEL_VARIANT}) ==="
