#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT_DIR/src"
ROOTFS="$ROOT_DIR/rootfs"

DEVICE_USER="${DEVICE_USER:-fedora}"
DEVICE_PASS="${DEVICE_PASS:-1234}"
DEVICE_LOCALE="${DEVICE_LOCALE:-en_US.UTF-8}"
DEVICE_TZ="${DEVICE_TZ:-UTC}"
WIFI_SSID="${WIFI_SSID:-}"
WIFI_PSK="${WIFI_PSK:-}"
SSH_PUBKEY_FILE="${SSH_PUBKEY_FILE:-}"

mkdir -p "$SRC" "$ROOTFS"

echo "=== [02] Bootstrapping Fedora 44 aarch64 rootfs with KDE Plasma Mobile ==="
sudo podman pull --arch=arm64 registry.fedoraproject.org/fedora:44

sudo podman run --rm --privileged --arch=arm64 \
  -v "$ROOTFS":/target:Z \
  -e DEVICE_USER="$DEVICE_USER" \
  -e DEVICE_PASS="$DEVICE_PASS" \
  -e DEVICE_LOCALE="$DEVICE_LOCALE" \
  -e DEVICE_TZ="$DEVICE_TZ" \
  registry.fedoraproject.org/fedora:44 \
  bash -euc '
    mkdir -p /target/etc/dnf
    dnf -y --use-host-config --installroot=/target --releasever=44 --setopt=install_weak_deps=False install --skip-unavailable \
      fedora-release filesystem basesystem bash coreutils util-linux \
      systemd systemd-pam systemd-udev systemd-resolved \
      dnf5 upower powerdevil qcom-firmware atheros-firmware qrtr rmtfs tqftpserv \
      dracut dracut-config-generic e2fsprogs sudo passwd shadow-utils iproute iputils \
      openssh-server openssh-clients NetworkManager NetworkManager-wifi NetworkManager-wwan \
      ModemManager wpa_supplicant bluez iio-sensor-proxy \
      pipewire pipewire-pulseaudio pipewire-alsa wireplumber alsa-utils \
      zram-generator zram-generator-defaults glibc-langpack-en glibc-langpack-it tzdata \
      curl wget git tar gzip xz unzip bzip2 zstd flatpak fastfetch nano vim-minimal htop \
      procps-ng psmisc usbutils pciutils which ca-certificates dbus-daemon \
      mesa-dri-drivers mesa-vulkan-drivers vulkan-loader vulkan-tools mesa-demos egl-wayland \
      plasma-mobile kwin-wayland sddm sddm-wayland-plasma \
      plasma-dialer spacebar plasma-phonebook plasma-camera kclock kclock-plasma-applet kdeplasma-addons calindori kweather \
      libcamera libcamera-ipa libcamera-gstreamer pipewire-plugin-libcamera \
      dolphin kate kcalc okular ark elisa-player plasma-discover plasma-discover-flatpak \
      maliit-keyboard breeze-wallpaper plasma-pa plasma-nm bluedevil kscreen polkit-kde \
      qmlkonsole konsole spectacle chromium hardinfo2 udisks2 \
      fex-emu fex-emu-thunks fex-emu-rootfs-fedora erofs-fuse binutils

    # Remove binfmt-dispatcher so FEX-x86 / FEX-x86_64 binfmt_misc routes directly to FEXInterpreter (required for Steam)
    rpm --root=/target -e --nodeps binfmt-dispatcher 2>/dev/null || true

    echo "RedmiNote9Pro-Fedora" > /target/etc/hostname
    cat << "EOF" > /target/etc/hosts
127.0.0.1   localhost localhost.localdomain RedmiNote9Pro-Fedora
::1         localhost localhost.localdomain RedmiNote9Pro-Fedora
EOF

    echo "/dev/disk/by-partlabel/userdata / ext4 defaults,noatime 0 1" > /target/etc/fstab
    echo "LANG=$DEVICE_LOCALE" > /target/etc/locale.conf
    ln -sf "/usr/share/zoneinfo/$DEVICE_TZ" /target/etc/localtime

    chroot /target /bin/bash -euc "
      id \"$DEVICE_USER\" >/dev/null 2>&1 || useradd -m -G wheel,video,audio,input,render \"$DEVICE_USER\"
      echo \"$DEVICE_USER:$DEVICE_PASS\" | chpasswd
      echo \"root:$DEVICE_PASS\" | chpasswd
      echo \"%wheel ALL=(ALL) ALL\" > /etc/sudoers.d/10-wheel
      chmod 440 /etc/sudoers.d/10-wheel
      getent group fastrpc >/dev/null 2>&1 || groupadd -r fastrpc
      id fastrpc >/dev/null 2>&1 || useradd -r -g fastrpc -s /sbin/nologin -d /usr/share/qcom fastrpc
    "
  '

