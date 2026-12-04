# Recovery, reboots and the reset path

## The recovery system

Sony's loire phones have a recovery slot in the FOTAKernel partition. The project keeps a
TWRP-based system there (it calls it "Server v02.1"): official TWRP 3.7.0_9-0 for suzu, with
the Sony 4.9 kernel, plus an overlay that adds Wi-Fi and a dropbear SSH server. It serves three
purposes:

1. a rescue system with adb and a root shell when Alpine does not boot,
2. the **safe state** for battery problems, because its kernel runs Sony's own charger code,
3. an observation platform: it can read mainline's crash log from RAM after a warm reset
   ([debugging.md](debugging.md)).

That image is not published (it contains Wi-Fi credentials and SSH host keys). Plain official
TWRP in FOTAKernel should cover points 1 to 3 over USB with adb, since it is the same
base image and kernel. The project did not test plain TWRP in that slot.

## Planned resets: xperia-reset (tested)

The kernel's own reboot lands in S1 service mode ([boot-chain.md](boot-chain.md#why-the-kernels-own-reboot-cannot-be-used)),
and an attempt to keep OpenRC's shutdown sequence failed twice
([failed-experiments.md](failed-experiments.md#reboot-path)). The project gave up on both and
uses one script for every exit:
[rootfs/opt/xperia/xperia-reset](../rootfs/opt/xperia/xperia-reset).

1. Stop `sshd`, `wpa_supplicant`, `ntpd`, `crond`, then `syslogd` and `klogd`, with plain
   signals.
2. Touch the swclock reference file if the clock is plausible.
3. `sync`, remount `/` read-only (fallback: SysRq `s` and `u`), `sync`.
4. Write the restart reason to IMEM 0x0860065c.
5. Write 0 to PS_HOLD 0x004ab000.

The reason is 0x77665501 (normal boot) only for `reboot` on an image with
`xperia.bootflashed=1`. Everything else, including `poweroff` and `halt`, uses 0x6f656d46 and
ends in recovery. `poweroff` is therefore not a real power-off.

`reboot`, `poweroff`, `halt` and `reboot-recovery` are small wrappers that start `xperia-reset`
detached with `setsid` (stopping sshd ends the SSH session that ran the command). Options such as
`-f` are ignored on purpose. `/etc/inittab` runs `xperia-reset reboot` as its shutdown action, so
even a signal to PID 1 resets through PS_HOLD before busybox init can call the kernel's reboot.

For testing, `XPERIA_DRYRUN=1` prints the steps instead of running them, and `XPERIA_CMDLINE`
replaces `/proc/cmdline`:

```sh
XPERIA_DRYRUN=1 /opt/xperia/xperia-reset reboot-recovery
```

Results on the flashed system: `reboot` returned to Alpine in about 35 s, `reboot-recovery`
reached recovery in about 15 s, `adb reboot` returned to Alpine in about 31 s. The ext4
filesystem was clean every time.

[rootfs/opt/xperia/to-recovery](../rootfs/opt/xperia/to-recovery) is the minimal version (sync,
remount read-only, IMEM, PS_HOLD), used by the battery watchdog.

## Unplanned resets: the crash guard

While Linux runs, S1 leaves 0xABADBABE in IMEM. Where S1 sends an unplanned reset with that
value is unknown. [xperia-crashguard](../rootfs/etc/init.d/xperia-crashguard) runs last in the
default runlevel and writes "oemF" to IMEM, checking the readback. With the command line's
`panic=5` and `oops=panic`, a kernel crash then resets after 5 seconds and lands in recovery.
Planned resets overwrite the value right before PS_HOLD.

This landing has never been observed on a real crash. A hang without a panic is not covered at
all (no working hardware watchdog).

## Getting back to Alpine

From recovery: `adb reboot`. It writes the normal-boot reason, which also clears S1's sticky
recovery override ([boot-chain.md](boot-chain.md#the-sticky-recovery-override)).

## When nothing answers

1. Force a restart: hold Power + Volume Up until the phone vibrates. This is a cold reset: RAM
   contents, and with them any crash log, are lost.
2. The phone boots Alpine or recovery, depending on the override.
3. For a broken boot image: enter fastboot and `fastboot boot` a known-good image, or flash
   the previous one.

The rescue command line options (`xperia.stage2=1`, `xperia.rescue=1`) are described in
[boot-image.md](boot-image.md#the-initramfs).
