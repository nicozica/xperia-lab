#!/bin/sh
# STATUS: NOT end-to-end tested. Generalized from the per-version scripts that built the tested
# images (same commands, new parameter handling). Compare the result with docs/boot-image.md.
# Build the Xperia Lab Android boot image (header v0) for the Sony S1 bootloader.
# Usage: boot/build-boot-image.sh <Image.gz> <suzu.dtb> <initramfs.cpio.gz> <firmware.cpio.gz> <output.img>
#
# Layout copied from the official TWRP image for suzu: page size 4096, base 0,
# kernel 0x20008000, ramdisk 0x22000000, second 0x20f00000, tags 0x21e00000.
# The kernel is Image.gz with the DTB appended (S1 does not take a separate DTB).
#
# Environment overrides:
#   G_ETHER_DEV_ADDR / G_ETHER_HOST_ADDR  fixed USB gadget MACs (phone side / host side). Pick your own
#                                          locally administered addresses (second hex digit 2, 6, A or E).
#   BOOTFLASHED=1   (default) the image is meant to be flashed to boot: a plain "reboot" on Alpine
#                   then restarts into boot. Set BOOTFLASHED=0 for images you only "fastboot boot".
#   EXTRA_CMDLINE   appended to the command line (for example xperia.stage2=1 or xperia.rescue=1).
#
# S1 appends about 615 characters of its own. A combined length of 851 booted, 922 did not.
# This script refuses a command line longer than 236 characters.
set -eu
K=${1:?usage: $0 <Image.gz> <dtb> <initramfs.cpio.gz> <firmware.cpio.gz> <out.img>}
DTB=${2:?}; INITRD=${3:?}; FWCPIO=${4:?}; OUT=${5:?}
DEV=${G_ETHER_DEV_ADDR:-02:00:00:00:00:01}
HOST=${G_ETHER_HOST_ADDR:-02:00:00:00:00:02}
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

CMDLINE="console=tty0 rdinit=/init maxcpus=4 panic=5 clk_ignore_unused pd_ignore_unused pstore.compress=none pstore.kmsg_bytes=524288 g_ether.dev_addr=$DEV g_ether.host_addr=$HOST oops=panic"
[ "${BOOTFLASHED:-1}" = 1 ] && CMDLINE="$CMDLINE xperia.bootflashed=1"
[ -n "${EXTRA_CMDLINE:-}" ] && CMDLINE="$CMDLINE $EXTRA_CMDLINE"
LEN=$(printf '%s' "$CMDLINE" | wc -c)
if [ "$LEN" -gt 236 ]; then
    echo "command line is $LEN characters; S1 adds ~615 and the phone will not boot above ~236" >&2
    exit 1
fi

cat "$K" "$DTB" > "$TMP/kernel-dtb.bin"
cat "$INITRD" "$FWCPIO" > "$TMP/ramdisk.cpio.gz"
mkbootimg --header_version 0 --os_version 16.1.0 --os_patch_level 2019-04 \
  --pagesize 4096 --base 0 --kernel_offset 0x20008000 --ramdisk_offset 0x22000000 \
  --second_offset 0x20f00000 --tags_offset 0x21e00000 \
  --kernel "$TMP/kernel-dtb.bin" --ramdisk "$TMP/ramdisk.cpio.gz" \
  --cmdline "$CMDLINE" --output "$OUT"
echo "wrote $OUT (cmdline $LEN chars)"
sha256sum "$OUT"