echo "=== [02] Installing upstream sm7125/miatoll firmware & ALSA UCM ==="
[ -d "$SRC/firmware-xiaomi-miatoll/.git" ] || git clone --depth 1 https://github.com/sm7125-mainline/firmware-xiaomi-miatoll.git "$SRC/firmware-xiaomi-miatoll"
[ -d "$SRC/alsa-ucm-conf/.git" ] || git clone --depth 1 https://github.com/sm7125-mainline/alsa-ucm-conf.git "$SRC/alsa-ucm-conf"

sudo mkdir -p "$ROOTFS/lib/firmware/qcom/sm7125/miatoll" "$ROOTFS/usr/share/alsa/ucm2"
sudo cp -a "$SRC/firmware-xiaomi-miatoll/"* "$ROOTFS/lib/firmware/" 2>/dev/null || true
sudo cp -a "$SRC/alsa-ucm-conf/ucm2/"* "$ROOTFS/usr/share/alsa/ucm2/" 2>/dev/null || true

# Kernel 6.14.7 uses ZSTD firmware decompression (not XZ): decompress critical Qualcomm/ath10k/BT firmware
for f in \
  "$ROOTFS/lib/firmware/qcom/a630_gmu.bin.xz" \
  "$ROOTFS/lib/firmware/qcom/a630_sqe.fw.xz" \
  "$ROOTFS/lib/firmware/qca/crbtfw32.tlv.xz" \
  "$ROOTFS/lib/firmware/qca/crnv32.bin.xz" \
  "$ROOTFS/lib/firmware/qca/crnv32u.bin.xz" \
  "$ROOTFS/lib/firmware/ath10k/WCN3990/hw1.0/board-2.bin.xz" \
  "$ROOTFS/lib/firmware/ath10k/WCN3990/hw1.0/firmware-5.bin.xz" \
  "$ROOTFS/lib/firmware/ath10k/WCN3990/hw1.0/wlanmdsp.mbn.xz"; do
  [ -f "$f" ] && sudo xz -dkf "$f"
done

echo "=== [02] Building & installing linux-msm/pd-mapper (aarch64) ==="
[ -d "$SRC/pd-mapper/.git" ] || git clone --depth 1 https://github.com/linux-msm/pd-mapper.git "$SRC/pd-mapper"
sudo podman run --rm --privileged --arch=arm64 \
  -v "$SRC/pd-mapper":/src:Z \
  -v "$ROOTFS":/target:Z \
  registry.fedoraproject.org/fedora:44 \
  /bin/bash -euc '
    dnf5 -y install gcc make qrtr-devel xz-devel
    cd /src && make clean && make -j"$(nproc)"
    make prefix=/usr/local DESTDIR=/target install
  '

echo "=== [02] Building & installing hexagonrpc, libssc, and iio-sensor-proxy (SSC sensors, aarch64) ==="
[ -d "$SRC/hexagonrpc/.git" ] || git clone --depth 1 https://github.com/linux-msm/hexagonrpc.git "$SRC/hexagonrpc"
[ -d "$SRC/libssc/.git" ] || git clone --depth 1 https://codeberg.org/DylanVanAssche/libssc.git "$SRC/libssc"
[ -d "$SRC/iio-sensor-proxy/.git" ] || git clone --depth 1 https://gitlab.freedesktop.org/hadess/iio-sensor-proxy.git "$SRC/iio-sensor-proxy"

