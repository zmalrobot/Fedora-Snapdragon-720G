# Fedora 44 ARM64 + KDE Plasma Mobile for Snapdragon 720G (`SM7125` / `miatoll`)

Automated build system, mainline Linux `6.14.7` kernel packaging, and pre-built flashable images for running **native Fedora Linux 44 (`aarch64`) + KDE Plasma Mobile `6.8.4`** on Qualcomm **Snapdragon 720G (`SM7125`)** smartphones — tested on **Xiaomi Redmi Note 9 Pro (`joyeuse`, Huaxing `ft8756` panel)**.

Unlike Halium/Android-container ports, this project boots a **100% mainline Linux kernel** with native **Mesa Freedreno (OpenGL 4.6)** and **Mesa Turnip (Vulkan 1.3.354)** hardware acceleration on the **Adreno 618 GPU**, pure **KWin Wayland**, native `dnf5`, and **FEX-Emu** (`x86_64` emulation + Steam).

---

## Screenshots (Captured on Device)

| KDE Plasma Mobile 6.8.4 (App Drawer) | Fedora 44 + Kernel 6.14.7 + Vulkan Turnip | Steam x86_64 via FEX-Emu |
| :---: | :---: | :---: |
| <img src="docs/screenshots/app-drawer.png" width="240" alt="KDE Plasma Mobile 6.8.4 App Drawer on Redmi Note 9 Pro" /> | <img src="docs/screenshots/fastfetch-vulkan.png" width="240" alt="Fastfetch and Vulkan Turnip Adreno 618 on Fedora 44" /> | <img src="docs/screenshots/steam-login.png" width="240" alt="Steam Login running on Fedora 44 via FEX-Emu" /> |

---

## Hardware Support Matrix (`joyeuse` / `SM7125`)

| Subsystem | Status | Implementation / Notes |
| :--- | :-: | :--- |
| **Mainline Kernel** | Working | Linux `6.14.7-fedora-sm7125+` (`sm7125-mainline/linux`), cold boot ~15s |
| **Display & Backlight** | Working | `1080×2400 @ 60 Hz` (`DSI-1`), `panel-huaxing-ft8756` + `pmic@5:leds@d800` |
| **Touchscreen** | Working | Focaltech `FT8756` SPI (`ft8756`) |
| **GPU (Adreno 618)** | Working | **Mesa 26.2.8 Freedreno (OpenGL) + Turnip (Vulkan 1.3.354)** (`a630_sqe.fw` + `a630_gmu.bin`) |
| **Wi-Fi (WCN3990)** | Working | `ath10k_snoc` (`wld0`), WPA2/WPA3 transition via `NetworkManager` |
| **Bluetooth (WCN3990)** | Working | `hci_qca` (`crbtfw32.tlv` + `crnv32u.bin`) |
| **Audio & DSPs** | Working | `modem`, `cdsp`, `adsp` all `running` via `pd-mapper` + `rmtfs` + `tqftpserv`; ALSA `Xiaomi-miatoll` |
| **Battery & Percentage** | Working | `qcom_qg` patched to `POWER_SUPPLY_SCOPE_SYSTEM` + `upower` + `powerdevil` |
| **USB Emergency Network** | Working | Built-in `g_ether` (`usb0` at `10.15.19.82/24`) + `sshd` enabled by default |
| **Storage & ZRAM** | Working | Auto-expands ext4 to full `userdata` (~103 GiB) on first boot + 5.5 GiB ZRAM |
| **x86_64 Emulation (Steam)** | Working | `FEX-Emu 2604` + `fex-emu-rootfs-fedora` + Mesa Turnip Vulkan thunks |
| **Auto-Rotation (SSC)** | Experimental | `libssc` + `iio-sensor-proxy` (`-Dssc-support=enabled`) + `hexagonrpcd` (requires vendor `/dsp/adsp` blobs) |

See [docs/HARDWARE.md](docs/HARDWARE.md) for detailed technical notes and key lessons learned.

---

## Quick Start

### Option 1: Flash Pre-Built Release (`v1.0.1`)

