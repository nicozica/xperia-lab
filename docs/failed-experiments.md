# Failed and inconclusive experiments

Recorded because each one either cost real time or taught something about this phone.

## Early mainline attempts (before the stub ladder)

- **Mainline boot images v01 and v02** (kernel 7.2.3 + upstream suzu DTB): black screen, no
  USB. Inconclusive. A running kernel would look the same: suzu has no display node and USB
  needed three DT fixes. The images had no `panic=`, and the init looped forever, so nothing
  could reset or report.
- **v03, TEXT_OFFSET patch** (image header offset 0 to 0x80000): same outcome, could not tell
  anything apart.
- **v04, unsigned ELF kernel**: S1 rejected it and booted Android. ELF dropped.
- **lk2nd** as a secondary bootloader (`LK2ND_FORCE_FASTBOOT=1`, msm8952 target): Android started
  after `fastboot boot`. Inconclusive: nobody verified that the option was really in the binary.
  lk2nd support for loire was an open upstream question at the time (msm8916-mainline/lk2nd
  issue 563).
- **Stub v01** (TWRP kernel with its entry patched to a PSCI SYSTEM_RESET): black screen, blue
  LED, no reset. Explained later: PSCI SYSTEM_RESET returns without resetting on this firmware.
- `adb reboot bootloader` from recovery came back as Android instead of fastboot. Fits the
  observation that S1 ignores the 0x77665500 reason (hypothesis).

Lesson: change one thing at a time, and get a positive signal before testing drivers
([debugging.md](debugging.md)).

## Stub v02d ramoops marker

A bare-metal stub wrote a ramoops record by hand, set the recovery reason and dropped PS_HOLD.
The phone reached recovery, but the marker was missing. Other controls showed that RAM does
survive warm resets. The likely cause is the cache and MMU state at bare-metal entry
(hypothesis). Not pursued, because the kernel-based ramoops path worked.

## ULPI PHY supplies without a working fuel gauge (v07)

Adding the PHY supplies alone changed nothing: RPM SMD never came up, so the PHY and the eMMC
kept deferring. The fuel gauge oops was blocking it. Disabling the fuel gauge (v08) unblocked
RPM.

A first draft of the supply fix renamed the supplies on the wrong PHY node (the 28nm femto PHY).
It was caught in review before any boot.

## Command line length

Images v12b to v12e hung completely: no USB, no panic, no log. They contained several DT
changes (fuel gauge, `qcom,trng`, VADC prescale), so the DT was the obvious suspect. A control
boot of the last good image (v12a) worked, which showed the problem was in the new images. The
real difference was the command line: v12b added the two fixed USB MAC parameters, which pushed
the combined length (ours plus S1's 615 characters) to 922. Images at 844 and 851 characters had
booted. Shortening the command line (v12f) fixed everything.

Two side findings from this round:

- `panic_on_oops=1` is not a boot parameter. Images that used it never had panic-on-oops.
  The boot form is `oops=panic`.
- With the long command line the kernel CRNG took 77 seconds to become ready, and sshd failed
  until then. With the short one it takes 3 to 4 seconds.

## Reboot path

| Image | Attempt | Result |
|---|---|---|
| v15 | Plain `reboot` with OpenRC (empty shutdown runlevel) | S1 service mode, and the ext4 journal had to be replayed |
| v15b | `::shutdown:` in inittab running a final reset script after OpenRC's `killprocs` and `mount-ro` | S1 service mode again |
| v15c | Wrappers that started the reset in a detached `setsid` job | Hung half shut down: OpenRC's `killprocs` killed the detached job (cause partly a hypothesis) |

Decision: stop debugging OpenRC's shutdown. All exits now run the reset sequence that was already
proven (`xperia-reset`, [recovery.md](recovery.md)), with no OpenRC shutdown runlevel at all.
That worked on the first try.

## Cortex-A72 at boot (v16-6cpu)

`maxcpus=6` hung the phone early: no USB, no panic reset. Bringing a core online later is
refused by the kernel (Spectre-v2 capability conflict). Details in
[hardware.md](hardware.md#cortex-a72-cores). The project stays on four A53 cores.

## APSS hardware watchdog

Image v18 added a `sleep-clk` fixed clock (32764 Hz) and a `watchdog@b017000` node
(`qcom,kpss-wdt`), with register offsets checked identical in Sony's `watchdog_v2.c` and
mainline's `qcom-wdt.c`. `CONFIG_QCOM_WDT=y` was already built in. The feeder was busybox
`watchdog -F -T 30 -t 10 /dev/watchdog0`.

| Stage | Observation |
|---|---|
| 1 | The driver registers `watchdog0` but does not start the timer (state inactive for 152 s) |
| 2 | The feeder starts it and pets it correctly (no reset over 78 s with a 30 s timeout) |
| 3 | `kill -9` of the feeder: the kernel logs "watchdog did not stop!", but there is **no reset** after 30 s, nor after 88 s |

Register reads explained part of it: the counter runs at 32764 Hz only while CPU0 is not
power-collapsed. On the idle phone it advanced at about 1,200 to 2,000 ticks per second, so the
effective timeout was about six minutes. When the count finally reached the bite threshold,
the phone did **not** reset. Ping still answered and TCP connections to port 22 opened, but sshd
never replied; then the network died. The USB gadget stayed enumerated. There was no adb, no
fastboot, no reset, and no crash log after the forced power-off.

The most likely explanation is that the bite goes to TrustZone, which neither resets nor
returns (hypothesis; Sony's legacy driver has related secure-world code paths).

**Conclusion: on this firmware the APSS watchdog turns a hang into a worse hang. Never enable
it.** No DTB that is booted or flashed may contain the node.

## Tailscale with kernel TUN

`tailscaled` failed because `CONFIG_TUN` is a module and no modules were installed. Solved with
userspace networking instead of a kernel rebuild ([networking.md](networking.md#tailscale)).

## First Wi-Fi credential script and DHCP

- The first credential script piped the passphrase into `wpa_passphrase`, which fails on a pipe
  in version 2.11 ("tcgetattr: Not a tty").
- DHCP gave the phone an address another device on the network was already using. Replaced by
  a static address with a duplicate address check.

## Battery watchdog v1

Assumed the wrong current sign, so one of its three safety trips could never fire. Found by
review against measured values, fixed in v2 ([battery.md](battery.md#version-1-had-a-sign-bug)).
