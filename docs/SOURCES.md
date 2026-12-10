# Upstream Sources & Third-Party Links

No proprietary binaries, firmware blobs, or closed-source applications are stored in this repository. All components are fetched automatically from their official upstream locations during `./build.sh`:

## Kernel & Mainline Platform
- **Mainline Linux 6.14.7 for SM7125:** https://github.com/sm7125-mainline/linux (branch `linux-6.14.7`)
- **SM7125 Kernel Defconfig:** https://github.com/sm7125-mainline/pmaports
- **PM6150 Charger Patches:** https://github.com/asidko/pm6150-charger-mainline
- **QCOM CAMSS Patches:** https://github.com/asidko/qcom-camss-mainline
- **Qualcomm PD-Mapper:** https://github.com/linux-msm/pd-mapper
- **Qualcomm HexagonRPC (optional SSC sensors):** https://github.com/linux-msm/hexagonrpc
- **libssc (optional SSC sensors):** https://codeberg.org/DylanVanAssche/libssc
- **iio-sensor-proxy:** https://gitlab.freedesktop.org/hadess/iio-sensor-proxy

## Firmware & Audio UCM
- **Xiaomi `miatoll` Mainline Firmware:** https://github.com/sm7125-mainline/firmware-xiaomi-miatoll
- **SM7125 ALSA UCM2 Profiles:** https://github.com/sm7125-mainline/alsa-ucm-conf
- **Fedora `qcom-firmware` & `atheros-firmware`:** Official Fedora 44 `aarch64` repositories (`registry.fedoraproject.org/fedora:44`)

## OS, Desktop, Emulation & Applications
- **Fedora Linux 44 (`aarch64`):** https://fedoraproject.org/
- **KDE Plasma Mobile:** https://plasma-mobile.org/
- **Mesa Freedreno & Turnip:** https://docs.mesa3d.org/drivers/freedreno.html
- **FEX-Emu (`x86_64` on ARM64):** https://fex-emu.com/
- **Custom `btop++` (Adreno 618 fork):** https://github.com/zmalrobot/btop (branch `miatoll-joyeuse`)
- **Visual Studio Code (`arm64` RPM):** https://code.visualstudio.com/download
- **.NET 10 & 11 SDK (`linux-arm64`):** https://dotnet.microsoft.com/download
- **YouTube Music Desktop (`aarch64` RPM):** https://github.com/th-ch/youtube-music/releases
- **ONLYOFFICE Desktop Editors (Flathub `aarch64`):** https://flathub.org/apps/org.onlyoffice.desktopeditors
- **Stock MIUI Fastboot ROM (for rollback):** Official Xiaomi EEA Fastboot package (`joyeuse_eea_global`)
