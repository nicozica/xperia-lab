# Project history

Times are local (UTC-3) unless noted.

| Date | Event |
|---|---|
| Before 2026-11-26 | First phase: stock backups, a TWRP-based rescue system with SSH in the recovery slot, kernel 7.2.3 builds, lk2nd, mainline images v01 to v04 (black screen, inconclusive), stub v01. `fastboot boot` of TWRP works; ramoops is shown to survive a reboot under the legacy kernel |
| 2026-11-26 | Review of the first phase: "black screen" and "no USB" are not signals; build a driver-independent signal first |
| 2026-11-27 | Desk research: the loire recovery reason is "oemF", not 0x77665502 |
| 2026-11-27 11:49 | Stub v02a resets the phone through PS_HOLD: S1 runs our code |
| 2026-11-27 12:20 | Mainline 7.2.3 boots (v05). Its log is read back from the recovery through ramoops |
| 2026-11-27 15:15 | USB networking (v09) after three DT fixes |
| 2026-11-27 ~15:20 | Decision: drop Android, use userdata for Alpine |
| 2026-11-27 15:30 | userdata formatted ext4, Alpine 3.24.4 unpacked |
| 2026-11-27 15:39 | **Alpine running on mainline under stock S1** (v11) |
| 2026-11-27 15:40 to 15:55 | apk, key-only SSH, telnet disabled |
| 2026-11-27 16:02 to 16:24 | Production kernel build (charger and Wi-Fi built in) |
| 2026-11-27 16:29 | Charger probes (v12a) |
| 2026-11-27 17:08 to 17:54 | v12b to v12e hang; the S1 command line limit is found |
| 2026-11-27 20:59 | Fuel gauge works (v12g) |
| 2026-11-27 21:07 | Wi-Fi works (v13w); static address added shortly after |
| 2026-11-27 21:48 | OpenRC as PID 1 (v15) |
| 2026-11-27 21:50 to 23:20 | Three failed reboot designs (v15, v15b, v15c) |
| 2026-11-27 ~23:40 | Decision: every exit goes through the proven reset sequence |
| 2026-11-28 11:06 | Reboot, reboot-recovery and power-off all work, filesystem clean (v15d) |
| 2026-11-28 ~11:28 | **Boot partition flashed** with v16 |
| 2026-11-28 11:33 to 11:54 | The sticky recovery override is explained |
| 2026-11-28 12:06 | Cortex-A72 tests fail; stay on four A53 cores |
| 2026-11-28 ~12:50 | v17 flashed: backlight off |
| 2026-11-28 afternoon | Admin user, doas, nginx, website deployment and Tailscale packages set up by hand; charging observed under Alpine |
| 2026-11-28 evening | APSS watchdog test hangs the phone; never enable it |
| 2026-11-28 19:20 | v18b flashed: notification LED |
| 2026-11-28 late | Battery watchdog v2 deployed; Tailscale in userspace mode; reboot check passes |
| 2026-12-01 to 12-02 | Quickshell 0.3.1 built and packaged for aarch64 |
| By 2026-12-04 | Remote desktop running: Sway, Quickshell with Claudito Shell, WayVNC |

## How the work was done

The phone's owner ran every action on the device. The early phase was done with help from
ChatGPT. From late November 2026 on, Claude Code did most of the research, image builds, scripts and
documentation. The website the phone serves is built separately.

Every device experiment was a RAM boot (`fastboot boot`) with a written hypothesis, the
expected observations and a recovery plan. Flashing the boot partition and formatting userdata
were separate decisions, made only after the RAM boot tests passed.
