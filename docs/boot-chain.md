# Boot chain: the S1 bootloader, boot images and reset routing

Everything in this document was observed on the phone unless it is marked as a hypothesis.

## Boot image format

The S1 bootloader accepts a classic Android boot image:

- header version 0, page size 4096
- kernel = `Image.gz` with the DTB appended (no separate DTB section)
- load addresses copied from the official TWRP image for suzu: base 0, kernel 0x20008000,
  ramdisk 0x22000000, second 0x20f00000, tags 0x21e00000

```sh
mkbootimg --header_version 0 --os_version 16.1.0 --os_patch_level 2019-04 \
  --pagesize 4096 --base 0 --kernel_offset 0x20008000 --ramdisk_offset 0x22000000 \
  --second_offset 0x20f00000 --tags_offset 0x21e00000 \
  --kernel kernel-dtb.bin --ramdisk ramdisk.cpio.gz --cmdline "..." --output boot.img
```

[boot/build-boot-image.sh](../boot/build-boot-image.sh) wraps this.

Other facts:

- S1 does not check the SHA1 ID in the boot image header.
- There is no AVB footer. `fastboot flash boot` warns "skip copying boot image avb footer
  (boot partition size: 0)". The warning is harmless.
- The kernel's `image_size` must fit between 0x20080000 and 0x21e00000 (29.5 MiB), where the
  tags begin. The production kernel is 27.3 MiB.
- S1 rejects unsigned ELF kernels and falls back to Android.

## The command-line limit

S1 appends about **615 characters** of its own to the command line in the boot image
(board parameters, `warmboot=` and more). Combined lengths of 844 and 851
characters booted. 922 and 938 did not: no boot, no USB, no panic, nothing.

**Keep the boot image command line at or below 236 characters.** The exact limit lies somewhere
between 851 and 922 combined characters and was not measured. This one cost several hours,
because the failing images also contained device tree changes that looked like the obvious
cause. See [failed-experiments.md](failed-experiments.md#command-line-length).

The production command line is 227 characters:

```
console=tty0 rdinit=/init maxcpus=4 panic=5 clk_ignore_unused pd_ignore_unused
pstore.compress=none pstore.kmsg_bytes=524288 g_ether.dev_addr=<MAC> g_ether.host_addr=<MAC>
oops=panic xperia.bootflashed=1
```

(One line in practice.) `oops=panic` is the boot parameter. `panic_on_oops=1` is only a sysctl
name, and as a boot parameter it does nothing.

## Restart reasons and PS_HOLD

The Qualcomm reset hardware is simple: writing 0 to the PS_HOLD register resets the SoC.
Before that, the kernel writes a "restart reason" into a fixed IMEM location that the bootloader
reads on the next boot.

| Register | Address |
|---|---|
| IMEM restart reason (32 bit) | 0x0860065c |
| PS_HOLD | 0x004ab000 |

| Value | Meaning to S1 |
|---|---|
| 0x77665501 | Normal boot: boot partition |
| 0x6f656d46 ("oemF") | Recovery: FOTAKernel |
| 0x77665500 | Bootloader. S1 seems to ignore it (hypothesis) |
| 0xABADBABE | What S1 leaves in IMEM while Linux runs. Possibly its unexpected-reset marker (hypothesis) |

The recovery value is **not** the generic Qualcomm 0x77665502. Sony's loire kernel source
(`msm-poweroff.c`, S1BOOT path) uses "oemF", and the legacy kernel binary on the phone confirms
it.

Sony's legacy kernel resets by setting the PMIC PON warm-reset configuration, a PON reason,
the IMEM magic and then dropping PS_HOLD. It never uses PSCI. Xperia Lab's scripts only write IMEM and
drop PS_HOLD, and that was enough for every planned reset in the project.

S1 tells the next kernel why it booted with `warmboot=` on the command line.

### Why the kernel's own reboot cannot be used

- From bare metal, PSCI SYSTEM_RESET returns without resetting (hypothesis, strongly
  supported: a stub that called it hung; a stub that fell back to PS_HOLD reset).
- From a running mainline kernel, a plain `reboot` lands in S1 **service mode** (USB ID
  0fce:adde). The PSCI restart handler (priority 129) runs before the Qualcomm one (128).
  Why this ends in service mode is not known. One explanation is that the firmware's PSCI reset
  leaves a mark that S1 treats as a service-mode request (hypothesis).

So all reboots go through `/opt/xperia/xperia-reset`, which writes IMEM and PS_HOLD directly.
See [recovery.md](recovery.md).

`devmem` access to these registers works with `CONFIG_STRICT_DEVMEM=y` because
`CONFIG_IO_STRICT_DEVMEM` is not set.

## The sticky recovery override

Once S1 has booted recovery because of "oemF", it stores its own override
(`oemandroidboot.wb_override=0x6f656d46` on the next command line). The override:

- survives a power-off,
- is cleared only by a boot with restart reason 0x77665501, for example `adb reboot` from the
  recovery,
- is not stored in the PMIC PON SOFT_RB_SPARE register (those registers read the same with and
  without the override). Where S1 keeps it is unknown.

In practice: after any visit to recovery, cold power-on keeps landing in recovery until you run
`adb reboot` from it.

## Routing table of the finished system

| Action | Lands in |
|---|---|
| Power cut or cold power-on, no override set | Alpine |
| `reboot` on Alpine (needs `xperia.bootflashed=1` on the command line) | Alpine |
| `reboot-recovery`, `poweroff`, `halt` on Alpine | Recovery, sticky until `adb reboot` |
| `adb reboot` from recovery | Alpine (also clears the override) |
| Cold power-on after a recovery visit | Recovery |
| Unplanned reset (panic, oops) with the crash guard armed | Recovery (expected, never observed) |

## Entering fastboot

Fastboot is how you test images without flashing them (`fastboot boot image.img` loads an
image into RAM and boots it once).

1. If Linux is running, `sync` first.
2. Force the phone off: hold Power + Volume Up until it vibrates three times, with USB
   unplugged.
3. Hold Volume Up and plug in USB. The LED turns blue and the phone is in fastboot mode.

`fastboot boot` of the official TWRP image works. Bootloader "OKAY" only means the image was
accepted, not that it booted.
