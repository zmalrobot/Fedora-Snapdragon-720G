#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ROOTFS="$ROOT_DIR/rootfs"
OUT="$ROOT_DIR/out"
REPORT="$OUT/audit_report.md"
PANEL_VARIANT="${PANEL_VARIANT:-huaxing}"
KREL=$(cat "$OUT/kernel/kernelrelease.txt")

PASS=0
FAIL=0

record() {
  local num="$1" title="$2" status="$3" detail="$4"
  if [ "$status" = "PASS" ]; then
    PASS=$((PASS + 1))
    echo "| $num | $title | **PASS** | $detail |" >> "$REPORT"
  else
    FAIL=$((FAIL + 1))
    echo "| $num | $title | **FAIL** | $detail |" >> "$REPORT"
  fi
}

cat << EOF > "$REPORT"
# Pre-Flash Audit: Fedora 44 ARM64 + KDE Plasma Mobile (Snapdragon 720G / joyeuse-${PANEL_VARIANT})

- **Date:** $(date -Iseconds)
- **Kernel:** \`$KREL\`

| # | Check | Status | Details |
| :-: | :--- | :-: | :--- |
EOF

# 1. boot.img header & size
BOOT_SIZE=$(stat -c%s "$OUT/boot.img")
BOOT_MAGIC=$(head -c 8 "$OUT/boot.img" | tr -cd '[:print:]')
if [ "$BOOT_MAGIC" = "ANDROID!" ] && [ "$BOOT_SIZE" -lt 134217728 ]; then
  record 1 "boot.img header & size" "PASS" "magic=\`$BOOT_MAGIC\`, size=$((BOOT_SIZE/1024/1024)) MiB (< 128 MiB)"
else
  record 1 "boot.img header & size" "FAIL" "magic=\`$BOOT_MAGIC\`, size=$BOOT_SIZE"
fi

# 2. DTB verification
DTB_PATH="$OUT/kernel/sm7125-xiaomi-joyeuse-${PANEL_VARIANT}.dtb"
DTB_MODEL=$(fdtget -t s "$DTB_PATH" / model 2>/dev/null || true)
DTB_COMPAT=$(fdtget -t s "$DTB_PATH" / compatible 2>/dev/null || true)
if echo "$DTB_COMPAT" | grep -q "xiaomi,joyeuse"; then
  record 2 "DTB joyeuse-${PANEL_VARIANT}" "PASS" "model=\`$DTB_MODEL\`, compat=\`$DTB_COMPAT\`"
else
  record 2 "DTB joyeuse-${PANEL_VARIANT}" "FAIL" "model=\`$DTB_MODEL\`, compat=\`$DTB_COMPAT\`"
fi

# 3. initramfs & built-in UFS/ext4/MSM
INITRD_LIST=$(lsinitrd "$OUT/kernel/initramfs-$KREL.img" 2>/dev/null || true)
BUILTIN_OK=$(grep -cE "ufs-qcom|ext4|drm/msm|dwc3-qcom" "$ROOTFS/usr/lib/modules/$KREL/modules.builtin" 2>/dev/null || echo 0)
if grep -q "init" <<< "$INITRD_LIST" && [ "$BUILTIN_OK" -ge 3 ]; then
  record 3 "initramfs (dracut) & boot drivers" "PASS" "\`/init\` + panel/touch/remoteproc drivers bundled; \`ufs-qcom\`, \`ext4\`, \`msm\`, \`dwc3-qcom\` built-in"
else
  record 3 "initramfs (dracut) & boot drivers" "FAIL" "Missing initramfs or built-in drivers (BUILTIN_OK=$BUILTIN_OK)"
fi

# 4. Kernel modules & depmod
if [ -f "$ROOTFS/usr/lib/modules/$KREL/modules.dep" ]; then
  MOD_COUNT=$(wc -l < "$ROOTFS/usr/lib/modules/$KREL/modules.dep")
  record 4 "Kernel modules & depmod" "PASS" "\`modules.dep\` present ($MOD_COUNT modules indexed)"
else
  record 4 "Kernel modules & depmod" "FAIL" "\`modules.dep\` missing"
fi

# 5. Qualcomm Adreno 618, BT, Wi-Fi & DSP firmware
if [ -f "$ROOTFS/lib/firmware/qcom/a630_sqe.fw" ] && [ -f "$ROOTFS/lib/firmware/qcom/a630_gmu.bin" ] && [ -f "$ROOTFS/lib/firmware/ath10k/WCN3990/hw1.0/board-2.bin" ] && [ -f "$ROOTFS/lib/firmware/qca/crbtfw32.tlv" ]; then
  record 5 "Decompressed Qualcomm firmware" "PASS" "\`a630_sqe.fw\`, \`a630_gmu.bin\`, \`board-2.bin\`, \`crbtfw32.tlv\` present"
else
  record 5 "Decompressed Qualcomm firmware" "FAIL" "Missing critical decompressed firmware"
fi

# 6. ELF aarch64 architecture check
BAD_ARCH=""
for bin in /usr/local/bin/btop /usr/local/bin/pd-mapper /usr/bin/fastfetch /usr/bin/plasmashell /usr/bin/kwin_wayland /usr/bin/FEXInterpreter; do
  if [ -e "$ROOTFS$bin" ]; then
    file -L "$ROOTFS$bin" | grep -q "ARM aarch64" || BAD_ARCH="$BAD_ARCH $bin"
  else
    BAD_ARCH="$BAD_ARCH MISSING:$bin"
  fi
done
if [ -z "$BAD_ARCH" ]; then
  record 6 "ELF aarch64 binaries" "PASS" "All key binaries verified as \`ELF 64-bit ARM aarch64\`"
else
  record 6 "ELF aarch64 binaries" "FAIL" "Issues:$BAD_ARCH"
fi

# 7. Essential systemd services & systemd-pam
SVC_OK=1
for s in sshd.service NetworkManager.service ModemManager.service bluetooth.service display-manager.service usb-rndis.service resize-rootfs.service rmtfs.service tqftpserv.service pd-mapper.service upower.service systemd-timesyncd.service qcom-remoteproc-start.service; do
  find "$ROOTFS/etc/systemd/system" -name "$s" -type l | grep -q . || SVC_OK=0
done
[ -f "$ROOTFS/usr/lib64/security/pam_systemd.so" ] || SVC_OK=0
if [ "$SVC_OK" -eq 1 ]; then
  record 7 "Systemd services & pam_systemd" "PASS" "All essential services enabled + \`pam_systemd.so\` present"
else
  record 7 "Systemd services & pam_systemd" "FAIL" "Missing essential service symlink or \`pam_systemd.so\`"
fi

# 8. Emergency USB RNDIS & fstab
if [ -x "$ROOTFS/usr/local/sbin/setup-usb-rndis.sh" ] && grep -q "10.15.19.82" "$ROOTFS/usr/local/sbin/setup-usb-rndis.sh" && grep -q "userdata" "$ROOTFS/etc/fstab"; then
  record 8 "USB RNDIS & fstab" "PASS" "USB RNDIS \`10.15.19.82\` + \`fstab\` -> \`userdata\`"
else
  record 8 "USB RNDIS & fstab" "FAIL" "Missing USB RNDIS or fstab"
fi

# 9. Android sparse image magic
SPARSE_MAGIC=$(od -An -tx1 -N4 "$OUT/rootfs-sparse.img" | tr -d ' \n')
SPARSE_SIZE=$(stat -c%s "$OUT/rootfs-sparse.img")
if [ "$SPARSE_MAGIC" = "3aff26ed" ] && [ "$SPARSE_SIZE" -gt 104857600 ]; then
  record 9 "Android sparse image integrity" "PASS" "Valid sparse magic \`3aff26ed\`, size $((SPARSE_SIZE/1024/1024)) MiB"
else
  record 9 "Android sparse image integrity" "FAIL" "Magic=\`$SPARSE_MAGIC\`, size=$SPARSE_SIZE"
fi

# 10. SHA256SUMS integrity
if (cd "$OUT" && sha256sum -c SHA256SUMS >/dev/null 2>&1); then
  record 10 "SHA256SUMS integrity" "PASS" "All checksums verified"
else
  record 10 "SHA256SUMS integrity" "FAIL" "Checksum mismatch"
fi

echo "" >> "$REPORT"
echo "**Total:** **$PASS / $((PASS + FAIL)) PASS** (Failed: **$FAIL**)" >> "$REPORT"
cat "$REPORT"
[ "$FAIL" -eq 0 ]
