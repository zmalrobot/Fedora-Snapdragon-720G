#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ROOTFS="$ROOT_DIR/rootfs"
DL="$ROOT_DIR/src/downloads"
DEVICE_USER="${DEVICE_USER:-fedora}"
USER_HOME="$ROOTFS/home/$DEVICE_USER"

mkdir -p "$DL"

echo "=== [03] Installing optional desktop/dev/gaming apps from official upstream sources ==="

# 1. Visual Studio Code (ARM64 official RPM)
echo "-> Downloading VS Code (linux-rpm-arm64)..."
curl -fsSL -o "$DL/vscode-arm64.rpm" "https://code.visualstudio.com/sha/download?build=stable&os=linux-rpm-arm64"
sudo rpm --root="$ROOTFS" -Uvh --nodeps --replacepkgs --ignorearch "$DL/vscode-arm64.rpm"

# 2. YouTube Music Desktop (ARM64 official GitHub release RPM)
echo "-> Downloading YouTube Music (aarch64 RPM)..."
YTM_URL=$(curl -fsSL https://api.github.com/repos/th-ch/youtube-music/releases/latest \
  | python3 -c 'import sys, json; r=json.load(sys.stdin); print(next(a["browser_download_url"] for a in r["assets"] if a["name"].endswith(".aarch64.rpm")))')
curl -fsSL -o "$DL/youtube-music-aarch64.rpm" "$YTM_URL"
sudo rpm --root="$ROOTFS" -Uvh --nodeps --replacepkgs --ignorearch "$DL/youtube-music-aarch64.rpm"

# 3. .NET 10 & 11 SDK (linux-arm64 official Microsoft installer)
echo "-> Installing .NET 10 & 11 SDK (linux-arm64)..."
curl -fsSL -o "$DL/dotnet-install.sh" "https://dot.net/v1/dotnet-install.sh"
chmod +x "$DL/dotnet-install.sh"
sudo mkdir -p "$ROOTFS/usr/share/dotnet"
sudo "$DL/dotnet-install.sh" --channel 10.0 --architecture arm64 --install-dir "$ROOTFS/usr/share/dotnet"
sudo "$DL/dotnet-install.sh" --channel 11.0 --architecture arm64 --install-dir "$ROOTFS/usr/share/dotnet" || true
sudo ln -sf /usr/share/dotnet/dotnet "$ROOTFS/usr/local/bin/dotnet"

# 4. Steam via FEX-Emu (extract official steam.deb launcher + default.erofs)
echo "-> Configuring FEX-Emu + official Steam launcher..."
sudo mkdir -p "$USER_HOME/.fex-emu"
sudo tee "$USER_HOME/.fex-emu/thunks.json" > /dev/null << 'EOF'
{
  "ThunksDB": {
    "GL": 1,
    "Vulkan": 1
  }
}
EOF
sudo tee "$USER_HOME/.fex-emu/Config.json" > /dev/null << EOF
{
  "Config": {
    "RootFS": "default.erofs",
    "ThunkConfig": "/home/$DEVICE_USER/.fex-emu/thunks.json",
    "Multiblock": "1",
    "HalfBarrierTSOEnabled": "1",
    "VectorTSOEnabled": "0",
    "MemcpySetTSOEnabled": "0",
    "X87ReducedPrecision": "1",
    "SilentLog": "1"
  }
}
EOF
sudo chown -R 1000:1000 "$USER_HOME/.fex-emu"

curl -fsSL -o "$DL/steam.deb" "https://cdn.fastly.steamstatic.com/client/installer/steam.deb"
mkdir -p "$DL/steam-extract"
(cd "$DL/steam-extract" && ar x "$DL/steam.deb")
sudo mkdir -p "$ROOTFS/opt/steam-launcher"
sudo tar xf "$DL/steam-extract"/data.tar.* -C "$ROOTFS/opt/steam-launcher"
rm -rf "$DL/steam-extract"

sudo tee "$ROOTFS/usr/local/bin/steam-fex" > /dev/null << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
cd "$HOME"
export PATH="/opt/steam-launcher/usr/bin:$PATH"
export STEAMSCRIPT="/opt/steam-launcher/usr/bin/steam"
export STEAM_DISABLE_GPU_SANDBOX=1
export MESA_VK_WSI_PRESENT_MODE=mailbox
EXTRA_ARGS=()
if [ $# -eq 0 ]; then
  EXTRA_ARGS+=("steam://open/minigameslist")
fi
exec FEXInterpreter /usr/bin/bash -c 'exec /opt/steam-launcher/usr/bin/steam -no-cef-sandbox -cef-disable-gpu -cef-disable-gpu-compositing -nofriendsui -nochatui -noverifyfiles "$@"' -- "${EXTRA_ARGS[@]}" "$@"
EOF
sudo chmod +x "$ROOTFS/usr/local/bin/steam-fex"

sudo tee "$ROOTFS/usr/share/applications/steam-fex.desktop" > /dev/null << 'EOF'
[Desktop Entry]
Type=Application
Name=Steam (FEX-Emu)
Comment=Launch Steam x86_64 via FEX-Emu with Mesa Turnip Vulkan
Exec=/usr/local/bin/steam-fex %U
Icon=steam
Categories=Game;
Terminal=false
EOF

# 5. First-boot Flathub ONLYOFFICE Desktop Editors service
sudo tee "$ROOTFS/etc/systemd/system/firstboot-onlyoffice.service" > /dev/null << 'EOF'
[Unit]
Description=Install ONLYOFFICE Desktop Editors from Flathub on first online boot
After=network-online.target
Wants=network-online.target
ConditionPathExists=!/var/lib/onlyoffice-installed

[Service]
Type=oneshot
ExecStart=/bin/bash -ec 'flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo && flatpak install -y flathub org.onlyoffice.desktopeditors && touch /var/lib/onlyoffice-installed'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
sudo ln -sf /etc/systemd/system/firstboot-onlyoffice.service "$ROOTFS/etc/systemd/system/multi-user.target.wants/firstboot-onlyoffice.service"

echo "=== [03] Optional apps installed ==="
