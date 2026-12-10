# Building from Source

This guide explains how to build the complete **Fedora 44 `aarch64` + KDE Plasma Mobile** image for Qualcomm Snapdragon 720G (`SM7125` / Redmi Note 9 Pro `joyeuse`) from scratch on a Linux host (tested on Fedora/Nobara 44 `x86_64`).

## 1. Host Prerequisites

Install the cross-compilation toolchain, Podman + QEMU `aarch64` emulation, and Android image tools:

```bash
sudo dnf install -y \
  git curl xz zstd python3 uuid-runtime \
  gcc-aarch64-linux-gnu binutils-aarch64-linux-gnu bc bison flex openssl-devel dtc lz4 \
  podman qemu-user-static-aarch64 \
  android-tools mkbootimg e2fsprogs
```

Verify `aarch64` container execution works via `binfmt_misc`:

```bash
sudo podman run --rm --arch=arm64 registry.fedoraproject.org/fedora:44 uname -m
# Expected output: aarch64
```

## 2. Build Pipeline (`./build.sh`)

Running `./build.sh` executes six modular stages in order:

| Script | Purpose |
| :--- | :--- |
| `scripts/01_build_kernel.sh` | Clones `sm7125-mainline/linux` (`linux-6.14.7`), applies `pm6150-charger` & `qcom-camss` patches, fixes `qcom_qg.c` to `POWER_SUPPLY_SCOPE_SYSTEM`, cross-compiles `Image.gz`, DTBs, and modules. |
| `scripts/02_build_rootfs.sh` | Bootstraps Fedora 44 `aarch64` via `podman`, installs KDE Plasma Mobile, Mesa Freedreno/Turnip, `systemd-pam`, `upower`, `powerdevil`, `dnf5`, Qualcomm firmware/daemons (`qcom-firmware`, `atheros-firmware`, `qrtr`, `rmtfs`, `tqftpserv`), builds `linux-msm/pd-mapper`, configures SDDM autologin, USB RNDIS, `resize-rootfs`, `qcom-remoteproc-start`, and optional Wi-Fi/SSH. |
| `scripts/03_install_apps.sh` | Downloads and installs official ARM64 builds of VS Code, YouTube Music, .NET 10 & 11 SDK, configures `FEX-Emu` + `steam-fex`, and registers `firstboot-onlyoffice.service` (Flathub). |
| `scripts/04_build_btop.sh` | Clones `zmalrobot/btop` (`miatoll-joyeuse`) and builds `btop++` natively for `aarch64` with Adreno 618 GPU support. |
| `scripts/05_pack_images.sh` | Installs kernel modules, runs `dracut` for the `aarch64` initramfs, packs `out/boot.img` (`ramdisk_offset=0x02000000`, `root=LABEL=fedora-miatoll`), builds the 4096B ext4 Android sparse `out/rootfs-sparse.img`, and writes `out/SHA256SUMS`. |
| `scripts/06_verify_build.sh` | Runs a 10-point offline pre-flash audit (`out/audit_report.md`) checking `boot.img` magic/size, DTB compatibility, initramfs drivers, decompressed firmware, `aarch64` ELF architecture, systemd services + `pam_systemd.so`, USB RNDIS, sparse magic, and SHA256 checksums. |

## 3. Configuration Environment Variables

| Variable | Default | Description |
| :--- | :--- | :--- |
| `PANEL_VARIANT` | `huaxing` | LCD panel DTB (`huaxing` for FT8756 or `tianma` for NT36672A) |
| `DEVICE_USER` | `fedora` | Default system/autologin username |
| `DEVICE_PASS` | `1234` | Default password & lockscreen PIN |
| `DEVICE_LOCALE` | `en_US.UTF-8` | System locale |
| `DEVICE_TZ` | `UTC` | Timezone under `/usr/share/zoneinfo/` |
| `WIFI_SSID` | *(empty)* | Optional Wi-Fi SSID to pre-configure for NetworkManager autoconnect |
| `WIFI_PSK` | *(empty)* | Optional Wi-Fi passphrase (`wpa-psk`, compatible with WPA2/WPA3 transition APs) |
| `SSH_PUBKEY_FILE` | *(empty)* | Optional path to a public SSH key to install in `~/.ssh/authorized_keys` |
| `INSTALL_EXTRA_APPS` | `1` | Set to `0` to skip `03_install_apps.sh` |

## 4. Outputs

After a successful build, `out/` contains:
- `boot.img` (~32 MiB)
- `rootfs-sparse.img` (~8 GiB, Android sparse ext4)
- `flash_fedora.sh`
- `SHA256SUMS`
- `audit_report.md`
- `kernel_patches.log`
