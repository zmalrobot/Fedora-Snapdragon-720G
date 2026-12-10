#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT_DIR/src"
ROOTFS="$ROOT_DIR/rootfs"
BTOP_SRC="$SRC/btop"

echo "=== [04] Cloning & building zmalrobot/btop (miatoll-joyeuse, Adreno 618 GPU support) ==="
if [ ! -d "$BTOP_SRC/.git" ]; then
  git clone --depth 1 -b miatoll-joyeuse https://github.com/zmalrobot/btop.git "$BTOP_SRC"
else
  git -C "$BTOP_SRC" fetch --depth 1 origin miatoll-joyeuse
  git -C "$BTOP_SRC" reset --hard origin/miatoll-joyeuse
fi

sudo podman run --rm --privileged --arch=arm64 \
  -v "$BTOP_SRC":/src:Z \
  -v "$ROOTFS":/target:Z \
  registry.fedoraproject.org/fedora:44 \
  /bin/bash -euc '
    dnf5 -y install gcc-c++ make
    cd /src
    make clean
    make -j"$(nproc)" GPU_SUPPORT=true ADDFLAGS="-DGPU_SUPPORT"
    install -Dm755 bin/btop /target/usr/local/bin/btop
    [ -f Img/icon.svg ] && install -Dm644 Img/icon.svg /target/usr/share/icons/hicolor/scalable/apps/btop.svg || true
    [ -f Img/icon.png ] && install -Dm644 Img/icon.png /target/usr/share/icons/hicolor/48x48/apps/btop.png || true
    [ -f btop.desktop ] && install -Dm644 btop.desktop /target/usr/share/applications/btop.desktop || true
    sed -i "s|^Exec=.*|Exec=/usr/local/bin/btop|" /target/usr/share/applications/btop.desktop 2>/dev/null || true
  '

echo "=== [04] Custom btop++ (Adreno 618) installed ==="