sudo podman run --rm --privileged --arch=arm64 \
  -v "$SRC/hexagonrpc":/src-hex:Z \
  -v "$SRC/libssc":/src-ssc:Z \
  -v "$SRC/iio-sensor-proxy":/src-iio:Z \
  -v "$ROOTFS":/target:Z \
  registry.fedoraproject.org/fedora:44 \
  /bin/bash -euc '
    dnf5 -y install gcc gcc-c++ meson ninja-build pkgconf-pkg-config cmake \
      json-c-devel glib2-devel libgudev-devel libqmi-devel libqrtr-glib-devel \
      polkit-devel gtk-doc systemd-devel systemd-udev protobuf-c-devel python3-devel

    cd /src-hex && rm -rf build && meson setup build --prefix=/usr --libdir=/usr/lib64
    ninja -C build && DESTDIR=/target ninja -C build install && ninja -C build install
    mkdir -p /target/usr/lib/systemd/system
    cp -af /target/usr/lib64/systemd/system/hexagonrpcd*.service /target/usr/lib/systemd/system/ 2>/dev/null || true

    cd /src-ssc && rm -rf build && meson setup build --prefix=/usr --libdir=/usr/lib64
    ninja -C build && DESTDIR=/target ninja -C build install && ninja -C build install

    cd /src-iio && rm -rf build && meson setup build --prefix=/usr --libexecdir=/usr/libexec --sysconfdir=/etc \
      -Dssc-support=enabled -Dtests=false -Dgtk_doc=false
    ninja -C build && DESTDIR=/target ninja -C build install
  '

# Fix hexagonrpcd systemd units to use joyeuse root and wait for /dev/fastrpc-adsp + persist sensors init
sudo mkdir -p \
  "$ROOTFS/etc/systemd/system/hexagonrpcd-adsp-rootpd.service.d" \
  "$ROOTFS/etc/systemd/system/hexagonrpcd-adsp-sensorspd.service.d" \
  "$ROOTFS/etc/systemd/system/iio-sensor-proxy.service.d" \
  "$ROOTFS/etc/systemd/system/sddm.service.d" \
  "$ROOTFS/etc/udev/rules.d" \
  "$ROOTFS/usr/share/qcom/sm7125/xiaomi/joyeuse"

for svc in hexagonrpcd-adsp-rootpd.service hexagonrpcd-adsp-sensorspd.service; do
  EXTRA_FLAG=""
  [ "$svc" = "hexagonrpcd-adsp-sensorspd.service" ] && EXTRA_FLAG="-s "
  sudo tee "$ROOTFS/etc/systemd/system/${svc}.d/10-wait-adsp.conf" > /dev/null << EOF
[Unit]
After=qcom-remoteproc-start.service miatoll-sensors-init.service
Wants=qcom-remoteproc-start.service miatoll-sensors-init.service
ConditionPathExists=
[Service]
ExecStart=
ExecStart=/usr/bin/hexagonrpcd -f /dev/fastrpc-adsp -d adsp ${EXTRA_FLAG}-R /usr/share/qcom/sm7125/xiaomi/joyeuse
ExecStartPre=/bin/sh -c 'for i in \$(seq 1 30); do [ -e /dev/fastrpc-adsp ] && exit 0; sleep 0.5; done; exit 1'
EOF
done

sudo tee "$ROOTFS/etc/systemd/system/iio-sensor-proxy.service.d/10-after-hexagon.conf" > /dev/null << 'EOF'
[Unit]
After=hexagonrpcd-adsp-sensorspd.service
Wants=hexagonrpcd-adsp-sensorspd.service

[Service]
ExecStartPost=/bin/sleep 2
EOF

sudo tee "$ROOTFS/etc/systemd/system/sddm.service.d/10-wait-sensors.conf" > /dev/null << 'EOF'
[Unit]
After=iio-sensor-proxy.service hexagonrpcd-adsp-sensorspd.service
Wants=iio-sensor-proxy.service
EOF

sudo tee "$ROOTFS/etc/udev/rules.d/80-fastrpc.rules" > /dev/null << 'EOF'
SUBSYSTEM=="misc", KERNEL=="fastrpc-*", GROUP="fastrpc", MODE="0660"
EOF
sudo tee "$ROOTFS/etc/udev/rules.d/81-miatoll-ssc.rules" > /dev/null << 'EOF'
SUBSYSTEM=="misc", KERNEL=="fastrpc-adsp*", ENV{IIO_SENSOR_PROXY_TYPE}+="ssc-accel ssc-light ssc-compass ssc-proximity"
EOF
sudo tee "$ROOTFS/etc/udev/rules.d/61-sensor-miatoll.rules" > /dev/null << 'EOF'
ACTION=="add|change", SUBSYSTEM=="misc", KERNEL=="fastrpc-adsp", ENV{ACCEL_MOUNT_MATRIX}="-1, 0, 0; 0, -1, 0; 0, 0, 1"
EOF

