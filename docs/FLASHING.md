# Flashing & Rollback Guide

> **Warning:** Flashing `userdata` wipes existing user data on the device. Back up your files and keep a copy of your stock MIUI Fastboot ROM (`boot.img`, `dtbo.img`, `vbmeta.img`) before proceeding.

## 1. Prerequisites

1. **Unlocked Bootloader** (`fastboot getvar unlocked` must return `yes`).
2. **Identify your LCD Panel** (`huaxing` vs `tianma`):
   - From Android/Droidian/recovery shell, run `cat /proc/cmdline | grep -o 'dsi_[^ ]*'`.
   - `dsi_ft8756_huaxing_vid_display` → use `PANEL_VARIANT=huaxing` (default in Release `v1.0.0`).
   - `dsi_nt36672a_tianma_*` → build with `PANEL_VARIANT=tianma ./build.sh`.

## 2. Flashing Fedora 44

1. Reboot your Redmi Note 9 Pro (`joyeuse`) into **Fastboot mode** (hold **Volume Down + Power** until the Fastboot logo appears) and connect via USB.
2. Verify Fastboot detection:
   ```bash
   fastboot devices
   fastboot getvar product   # Must return: joyeuse
   ```
3. Run the safe flasher script (either from `out/` after building, or from the extracted Release `v1.0.0` directory):
   ```bash
   ./flash_fedora.sh
   ```
   The script performs only three Fastboot operations:
   ```bash
   fastboot erase dtbo
   fastboot flash boot boot.img
   fastboot flash userdata rootfs-sparse.img
   fastboot reboot
   ```
   Flashing `rootfs-sparse.img` (~8 GiB) over USB 2.0 takes roughly **3.5–4.5 minutes** (12 sparse chunks).

## 3. First Boot & Emergency USB SSH

- Cold boot takes ~15 seconds. On the very first boot, `resize-rootfs.service` automatically expands the ext4 filesystem to the full `userdata` partition (~103 GiB).
- **Emergency USB RNDIS (`g_ether` `0525:a4a2`):**
  The phone automatically configures `usb0` at **`10.15.19.82/24`**. On your Linux PC:
  ```bash
  # Find the new USB ethernet interface (e.g. enp0s20u5u3 or usb0)
  ip -br link
  sudo ip addr replace 10.15.19.100/24 dev <USB_IFACE>
  sudo ip link set <USB_IFACE> up
  ssh fedora@10.15.19.82   # or your custom DEVICE_USER
  ```
- **Change default password immediately:**
  ```bash
  passwd
  ```

## 4. 100% Reversible Rollback to Stock MIUI / Android

Because `flash_fedora.sh` never touches `xbl`, `abl`, `modem`, `persist`, or `super`, returning to Android is completely reversible using your stock MIUI Fastboot ROM:

```bash
fastboot flash dtbo dtbo.img
fastboot flash boot boot.img
fastboot flash vbmeta vbmeta.img
fastboot format:ext4 userdata
fastboot reboot
```
