# Research tools

Tools from the bring-up phase, before mainline could talk over USB. See
[docs/debugging.md](../docs/debugging.md) for how they were used.

| Path | What | State |
|---|---|---|
| `stub/stub-v02.S` | Four bare-metal payloads (PS_HOLD reset; PSCI then PS_HOLD; IMEM recovery reason; hand-written ramoops record) | Tested on the phone (v02a, v02b, v02c, v02d results in docs/debugging.md) |
| `stub/xl-mkstub.py` | Patches a reference Android boot image (header v0, arm64 Image.gz) so its entry branches to a payload; `verify` checks the result | Tested |
| `stub/build.sh` | Builds all four stub images from a reference TWRP image | Generalized from the tested script, not run in this form |
| `debug-init/init-panic-dump` | Init used in image v06: logs markers, arms the recovery reason, then panics so the full kernel log lands in ramoops | Tested |

These write hardware registers directly (IMEM 0x0860065c, PS_HOLD 0x004ab000). The addresses are
correct for the Xperia X (suzu) only. Do not run them on other hardware.