Download all assets from the [**v1.0.1 GitHub Release**](https://github.com/zmalrobot/Fedora-Snapdragon-720G/releases/tag/v1.0.1) into a single directory, verify checksums, put your unlocked Redmi Note 9 Pro (`joyeuse`, Huaxing panel) into **Fastboot mode** (`Vol Down + Power`), and run:

```bash
sha256sum -c SHA256SUMS
chmod +x flash_fedora.sh
./flash_fedora.sh
```

`flash_fedora.sh` automatically reassembles `rootfs-sparse.img` from the split `zstd` chunks, checks `product=joyeuse`, erases Android's conflicting `dtbo`, flashes **only `boot` and `userdata`**, and reboots into Fedora 44.

- **Default credentials (public build):** user `fedora`, password / PIN `1234` (sudo enabled; **change immediately** after login with `passwd`; customizable via `DEVICE_USER` / `DEVICE_PASS`).
- **USB emergency SSH:** `10.15.19.82` (configure host USB interface to `10.15.19.100/24`).

See [docs/FLASHING.md](docs/FLASHING.md) for prerequisites, panel detection (`huaxing` vs `tianma`), and 100% reversible rollback to MIUI/Android.

### Option 2: Build Everything Automatically from Source

All proprietary firmware, upstream sources, and optional apps are **not stored in this repository** — the scripts automatically fetch them from their official upstream links.

```bash
git clone https://github.com/zmalrobot/Fedora-Snapdragon-720G.git
cd Fedora-Snapdragon-720G

# Full automated build (kernel + Fedora 44 rootfs + apps + custom btop + images + audit)
./build.sh

# Optional: pre-configure Wi-Fi autoconnect, SSH key, and panel variant
PANEL_VARIANT=huaxing \
WIFI_SSID="YourWiFiName" \
WIFI_PSK="YourWiFiPassword" \
SSH_PUBKEY_FILE="$HOME/.ssh/id_ed25519.pub" \
./build.sh
```

See [docs/BUILDING.md](docs/BUILDING.md) for host dependencies (`podman`, `qemu-user-static`, `gcc-aarch64-linux-gnu`, `mkbootimg`, `img2simg`, etc.) and every build option.

---

## Steam & FEX-Emu Performance Tuning

Emulating Steam's x86_64 Chromium UI (`steamwebhelper`) on a Snapdragon 720G (`5.5 GiB` RAM) can be slow after login if the full Store, Friends/Chat, and animations load at startup. To keep Steam fast and lightweight:

1. **Lightweight Steam launch flags** (`/usr/local/bin/steam-fex` — already enabled by default on `main`):
   - Launches directly in **Small Mode** (`steam://open/minigameslist`) with `-nofriendsui -nochatui -noverifyfiles -no-cef-sandbox -cef-disable-gpu -cef-disable-gpu-compositing` (~3–5× faster startup, ~70% less RAM). You can always switch back to the full Library from *View → Large Mode*.
2. **FEX-Emu JIT & TSO tuning** (`~/.fex-emu/Config.json` — Balanced Fast profile, ~30–40% faster with ~98–99% compatibility):
   ```json
   {
     "Config": {
       "RootFS": "default.erofs",
       "ThunkConfig": "/home/fedora/.fex-emu/thunks.json",
       "Multiblock": "1",
       "HalfBarrierTSOEnabled": "1",
       "VectorTSOEnabled": "0",
       "MemcpySetTSOEnabled": "0",
       "X87ReducedPrecision": "1",
       "SilentLog": "1"
     }
   }
   ```
   > **Tip:** If you flashed the `v1.0.1` pre-built image and want even faster Steam startup, apply the `Config.json` above and add `-nofriendsui -nochatui -noverifyfiles steam://open/minigameslist` to `/usr/local/bin/steam-fex`. *(Advanced: setting `"TSOEnabled": "0"` gives ~10% extra speed at the cost of lower multithreaded stability in some games/apps.)*

---

## Documentation

- [docs/BUILDING.md](docs/BUILDING.md) — Host requirements, script pipeline (`01..06`), environment variables, and pre-flash audit.
- [docs/FLASHING.md](docs/FLASHING.md) — Panel detection (`huaxing` vs `tianma`), Fastboot flashing, USB RNDIS SSH access, and restoring stock MIUI/Android.
- [docs/HARDWARE.md](docs/HARDWARE.md) — Kernel patches, firmware decompression notes, Qualcomm daemons (`pd-mapper`, `rmtfs`, `tqftpserv`), battery `SCOPE_SYSTEM` fix, and Plasma Mobile Folio 6.8.4 notes.
- [docs/SOURCES.md](docs/SOURCES.md) — Complete list of official upstream links for all open-source, firmware, and third-party components downloaded by the scripts.

---

## Credits & Upstream Projects

This project stands on the shoulders of:
- [sm7125-mainline](https://github.com/sm7125-mainline) (Linux `6.14.7` mainline kernel, firmware packaging, ALSA UCM)
- [asidko](https://github.com/asidko) (`pm6150-charger-mainline` and `qcom-camss-mainline` patches)
- [linux-msm](https://github.com/linux-msm) (`pd-mapper`, `rmtfs`, `tqftpserv`, `qrtr`, `hexagonrpc`)
- [Fedora Project](https://fedoraproject.org/) (`Fedora 44 aarch64`) & [KDE Plasma Mobile](https://plasma-mobile.org/)
- [Mesa Freedreno & Turnip](https://docs.mesa3d.org/drivers/freedreno.html) & [FEX-Emu](https://fex-emu.com/)
- [zmalrobot/btop](https://github.com/zmalrobot/btop) (`miatoll-joyeuse` Adreno 618 fork)

## License

All build scripts and documentation in this repository are licensed under the [MIT License](LICENSE). Third-party software, kernel sources, and firmware remain under their respective upstream licenses (see [docs/SOURCES.md](docs/SOURCES.md)).