# First-boot sensor calibration extractor (reads device's own /persist/sensors read-only; zero proprietary blobs in image)
sudo tee "$ROOTFS/usr/local/sbin/init-miatoll-sensors.sh" > /dev/null << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
BASE="/usr/share/qcom/sm7125/xiaomi/joyeuse"
mkdir -p "$BASE/socinfo" "$BASE/sensors/config" "$BASE/sensors/registry"
echo IDP > "$BASE/socinfo/hw_platform"
echo 443 > "$BASE/socinfo/soc_id"
echo 1.1 > "$BASE/socinfo/revision"
echo 0 > "$BASE/socinfo/platform_subtype"
echo 0 > "$BASE/socinfo/platform_subtype_id"
echo 65536 > "$BASE/socinfo/platform_version"

if [ -e /dev/disk/by-partlabel/persist ] && [ ! -f "$BASE/sensors/registry/sns_reg_version" ]; then
  MNT=$(mktemp -d)
  if mount -o ro /dev/disk/by-partlabel/persist "$MNT" 2>/dev/null; then
    [ -d "$MNT/sensors" ] && cp -a "$MNT/sensors/"* "$BASE/sensors/" 2>/dev/null || true
    umount "$MNT" || true
  fi
  rmdir "$MNT" || true
fi

# Keep sensors/config empty so ADSP uses the prebuilt read-only registry without writing temp.json
rm -rf "$BASE/sensors/config"
mkdir -p "$BASE/sensors/config"
cat > "$BASE/sensors/sns_reg.conf" << 'CONF'
version=1
file=hw_platform=/sys/devices/soc0/hw_platform
file=platform_subtype=/sys/devices/soc0/platform_subtype
file=platform_subtype_id=/sys/devices/soc0/platform_subtype_id
file=platform_version=/sys/devices/soc0/platform_version
file=soc_id=/sys/devices/soc0/soc_id
file=revision=/sys/devices/soc0/revision
file=output=/mnt/vendor/persist/sensors/registry/registry/registry
property=persist.vendor.sensors.enable.property=/mnt/vendor/persist/sensors/registry/registry/file1
property=persist.vendor.sensors.enable.property1=/mnt/vendor/persist/sensors/registry/registry/file2
CONF
chown -R fastrpc:fastrpc "$BASE"
EOF
sudo chmod +x "$ROOTFS/usr/local/sbin/init-miatoll-sensors.sh"

sudo tee "$ROOTFS/etc/systemd/system/miatoll-sensors-init.service" > /dev/null << 'EOF'
[Unit]
Description=Initialize Xiaomi miatoll sensor registry from read-only persist partition
After=local-fs.target
ConditionPathExists=!/usr/share/qcom/sm7125/xiaomi/joyeuse/sensors/sns_reg.conf

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/init-miatoll-sensors.sh
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

echo "=== [02] Configuring SDDM autologin, services, USB RNDIS, and Folio Home ==="
sudo mkdir -p "$ROOTFS/etc/sddm.conf.d"
sudo tee "$ROOTFS/etc/sddm.conf.d/autologin.conf" > /dev/null << EOF
[Autologin]
User=$DEVICE_USER
Session=plasma-mobile

[General]
DisplayServer=wayland
EOF

# USB RNDIS emergency SSH gadget (compatible with built-in g_ether)
sudo mkdir -p "$ROOTFS/usr/local/sbin"
sudo tee "$ROOTFS/usr/local/sbin/setup-usb-rndis.sh" > /dev/null << 'EOF'
#!/bin/sh
if ip link show usb0 >/dev/null 2>&1; then
  ip addr replace 10.15.19.82/24 dev usb0 2>/dev/null || true
  ip link set usb0 up 2>/dev/null || true
  exit 0
fi
EOF
sudo chmod +x "$ROOTFS/usr/local/sbin/setup-usb-rndis.sh"

