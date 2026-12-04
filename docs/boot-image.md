# Building and testing a boot image

A boot image combines four parts:

1. the kernel `Image.gz` ([kernel.md](kernel.md)),
2. the DTB, appended to the kernel ([device-tree.md](device-tree.md)),
3. the initramfs: busybox, `/init` and `to-recovery`,
4. a second cpio with the Wi-Fi firmware, appended to the initramfs.

The scripts in [boot/](../boot/) and [dts/](../dts/) are generalized from the per-version build
scripts that produced the tested images. The commands inside are the same; they have not been run
in this generalized form. Check the output carefully before booting it.

## Host tools

`mkbootimg`, `dtc` (1.7.2 was used), `patch`, `cpio` (GNU, for `--reproducible`), `gzip`,
`fastboot` and `adb`, and the kernel build described in [kernel.md](kernel.md).
The project used a Debian 13 host.

## The initramfs

[boot/initramfs/init](../boot/initramfs/init) is the production init (tested, flashed since
v16). It:

1. mounts `/proc`, `/dev` (devtmpfs) and `/sys`,
2. looks for the partition whose GPT name is `userdata` by reading
   `/sys/class/block/*/uevent` (`PARTNAME=userdata`), retrying for up to 20 seconds,
3. mounts it as ext4 (`rw,noatime`) on `/newroot`,
4. checks that `/sbin/init` is executable *inside* the new root (Alpine's `/sbin/init` is an
   absolute symlink to `/bin/busybox`, which would otherwise resolve against the initramfs),
5. moves `/dev` and runs `switch_root` to `/sbin/init` (busybox init, then OpenRC).

Rescue paths, chosen on the kernel command line:

| Command line | Result |
|---|---|
| `xperia.stage2=1`, or no executable `/sbin/init` on the root | `switch_root` to `/opt/xperia/stage2`, a small shell script PID 1 that starts usb0, sshd, Wi-Fi and NTP ([rootfs/opt/xperia/stage2](../rootfs/opt/xperia/stage2)) |
| `xperia.rescue=1`, or no `userdata` partition, or the mount fails | Stays in the initramfs: usb0 at 172.16.42.1/24 and an unauthenticated **telnet root shell**, reachable over USB only ([security.md](security.md#initramfs-rescue-shell-unchanged-usb-only)) |

The initramfs rescue shell has no password. It is only reachable over the USB link, but anyone with a
cable gets root. See [security.md](security.md#rescue-shells).

The production init writes nothing to IMEM. Development images armed the recovery reason at
boot so that any crash landed in recovery; on a flashed system that would send every reset to
recovery, so this job moved to the `xperia-crashguard` service ([recovery.md](recovery.md)).

Build it:

```sh
boot/make-initramfs.sh kernel-build/usr/gen_init_cpio /path/to/static/busybox initramfs.cpio.gz
```

The busybox must be a **static aarch64** build with the `devmem` and `telnetd` applets. The
project used `/usr/bin/busybox` from Debian's `busybox-static` 1.37.0-6+b9 arm64 package
(sha256 `7d93682be37cf6ed46699f6fff546b80bf133cf8ec342c2d04bc23387f78bc34`). The same binary is
also installed on the root filesystem as `/opt/xperia/busybox`.

## The Wi-Fi firmware

The BCM43455 firmware and its NVRAM file are Sony's proprietary files. They are **not** in this
repository and must come from your own phone's stock software.

| Stock file | Content | Name in the initramfs |
|---|---|---|
| `fw_bcmdhd.bin` | STA firmware, BCM43455c0 `7.45.59.18 (r718509)`, 2017-08-31, CLM built in | `/lib/firmware/brcm/brcmfmac43455-sdio.bin` |
| `bcmdhd.cal` | NVRAM (board calibration) | `/lib/firmware/brcm/brcmfmac43455-sdio.sony,suzu-row.txt` |

The project used `fw_bcmdhd.bin` with sha256
`9a89cb5f6cd9bd34c8d4542a9328270eb69b725a9495f1a7391c13c75d747f7f`, from stock firmware
34.4.A.2.118. It copied both files from its recovery environment; their path in the stock system
image was not recorded. Look for them on the system or vendor partition of your phone, or in the
stock firmware package for your model. `fw_bcmdhd_apsta.bin` (access point firmware) is not
needed.

```sh
boot/make-firmware-cpio.sh fw_bcmdhd.bin bcmdhd.cal firmware.cpio.gz
```

The firmware must be in the initramfs: brcmfmac is built into the kernel, probes during boot
before the root filesystem is mounted, and there is no user-mode firmware helper. Copying the
same files to `/lib/firmware/brcm/` on the root filesystem as well allows a manual unbind and
bind later.

## The DTB

```sh
dts/make-dtb.sh kernel-build/arch/arm64/boot/dts/qcom/msm8956-sony-xperia-loire-suzu.dtb suzu-xperia-lab.dtb
```

Edit the Wi-Fi `local-mac-address` in the diff (or in the generated `.dts`, then recompile)
if you want your own address.

## The boot image

```sh
G_ETHER_DEV_ADDR=02:xx:xx:xx:xx:01 G_ETHER_HOST_ADDR=02:xx:xx:xx:xx:02 \
boot/build-boot-image.sh kernel-build/arch/arm64/boot/Image.gz suzu-xperia-lab.dtb \
    initramfs.cpio.gz firmware.cpio.gz xperia-alpine-boot.img
```

The two MAC addresses are for the USB gadget. Fixed addresses mean the host sees the same
interface name every time, so a NetworkManager profile can match it
([networking.md](networking.md#usb-networking)). Use locally administered addresses.

The script refuses a command line longer than 236 characters ([boot-chain.md](boot-chain.md#the-command-line-limit)).
With `xperia.bootflashed=1` the production line is 227 characters, so `xperia.stage2=1` does not
fit on top. For a rescue image, use `BOOTFLASHED=0 EXTRA_CMDLINE=xperia.stage2=1`
(222 characters, the tested v15-rescue line).

### What `xperia.bootflashed=1` does

It tells `/opt/xperia/xperia-reset` that the boot partition holds this image, so a plain
`reboot` may use the "normal boot" reason (boot partition). Without the flag, every reboot goes
to recovery. Leave it out of any image you test while the boot partition still holds Android:
a reboot would otherwise start Android, and Android must never boot on top of a userdata
partition that holds the Alpine root.

## Test before flashing

1. Enter fastboot ([boot-chain.md](boot-chain.md#entering-fastboot)).
2. `fastboot boot xperia-alpine-boot.img`. This runs the image once from RAM and changes
   nothing on the phone.
3. Wait for the USB network interface or Wi-Fi and log in with SSH.
4. Leave with `reboot-recovery` and come back with `adb reboot`.

The project booted each production image this way, ran the reboot tests, and only then
flashed it. Before the first flash it also verified that its backup of the stock boot partition
was byte-identical to the partition.

## Flashing

```sh
fastboot flash boot xperia-alpine-boot.img
```

This replaces whatever is on the boot partition (mmcblk0p22). Keep a backup of the original
boot partition and of your previous working image. A rollback is the same command with the old
image.

Never flash anything else. In particular TA, the bootloader partitions and FOTAKernel (the
recovery) must stay intact.
