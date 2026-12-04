# Known issues and open items

| Issue | Impact | Status |
|---|---|---|
| No hardware watchdog | A hung kernel (no panic) stays hung until someone forces a power-off. The battery watchdog stops too | Open. The APSS watchdog is unusable ([failed-experiments.md](failed-experiments.md#apss-hardware-watchdog)). Unexplored: the PM8950 PON watchdog, external monitoring |
| No hang detection in the kernel | `SOFTLOCKUP_DETECTOR` and `DETECT_HUNG_TASK` are not enabled, so a hang cannot even report itself | Needs a kernel rebuild |
| Cortex-A72 cores unusable | 4 of 6 cores in use | Open ([hardware.md](hardware.md#cortex-a72-cores)) |
| Kernel reboot path lands in S1 service mode | Never use the kernel's own reboot | Worked around with `xperia-reset`. Cause unknown |
| `poweroff` does not power off | It resets into recovery | By design |
| Sticky recovery override | After any recovery visit, cold power-on keeps booting recovery until `adb reboot` | S1 behaviour, documented |
| Crash guard landing never observed | An unplanned reset is expected to reach recovery, but this was never seen on a real crash | Open |
| Charge termination and recharge not validated | The mainline charging cycle (stop at 4.10 V, restart below about 4.00 V) is not fully tested | Open |
| Hardware JEITA state unknown after PMIC power loss | Charger temperature limits may not be active | The software watchdog does not rely on them |
| Charging cannot be stopped from userspace | No writable `power_supply` property; a failed reset leaves the watchdog with only an alarm | Open |
| Tailscale userspace mode exposes loopback services | Services bound to 127.0.0.1 are reachable from tailnet peers; sshd sees tailnet logins as 127.0.0.1 | Accepted for now. Fix with ACLs or kernel TUN |
| No hardware RNG | `qcom,prng` registers nothing | Harmless with the short command line (CRNG ready in 3 to 4 s). `qcom,trng` never tested on its own |
| Backlight boost limit bit | ILIM_OVERWRITE reads 0 after the WLED module is disabled | Check before turning the backlight on again |
| Wi-Fi stage B and C not done | No out-of-band wake interrupt (gpio45); UHS modes masked, 50 MHz | Works well enough as is |
| `cfg80211: failed to load regulatory.db` | Log noise | Harmless |
| Busybox applet links replaced | `/sbin/reboot`, `poweroff`, `halt` are scripts; a busybox upgrade may restore the links | Not checked |
| LED module not autoloaded | I2C devices appear before mdev is the hotplug helper | The `xperia-led` service loads it |
| DT changes not upstream | Every fix lives only in this repository | Not started |
| No source-level DT patch | Changes exist as a diff of decompiled DTS files | [device-tree.md](device-tree.md#in-source-form) has an untested transcription |
| WayVNC as tested sends sessions unencrypted | The phone's config listens on the LAN with `relax_encryption` and `allow_broken_crypto` | Kept as a record; a localhost and SSH tunnel config is recommended but untested ([security.md](security.md#wayvnc)) |
| Public stage2 differs from the tested one | The telnet fallback was removed; if sshd fails, stage2 now idles without remote access, and the first-boot procedure changed with it | Untested on the device ([security.md](security.md#stage2-telnet-fallback-removed-in-this-repository), [alpine.md](alpine.md#4-first-boot-and-packages)) |
| Desktop startup uses a fixed 3 s wait | `desktop-start` waits 3 seconds for sway, then gives up if the sockets are missing | Works on the phone; a slower start would fail |
| Desktop runtime directories accumulate | Each start creates a new `~/.runtime/desktop.*`; none are removed | Small; remove old ones by hand |
| No audio | No audio driver and no audio server | Out of scope |
| Claudito Shell launcher patch not included | The local icon change is described but not distributed | Waiting for licensing confirmation |
| Quickshell tied to Qt 6.11.1 | Every Qt update needs a Quickshell rebuild | The APKBUILD pins Qt |

## Rules that avoid known traps

- Keep the boot image command line at 236 characters or less.
- Never use the kernel's own reboot. Use `xperia-reset` (or the wrappers).
- Never add a watchdog node for `watchdog@b017000`, and never open `/dev/watchdog*`.
- After installing Alpine on userdata, never use TWRP's wipe, format or backup functions on
  Data, and never let Android boot again.
- Turn off SSH connection sharing when checking whether the phone is alive.
- Never write a hardware register you have not checked in the legacy device tree and in both
  the legacy and the mainline kernel sources.
