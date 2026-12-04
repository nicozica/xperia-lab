#!/bin/sh
# STATUS: NOT end-to-end tested. Generalized from the per-version scripts that built the tested
# images (same commands, new parameter handling). Compare the result with docs/boot-image.md.
# Pack the Broadcom BCM43455 firmware and NVRAM into a cpio that is appended to the initramfs.
# brcmfmac is built in and requests its firmware before switch_root, with no user-mode helper,
# so the files must be inside the initramfs at /lib/firmware/brcm/.
#
# The files are Sony's proprietary firmware and are NOT part of this repository. Copy them
# from your own phone's stock software (see docs/boot-image.md):
#   fw_bcmdhd.bin  - STA firmware  -> brcmfmac43455-sdio.bin
#   bcmdhd.cal     - NVRAM         -> brcmfmac43455-sdio.sony,suzu-row.txt
# The board-specific NVRAM name stops a generic brcmfmac43455-sdio.txt from shadowing Sony's.
#
# Usage: boot/make-firmware-cpio.sh <fw_bcmdhd.bin> <bcmdhd.cal> <output.cpio.gz>
set -eu
FW=${1:?usage: $0 <fw_bcmdhd.bin> <bcmdhd.cal> <out.cpio.gz>}
CAL=${2:?usage: $0 <fw_bcmdhd.bin> <bcmdhd.cal> <out.cpio.gz>}
OUT=${3:?usage: $0 <fw_bcmdhd.bin> <bcmdhd.cal> <out.cpio.gz>}
OUT=$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/lib/firmware/brcm"
cp "$FW"  "$STAGE/lib/firmware/brcm/brcmfmac43455-sdio.bin"
cp "$CAL" "$STAGE/lib/firmware/brcm/brcmfmac43455-sdio.sony,suzu-row.txt"
chmod 755 "$STAGE/lib" "$STAGE/lib/firmware" "$STAGE/lib/firmware/brcm"
chmod 644 "$STAGE"/lib/firmware/brcm/*
# Fixed owner and mtime plus gzip -n keep the output reproducible.
find "$STAGE" -exec touch -h -d '2026-11-27 00:00:00 UTC' {} +
(cd "$STAGE" && printf '%s\n' lib lib/firmware lib/firmware/brcm \
    lib/firmware/brcm/brcmfmac43455-sdio.bin 'lib/firmware/brcm/brcmfmac43455-sdio.sony,suzu-row.txt' \
    | cpio -o -H newc -R 0:0 --reproducible --quiet) | gzip -n -9 > "$OUT"
echo "wrote $OUT"
