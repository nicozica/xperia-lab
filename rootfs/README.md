# Root filesystem files

These files go onto the Alpine root filesystem at the same path, relative to `/`.
All scripts are POSIX shell for busybox ash. Mode 755 for scripts and init scripts, 644 for the
rest.

| File | Purpose | Runlevel | State |
|---|---|---|---|
| `etc/inittab` | busybox init: OpenRC sysinit/boot/default, no gettys, `xperia-reset` as the shutdown action | | Tested |
| `etc/network/interfaces` | `lo` and the USB link `usb0` (172.16.42.1/24, default route metric 100). wlan0 is not here on purpose | | Tested |
| `etc/init.d/xperia-wifi` | Starts `/opt/xperia/wifi-up` after networking. Nothing depends on it, so a Wi-Fi failure cannot block the boot | default | Tested |
| `etc/conf.d/xperia-wifi` | Static Wi-Fi address, gateway and DNS for `wifi-up`. **Edit before use** | | New for this release |
| `opt/xperia/wifi-up` | Associates, checks the address with `arping -D`, sets the address and a metric-10 default route | | Tested logic; settings moved to conf.d for this release, untested in that form |
| `etc/init.d/xperia-battery` | Runs the battery watchdog under `supervise-daemon` | default | Tested |
| `opt/xperia/battery-watch` | Battery watchdog v2 ([docs/battery.md](../docs/battery.md)) | | Tested, byte-identical to the deployed version |
| `etc/init.d/xperia-crashguard` | Arms the recovery restart reason after a successful boot | default | Tested (arming); landing after a real crash never observed |
| `etc/init.d/xperia-backlight-off` | Switches the WLED backlight off | boot | Tested |
| `etc/init.d/xperia-led`, `etc/conf.d/xperia-led` | Loads `leds-as3668`, sets a steady low green LED | default | Tested |
| `etc/periodic/15min/xperia-swclock` | Keeps the swclock reference fresh | (crond) | Tested |
| `opt/xperia/xperia-reset` | The only reboot/power-off path ([docs/recovery.md](../docs/recovery.md)) | | Tested |
| `opt/xperia/to-recovery` | Minimal reset into recovery, used by the battery watchdog | | Tested |
| `opt/xperia/stage2` | Rescue PID 1 (`xperia.stage2=1`): usb0, sshd, Wi-Fi, NTP | | Tested as v4. The telnet fallback was removed for publication; that change is **untested** ([security.md](../docs/security.md#stage2-telnet-fallback-removed-in-this-repository)) |
| `sbin/reboot`, `sbin/poweroff`, `sbin/halt` | Replace busybox's applet links; run `xperia-reset` detached | | Tested |
| `usr/local/sbin/reboot-recovery` | Same, for a deliberate trip to recovery | | Tested |

Also needed on the phone, not in this directory:

- `/opt/xperia/busybox`: the static busybox with `devmem` (see [docs/boot-image.md](../docs/boot-image.md)).
- `/etc/wpa_supplicant/wpa_supplicant.conf`: create it on the phone with
  [tools/wifi-cred-setup.sh](../tools/wifi-cred-setup.sh).
- For the LED: `/lib/modules/7.2.3-msm8956-v2/` with `leds-as3668.ko`, `modules.builtin`,
  `modules.builtin.modinfo`, then `depmod` ([docs/kernel.md](../docs/kernel.md#building-one-module-later-tested)).

`sbin/reboot`, `sbin/poweroff` and `sbin/halt` replace symlinks to busybox. Keep a copy of the
originals, and note that an `apk upgrade` of busybox may put the links back. The project did not
check this.

The project installed these files over SSH with small deploy scripts that kept a backup of every
replaced file. Those scripts were specific to the lab and are not included.
