# Debugging a phone without a serial console

Sony never published UART pads for the loire phones, mainline has no display driver for suzu,
and USB needs a long driver chain before it shows anything. In the early attempts the phone
showed a black screen and no USB, and that told nothing: a correctly running kernel looks
exactly the same.

The project's rule from then on: **first build a signal that does not depend on any driver
under test.** Bootloader "OKAY" from fastboot only means the image was accepted.

## Step 1: prove the handoff with a bare-metal stub

[research/stub/](../research/stub/) holds the stub ladder. Each variant replaces the first
instruction of a known-good kernel (the official TWRP image) with a branch to a few
instructions of assembly, and keeps everything else byte-identical:

| Variant | Payload | What it proves |
|---|---|---|
| v02a | write 0 to PS_HOLD | S1 jumps to our code, and a PS_HOLD write from EL1 resets the SoC |
| v02b | PSCI SYSTEM_RESET, then PS_HOLD | Whether the firmware's PSCI reset works (it returned) |
| v02c | IMEM "oemF", then PS_HOLD | Whether S1 honours the IMEM recovery reason on its own |
| v02d | v02c + a ramoops record written by hand | Whether RAM survives this reset (marker not recovered; cache state at entry is the suspect, a hypothesis) |

A reset about 3 seconds after `fastboot boot` of v02a was the first positive signal of the
project. Host-side USB events were logged with `udevadm monitor` and wall-clock timestamps
to see exactly when the phone disconnected and what came back.

`xl-mkstub.py` builds and verifies these images (`build` and `verify` subcommands);
[research/stub/build.sh](../research/stub/build.sh) builds all four. You need the official
TWRP image for suzu as the base.

## Step 2: read mainline's log after a warm reset

The legacy (Sony 4.9) kernel in the recovery supports ramoops at 0x57f00000 (1 MiB). If mainline
writes its log into the same RAM region with a layout the legacy kernel understands, and the
reset keeps RAM, the recovery shows mainline's log in `/sys/fs/pstore/`.

What was needed:

- DT: the ramoops node with `ecc-size = <0>` (legacy uses no ECC) and `no-map`. The zone bases
  already matched legacy. Do not set `pmsg-size` to 0: that moves the console zone.
- Command line: `pstore.compress=none pstore.kmsg_bytes=524288`. The first dump was
  deflate-compressed, and legacy failed to decompress it ("decompression failed -5"); it was
  decoded on the host as raw deflate.
- An init that logs markers to `/dev/kmsg`, arms the recovery reason in IMEM and ends with a
  deliberate panic (`echo c > /proc/sysrq-trigger`). The panic dumps the whole log to ramoops,
  `panic=5` resets, and S1 boots the recovery because of the IMEM value.
  [research/debug-init/init-panic-dump](../research/debug-init/init-panic-dump) is the version
  that produced the first complete plaintext log.
- In the recovery: `adb pull /sys/fs/pstore/` and read `dmesg-ramoops-*`.

Forced restarts (Power + Volume Up) are cold resets and lose the log. Let the phone reset itself.

This loop found everything that followed: the fuel gauge oops, the missing PHY supplies, the
missing VBUS description, and finally a working USB link.

## Step 3: change one thing per image

Every boot image in the project had a version number, a short README with a hypothesis, the
expected observations and a recovery plan, and a SHA256SUMS file. Each image changed one thing
relative to the previous one. When something broke, a control boot of the previous image
separated "the image is wrong" from "the phone is in a strange state". That is how the command
line limit was found ([failed-experiments.md](failed-experiments.md#command-line-length)).