sudo tee "$ROOTFS/etc/systemd/system/usb-rndis.service" > /dev/null << 'EOF'
[Unit]
Description=USB RNDIS Emergency Network Gadget (10.15.19.82)
After=systemd-udevd.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/setup-usb-rndis.sh
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

# Auto-expand ext4 rootfs to full userdata partition on first boot
sudo tee "$ROOTFS/etc/systemd/system/resize-rootfs.service" > /dev/null << 'EOF'
[Unit]
Description=Expand ext4 rootfs to full userdata partition on first boot
After=local-fs.target
ConditionPathExists=!/var/lib/rootfs-resized

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'resize2fs /dev/disk/by-partlabel/userdata && touch /var/lib/rootfs-resized'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

# Start ADSP & CDSP remoteprocs after / is mounted
sudo tee "$ROOTFS/etc/systemd/system/qcom-remoteproc-start.service" > /dev/null << 'EOF'
[Unit]
Description=Start offline Qualcomm remoteprocs (ADSP/CDSP) after rootfs mount
After=local-fs.target pd-mapper.service rmtfs.service tqftpserv.service

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'for r in /sys/class/remoteproc/remoteproc*; do [ "$(cat $r/state 2>/dev/null)" = offline ] && echo start > $r/state 2>/dev/null || true; done'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

# Enable essential systemd services
sudo mkdir -p \
  "$ROOTFS/etc/systemd/system/multi-user.target.wants" \
  "$ROOTFS/etc/systemd/system/graphical.target.wants" \
  "$ROOTFS/etc/systemd/system/sysinit.target.wants"

for svc in sshd NetworkManager ModemManager bluetooth udisks2 rmtfs tqftpserv usb-rndis resize-rootfs qcom-remoteproc-start miatoll-sensors-init hexagonrpcd-adsp-rootpd hexagonrpcd-adsp-sensorspd iio-sensor-proxy; do
  if [ -f "$ROOTFS/usr/lib/systemd/system/${svc}.service" ]; then
    sudo ln -sf "/usr/lib/systemd/system/${svc}.service" "$ROOTFS/etc/systemd/system/multi-user.target.wants/${svc}.service"
  elif [ -f "$ROOTFS/etc/systemd/system/${svc}.service" ]; then
    sudo ln -sf "/etc/systemd/system/${svc}.service" "$ROOTFS/etc/systemd/system/multi-user.target.wants/${svc}.service"
  fi
done
sudo ln -sf /usr/local/lib/systemd/system/pd-mapper.service "$ROOTFS/etc/systemd/system/multi-user.target.wants/pd-mapper.service"
sudo ln -sf /usr/lib/systemd/system/sddm.service "$ROOTFS/etc/systemd/system/display-manager.service"
sudo ln -sf /usr/lib/systemd/system/upower.service "$ROOTFS/etc/systemd/system/graphical.target.wants/upower.service"
sudo ln -sf /usr/lib/systemd/system/systemd-timesyncd.service "$ROOTFS/etc/systemd/system/sysinit.target.wants/systemd-timesyncd.service"
sudo ln -sf /usr/lib/systemd/system/graphical.target "$ROOTFS/etc/systemd/system/default.target"

# Optional Wi-Fi autoconnect profile (via env vars WIFI_SSID & WIFI_PSK)
if [ -n "$WIFI_SSID" ] && [ -n "$WIFI_PSK" ]; then
  UUID=$(uuidgen)
  sudo tee "$ROOTFS/etc/NetworkManager/system-connections/${WIFI_SSID}.nmconnection" > /dev/null << EOF
[connection]
id=$WIFI_SSID
uuid=$UUID
type=wifi
autoconnect=true
autoconnect-priority=100
autoconnect-retries=0

[wifi]
mode=infrastructure
ssid=$WIFI_SSID

[wifi-security]
key-mgmt=wpa-psk
psk=$WIFI_PSK

[ipv4]
method=auto

[ipv6]
addr-gen-mode=default
method=auto
EOF
  sudo chown root:root "$ROOTFS/etc/NetworkManager/system-connections/${WIFI_SSID}.nmconnection"
  sudo chmod 600 "$ROOTFS/etc/NetworkManager/system-connections/${WIFI_SSID}.nmconnection"
