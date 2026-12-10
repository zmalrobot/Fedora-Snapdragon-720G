# Hardware & Engineering Notes (`SM7125` / `joyeuse`)

This document summarizes the key mainline Linux 6.14.7 & Fedora 44 findings verified on real Xiaomi Redmi Note 9 Pro (`joyeuse`, Huaxing `ft8756`) hardware.

## 1. Boot Image Memory Layout (`ramdisk_offset`)
- The uncompressed `6.14.7` ARM64 `Image` is **~22 MiB**.
- The default Android `ramdisk_offset=0x01000000` (16 MiB) causes the decompressed kernel to overwrite the initramfs in RAM, resulting in an immediate crash back to Fastboot.
- Setting **`--ramdisk_offset 0x02000000` (32 MiB)** with appended DTB (`Image.gz-dtb`), `root=LABEL=fedora-miatoll`, and erasing Android's stock `dtbo` (`fastboot erase dtbo`) resolves this completely.

## 2. Kernel Firmware Compression (ZSTD vs XZ)
- The `sm7125-mainline` kernel config enables `CONFIG_FW_LOADER_COMPRESS_ZSTD=y`, **not** `CONFIG_FW_LOADER_COMPRESS_XZ`.
- Fedora's `qcom-firmware` and `atheros-firmware` packages ship `.xz`-compressed files.
- Critical firmware files (`qcom/a630_sqe.fw`, `qcom/a630_gmu.bin`, `qca/crbtfw32.tlv`, `qca/crnv32u.bin`, `ath10k/WCN3990/hw1.0/board-2.bin`, `firmware-5.bin`, `wlanmdsp.mbn`) **must be decompressed** so the kernel can load GPU, Bluetooth, and Wi-Fi cleanly.
- For `ath10k_snoc` (WCN3990, `qmi-board-id=ff,qmi-chip-id=4320`), use Fedora's upstream `atheros-firmware` `board-2.bin` (which contains the `bus=snoc,qmi-board-id=ff` entry).

## 3. Qualcomm Userspace Daemons & Remoteprocs
- `CONFIG_QRTR=y` provides the in-kernel QRTR nameserver.
- `pd-mapper` (built from `linux-msm/pd-mapper`), `rmtfs`, and `tqftpserv` must be enabled.
- Because `qcom_q6v5_pas` probes `cdsp`/`adsp` early during initramfs before `/` is mounted, `qcom-remoteproc-start.service` starts any offline remoteprocs after `local-fs.target`, bringing `modem`, `cdsp`, and `adsp` (`card 0: Xiaomi-miatoll` ALSA) online.

## 4. Battery Percentage (`qcom_qg` & UPower)
- The community patch `0001-power-supply-qcom_qg-expose-SCOPE-Device.patch` sets `POWER_SUPPLY_SCOPE_DEVICE`, which causes UPower to treat `qcom_qg` as a peripheral battery (`power supply: no`) and report `0%` / `battery-missing-symbolic` on `DisplayDevice`.
- Changing `qcom_qg.c` to **`POWER_SUPPLY_SCOPE_SYSTEM`** fixes UPower `DisplayDevice` immediately (live percentage, Wh energy, time-to-empty/full, and status bar battery icon).

## 5. KDE Plasma Mobile 6.8.4 & Wayland (`systemd-pam` & Folio)
- **`systemd-pam` is mandatory** in minimal Fedora installroots: without `/usr/lib64/security/pam_systemd.so`, `systemd-logind` does not open `seat0` or create `/run/user/1000`, causing `kwin_wayland_wrapper` to abort with `SIGABRT`.
- **Folio 6.8.4 Home JSON format** inside `[Containments][<id>][Folio]` uses lowercase `favorites=` and `pages=` with flat JSON objects (`{"type":"application","storageId":"...","row":0,"column":0}`).
- Setting `[ScreenEdges] TouchTarget=36` in `~/.config/kwinrc` improves edge-swipe reliability on the 1080×2400 high-DPI screen.
