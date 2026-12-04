#!/bin/sh
# STATUS: NOT end-to-end tested. Generalized from the per-version scripts that built the tested
# images (same commands, new parameter handling). Compare the result with docs/boot-image.md.
# Build the Xperia Lab initramfs (gzip'd newc cpio) from boot/initramfs/.
# Usage: boot/make-initramfs.sh <gen_init_cpio> <static-arm64-busybox> <output.cpio.gz>
#   gen_init_cpio: from your kernel build tree (usr/gen_init_cpio after building the kernel)
#   busybox:       a STATIC aarch64 busybox with devmem and telnetd. The project used
#                  /usr/bin/busybox from Debian's busybox-static 1.37.0-6+b9 (arm64),
#                  sha256 7d93682be37cf6ed46699f6fff546b80bf133cf8ec342c2d04bc23387f78bc34.
# The Wi-Fi firmware is a separate cpio appended afterwards (boot/make-firmware-cpio.sh).
set -eu
GEN=${1:?usage: $0 <gen_init_cpio> <busybox> <out.cpio.gz>}
BB=${2:?usage: $0 <gen_init_cpio> <busybox> <out.cpio.gz>}
OUT=${3:?usage: $0 <gen_init_cpio> <busybox> <out.cpio.gz>}
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/rootfs/bin"
cp "$HERE/initramfs/init" "$TMP/rootfs/init"
cp "$HERE/initramfs/to-recovery" "$TMP/rootfs/bin/to-recovery"
cp "$BB" "$TMP/rootfs/bin/busybox"
cp "$HERE/initramfs/initramfs.list" "$TMP/"
(cd "$TMP" && "$GEN" initramfs.list) | gzip -9n > "$OUT"
echo "wrote $OUT"