fi

# Optional SSH public key (via env var SSH_PUBKEY_FILE)
USER_HOME="$ROOTFS/home/$DEVICE_USER"
sudo mkdir -p "$USER_HOME/.config" "$USER_HOME/.ssh"
if [ -n "$SSH_PUBKEY_FILE" ] && [ -f "$SSH_PUBKEY_FILE" ]; then
  sudo cp "$SSH_PUBKEY_FILE" "$USER_HOME/.ssh/authorized_keys"
  sudo chmod 600 "$USER_HOME/.ssh/authorized_keys"
fi
sudo chmod 700 "$USER_HOME/.ssh"

# 1-tap Screen Rotation toggle (workaround until SM7125 hexagonrpc sensor writes are supported)
sudo tee "$ROOTFS/usr/local/bin/toggle-rotation" > /dev/null << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
STATE_FILE="${XDG_RUNTIME_DIR:-/tmp}/dsi1_rotation"
CUR=$(cat "$STATE_FILE" 2>/dev/null || echo normal)
if [ "$CUR" = "normal" ]; then
  kscreen-doctor output.DSI-1.rotation.left
  echo left > "$STATE_FILE"
else
  kscreen-doctor output.DSI-1.rotation.normal
  echo normal > "$STATE_FILE"
fi
EOF
sudo chmod +x "$ROOTFS/usr/local/bin/toggle-rotation"

sudo tee "$ROOTFS/usr/share/applications/toggle-rotation.desktop" > /dev/null << 'EOF'
[Desktop Entry]
Type=Application
Name=Rotate Screen
Comment=Toggle Portrait / Landscape orientation on DSI-1
Exec=/usr/local/bin/toggle-rotation
Icon=object-rotate-right
Categories=Utility;Settings;
Terminal=false
EOF

# Plasma Mobile 6.8.4 KWin & Folio Home defaults (with Android-style 4x2 KClock widget + auto-rotate)
sudo tee "$USER_HOME/.config/kwinrc" > /dev/null << 'EOF'
[Input]
TabletMode=on

[ScreenEdges]
TouchTarget=36
EOF

sudo tee "$USER_HOME/.config/kdeglobals" > /dev/null << 'EOF'
[KDE]
AnimationDurationFactor=0.5
EOF

sudo tee "$USER_HOME/.config/plasma-org.kde.plasma.mobileshell-appletsrc" > /dev/null << 'EOF'
[Containments][6]
activityId=
formfactor=0
immutability=1
lastScreen=0
location=0
plugin=org.kde.plasma.mobileshell.homescreen.folio
wallpaperplugin=org.kde.image

[Containments][6][Applets][20]
immutability=1
plugin=org.kde.plasma.kclock_1x2

[Containments][6][Folio]
favorites=[{"type":"application","storageId":"org.kde.plasma.dialer.desktop"},{"type":"application","storageId":"org.kde.spacebar.desktop"},{"type":"application","storageId":"chromium-browser.desktop"},{"type":"application","storageId":"systemsettings.desktop"}]
pages=[[{"type":"widget","id":20,"gridWidth":4,"gridHeight":2,"row":0,"column":0},{"type":"application","storageId":"org.kde.dolphin.desktop","row":2,"column":0},{"type":"application","storageId":"org.kde.qmlkonsole.desktop","row":2,"column":1},{"type":"application","storageId":"org.kde.plasma.camera.desktop","row":2,"column":2},{"type":"application","storageId":"org.kde.kcalc.desktop","row":2,"column":3},{"type":"application","storageId":"com.github.th-ch.youtube-music.desktop","row":3,"column":0},{"type":"application","storageId":"code.desktop","row":3,"column":1},{"type":"application","storageId":"steam-fex.desktop","row":3,"column":2},{"type":"application","storageId":"btop.desktop","row":3,"column":3},{"type":"application","storageId":"hardinfo2.desktop","row":4,"column":0},{"type":"application","storageId":"toggle-rotation.desktop","row":4,"column":1},{"type":"application","storageId":"org.kde.discover.desktop","row":4,"column":2}]]
EOF

sudo chown -R 1000:1000 "$USER_HOME/.config" "$USER_HOME/.ssh"
echo "=== [02] Rootfs setup complete ==="
