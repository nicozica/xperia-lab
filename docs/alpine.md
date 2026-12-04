# Installing and configuring Alpine Linux

This is the sequence the project followed on 2026-11-27 and 2026-11-28. It erases Android and
everything stored on the phone.

## What you need

- A working boot image ([boot-image.md](boot-image.md)), tested with `fastboot boot`.
- A recovery with adb and a root shell in the FOTAKernel partition. The project used its own
  TWRP-based image (official TWRP 3.7.0_9-0 for suzu plus an overlay with Wi-Fi and SSH). That
  image is not published because it contains credentials. Official TWRP for suzu provides the
  adb shell, `mke2fs` and the `twrp` command used below.
- A static aarch64 busybox (the same one as in the initramfs) on the host.

## 1. Download and verify Alpine (tested)

```sh
B=https://dl-cdn.alpinelinux.org/alpine/v3.24/releases/aarch64
F=alpine-minirootfs-3.24.4-aarch64.tar.gz
curl -fLO $B/$F -fLO $B/$F.sha256 -fLO $B/$F.asc
curl -fL https://alpinelinux.org/keys/ncopa.asc -o ncopa.asc
sha256sum -c $F.sha256
export GNUPGHOME=$(mktemp -d)          # throwaway keyring
gpg --import ncopa.asc
gpg --fingerprint
gpg --verify $F.asc $F
```

The project's tarball had sha256 `4b14c18f7e90a063b61462ea1462a5732c154bf6adad594974fe6487cd98a8de`
and a good signature from key `0482 D840 22F5 2DF1 C4E7 CD43 293A CD09 07D9 495A`, the
fingerprint published on https://alpinelinux.org/downloads/. Compare against that page, not
against this document, when you use a newer release.

## 2. Format userdata (tested, destroys Android data)

From the recovery, over adb. Check the partition identity in the same session, right before
writing:

```sh
adb shell 'readlink /dev/block/by-name/userdata; grep PARTNAME /sys/class/block/mmcblk0p51/uevent'
# expected here: /dev/block/mmcblk0p51 and PARTNAME=userdata
```

Android encrypts userdata (full-disk encryption), and TWRP maps it through device mapper. TWRP's
own format removes the encryption:

```sh
adb shell twrp format data
adb reboot recovery
```

Then create a fresh filesystem on the whole partition, using the by-name link and never a
partition number typed by hand:

```sh
adb shell 'umount /sdcard; umount /data; ls /sys/class/block/mmcblk0p51/holders; grep mmcblk0p51 /proc/mounts'
adb shell 'mke2fs -t ext4 -L alpine -m 1 /dev/block/by-name/userdata'
adb shell 'e2fsck -fn /dev/block/by-name/userdata'
```

The `holders` and `/proc/mounts` checks must print nothing before `mke2fs`.

## 3. Unpack the root filesystem (tested)

TWRP's toybox `tar` cannot preserve permissions and owners, so use the static busybox:

```sh
adb push alpine-minirootfs-3.24.4-aarch64.tar.gz busybox /tmp/
adb shell 'chmod 755 /tmp/busybox; mkdir -p /mnt/alpine
           mount -t ext4 /dev/block/by-name/userdata /mnt/alpine
           cd /mnt/alpine && /tmp/busybox tar --numeric-owner -xzf /tmp/alpine-minirootfs-3.24.4-aarch64.tar.gz'
```

Then add the bootstrap files on top:

