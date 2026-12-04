#!/bin/sh
# Build the four stub v02 payloads and wrap each one into a copy of a reference boot image.
# Usage: research/stub/build.sh <reference-twrp-boot.img> <output-dir>
# The project used the official TWRP 3.7.0_9-0 image for suzu
# (sha256 cd0d54f0db6edc21196b6657590b45aa5b40a99e958050486409046a4db3f288). xl-mkstub.py expects
# its 4.9 Image layout (zero area 0x40..0x800) and refuses images that do not fit.
# Needs an aarch64-linux-gnu binutils/gcc cross toolchain and python3.
set -eu
REF=${1:?usage: $0 <reference.img> <outdir>}
OUTDIR=${2:?usage: $0 <reference.img> <outdir>}
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUTDIR"
cd "$OUTDIR"
for v in a b c d; do
    V=$(echo $v | tr a-z A-Z)
    aarch64-linux-gnu-gcc -c -DVARIANT_$V -o payload-v02$v.o "$HERE/stub-v02.S"
    aarch64-linux-gnu-ld -Ttext=0 -o payload-v02$v.elf payload-v02$v.o
    aarch64-linux-gnu-objcopy -O binary payload-v02$v.elf payload-v02$v.bin
    aarch64-linux-gnu-objdump -D -b binary -m aarch64 payload-v02$v.bin > payload-v02$v.dis
    rm -f payload-v02$v.o payload-v02$v.elf
    python3 -I "$HERE/xl-mkstub.py" build --base "$REF" --payload payload-v02$v.bin --out xperia-stub-v02$v.img
done
