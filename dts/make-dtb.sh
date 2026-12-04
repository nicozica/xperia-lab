#!/bin/sh
# STATUS: NOT end-to-end tested. Generalized from the per-version scripts that built the tested
# images (same commands, new parameter handling). Compare the result with docs/boot-image.md.
# Produce the Xperia Lab DTB from the upstream suzu DTB.
# Usage: dts/make-dtb.sh <upstream msm8956-sony-xperia-loire-suzu.dtb> <output.dtb>
#
# The upstream DTB comes from your own kernel build of msm8956-mainline v7.2.3-r0
# (arch/arm64/boot/dts/qcom/msm8956-sony-xperia-loire-suzu.dtb). The diff is against the
# dtc 1.7.2 decompilation of that DTB, so phandle numbers in it only match that exact source.
# A patch failure means your upstream DTB differs: port the changes by hand (see docs/device-tree.md).
#
# Before use: replace the placeholder Wi-Fi MAC (local-mac-address) with your own
# locally administered address, or keep the placeholder if you only have one phone.
set -eu
UP=${1:?usage: $0 <upstream.dtb> <output.dtb>}
OUT=${2:?usage: $0 <upstream.dtb> <output.dtb>}
HERE=$(cd "$(dirname "$0")" && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
dtc -q -I dtb -O dts -o "$TMP/suzu.dts" "$UP"
patch --no-backup-if-mismatch -s "$TMP/suzu.dts" < "$HERE/upstream-to-production.diff"
cp "$TMP/suzu.dts" "${OUT%.dtb}.dts"
dtc -q -I dts -O dtb -o "$OUT" "$TMP/suzu.dts"
echo "wrote $OUT and ${OUT%.dtb}.dts"