| Path | Content |
|---|---|
| `/opt/xperia/busybox` | The static busybox (Alpine's own busybox has no `devmem`) |
| `/opt/xperia/stage2` | [rootfs/opt/xperia/stage2](../rootfs/opt/xperia/stage2): the temporary PID 1 before OpenRC |
| `/opt/xperia/to-recovery` | [rootfs/opt/xperia/to-recovery](../rootfs/opt/xperia/to-recovery) |
| `/etc/hostname` | Your host name |
| `/etc/apk/repositories` | `https://dl-cdn.alpinelinux.org/alpine/v3.24/main` and `.../v3.24/community` |
| `/etc/resolv.conf` | Any working DNS servers |

`sync`, unmount, run `e2fsck -fn` again.

**From now on, never use TWRP's wipe, format or backup functions on Data.** TWRP mounts the
Alpine partition on `/data` read-write. And never let Android boot again: it would find an
unencrypted userdata partition and try to set it up.

## 4. First boot and packages

On a bare minirootfs there is no sshd yet, so the first login needs another way in.

**What the project did (tested).** The project's stage2 started sshd and, when that failed for
180 seconds, fell back to an unauthenticated telnet root shell. The very first stage2 started
telnet directly. The project logged in over telnet on the USB link and installed the packages
below. That fallback was removed from the public stage2 because it could expose a root shell to
the Wi-Fi network ([security.md](security.md#stage2-telnet-fallback-removed-in-this-repository)).
With the public stage2 this route no longer works.

**With the public scripts (reconstructed, not tested).** Use the initramfs rescue shell, which
is reachable over USB only, and work in a chroot:

1. Boot the image with `fastboot boot`, with `xperia.rescue=1` added to the command line (mind the
   236 character limit, [boot-chain.md](boot-chain.md)).
2. On the host, bring up the USB link (`172.16.42.2/24`, see [networking.md](networking.md#usb-networking))
   and share the host's internet connection with [tools/host-usb-nat.sh](../tools/host-usb-nat.sh).
3. `telnet 172.16.42.1` from the host, then in the rescue shell:
   ```sh
   ip route add default via 172.16.42.2
   for u in /sys/class/block/*/uevent; do grep -qx PARTNAME=userdata $u && echo $u; done
   mkdir -p /newroot
   mount -t ext4 /dev/mmcblk0pNN /newroot        # the partition found above
   mount -t proc proc /newroot/proc
   mount -t sysfs sysfs /newroot/sys
   mount -o bind /dev /newroot/dev
   chroot /newroot /bin/sh                        # needs busybox's chroot applet
   ```
4. Set the clock from the host's UTC time (`date -u -s ...`). The phone starts in 1970 without
   network time, and TLS for `apk` fails with a wrong clock.
5. Install the base system (this step is the tested one):
   ```sh
   apk update
   apk add alpine-base openrc openssh
   apk add wpa_supplicant iw
   ```
6. Do step 5 below (SSH key and host keys) still inside the chroot. Then leave the chroot,
   unmount everything under `/newroot` with `sync` first, and boot again without
   `xperia.rescue=1`.

## 5. SSH (tested)

Put your public key in `/root/.ssh/authorized_keys` (directory 700, file 600), generate host
keys with `ssh-keygen -A`, and allow keys only. The project used
`/etc/ssh/sshd_config.d/10-xperia.conf` with these settings, confirmed with `sshd -T`:

```
PermitRootLogin prohibit-password
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
AuthenticationMethods publickey
```

Test that a password login is refused. Disable SSH connection sharing for such tests
(`-o ControlMaster=no -o ControlPath=none`): a reused connection makes any login test pass.
This caught the project twice.

Note on early boots: sshd refuses to start until the kernel random number generator is ready.
With a long command line this took 77 seconds; stage2 therefore retries sshd for up to three
minutes. With the production command line the CRNG is ready after 3 to 4 seconds.

## 6. OpenRC as init (tested)

Install the files from [rootfs/](../rootfs/) as listed in [rootfs/README.md](../rootfs/README.md),
then set up the runlevels:

```sh
rc-update add devfs sysinit; rc-update add dmesg sysinit; rc-update add mdev sysinit
for s in sysctl hostname bootmisc syslog seedrng swclock xperia-backlight-off; do rc-update add $s boot; done
for s in networking sshd ntpd crond local xperia-battery xperia-wifi xperia-crashguard xperia-led; do rc-update add $s default; done
for s in killprocs mount-ro savecache; do rc-update del $s shutdown 2>/dev/null; done
```

The shutdown runlevel is deliberately empty: reboots bypass OpenRC's shutdown sequence
([recovery.md](recovery.md)). `xperia-backlight-off` and `xperia-led` need the matching DT nodes and
do nothing without them.

The project's phone also runs `tailscale` and `nginx` in the default runlevel. Those were set up
by hand and are described in [networking.md](networking.md#tailscale) and
[known-issues.md](known-issues.md); their configuration is not part of this repository.

`/etc/inittab` ([rootfs/etc/inittab](../rootfs/etc/inittab)) has no getty lines, because there is no
display and they would respawn forever.

After a reboot with this setup, all default services came up. Memory use after boot was about
66 MiB, or about 96 MiB with tailscaled running.

## 7. The clock

The phone has no usable real-time clock under mainline. OpenRC's `swclock` service sets the
clock at boot from the modification time of `/var/lib/misc/openrc-shutdowntime`, then `ntpd`
corrects it. OpenRC only updates that file on a clean shutdown, which never happens here, so:

- `xperia-reset` touches it before every planned reset, and
- [rootfs/etc/periodic/15min/xperia-swclock](../rootfs/etc/periodic/15min/xperia-swclock)
  touches it every 15 minutes through `crond`.

Both only touch the file when the year is 2026 or later, so a clock that fell back to 1970 never
moves the reference backwards.

## Not covered

After the steps above, the owner of the phone added an admin user, doas, nginx (listening on
127.0.0.1:8080 only) and an rsync-based website deployment. Those were set up by hand and are
not documented here. The remote desktop that runs as that user is described in
[desktop.md](desktop.md).
