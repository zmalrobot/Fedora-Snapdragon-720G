#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
SCRIPTS="$ROOT_DIR/scripts"

usage() {
  cat << 'EOF'
Fedora 44 aarch64 + KDE Plasma Mobile Builder for Snapdragon 720G (SM7125 / miatoll)

Usage:
  ./build.sh [options]

Environment variables (all optional):
  PANEL_VARIANT=huaxing        LCD panel DTB variant: huaxing (default) or tianma
  DEVICE_USER=fedora           Default login/sudo username on the phone (default: fedora)
  DEVICE_PASS=1234             Default password & lockscreen PIN (default: 1234)
  DEVICE_LOCALE=en_US.UTF-8    System locale (e.g. en_US.UTF-8, it_IT.UTF-8)
  DEVICE_TZ=UTC                Timezone (e.g. UTC, Europe/Rome)
  WIFI_SSID=""                 Optional Wi-Fi SSID to pre-configure for autoconnect
  WIFI_PSK=""                  Optional Wi-Fi WPA2/WPA3 passphrase (requires WIFI_SSID)
  SSH_PUBKEY_FILE=""           Optional path to an SSH public key to authorize on boot
  INSTALL_EXTRA_APPS=1         Set to 0 to skip optional apps (VS Code, .NET, YT Music, Steam/FEX)

Examples:
  ./build.sh
  PANEL_VARIANT=huaxing WIFI_SSID="MyWiFi" WIFI_PSK="secret" SSH_PUBKEY_FILE=~/.ssh/id_ed25519.pub ./build.sh
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

export PANEL_VARIANT="${PANEL_VARIANT:-huaxing}"
export DEVICE_USER="${DEVICE_USER:-fedora}"
export DEVICE_PASS="${DEVICE_PASS:-1234}"
export DEVICE_LOCALE="${DEVICE_LOCALE:-en_US.UTF-8}"
export DEVICE_TZ="${DEVICE_TZ:-UTC}"
export INSTALL_EXTRA_APPS="${INSTALL_EXTRA_APPS:-1}"

echo "================================================================"
echo " Fedora 44 aarch64 + KDE Plasma Mobile — Snapdragon 720G Builder"
echo " Panel: $PANEL_VARIANT | User: $DEVICE_USER | Extra apps: $INSTALL_EXTRA_APPS"
echo "================================================================"

mkdir -p "$ROOT_DIR/src" "$ROOT_DIR/rootfs" "$ROOT_DIR/out"

bash "$SCRIPTS/01_build_kernel.sh"
bash "$SCRIPTS/02_build_rootfs.sh"

if [ "$INSTALL_EXTRA_APPS" = "1" ]; then
  bash "$SCRIPTS/03_install_apps.sh"
fi

bash "$SCRIPTS/04_build_btop.sh"
bash "$SCRIPTS/05_pack_images.sh"
sudo bash "$SCRIPTS/06_verify_build.sh"

echo ""
echo "Build & pre-flash verification complete!"
echo "Outputs are ready in: $ROOT_DIR/out/"
echo "To flash in Fastboot mode, run: $SCRIPTS/flash_fedora.sh $ROOT_DIR/out"
