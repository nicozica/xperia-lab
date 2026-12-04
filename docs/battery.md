# Battery charging and the battery watchdog

A phone that runs 24/7 on a charger is a lithium battery under constant charge. This is the part
of the project to read most carefully.

## Limits

| Setting | Sony (legacy kernel) | Xperia Lab (mainline) |
|---|---|---|
| Float (full) voltage | 4.30 V | **4.10 V** |
| Fast charge current | 1850 mA | 1000 mA (`constant-charge-current-max-microamp`) |
| Termination current | 100 mA | 100 mA |
| JEITA temperatures | cold 5, cool 10, warm 45, hot 55 degC | not programmed by the mainline driver (see below) |

The cell is a Sony LIP1621ERPC (2620 mAh, 3.8 V nominal). No datasheet was found, so its
maximum charge voltage is unknown. 4.10 V was chosen as a conservative cap for permanent
charging. The values are set in the `simple-battery` node of the device tree, and the smbchg
driver programs the float voltage from it.

## Normal behaviour under mainline

- **Sign convention:** `current_now` is positive while charging and negative while discharging.
  Measured: -255 mA discharging at 3.951 V; +434, +179 and +163 mA while charging at 4.092 V,
  31 to 32 degC, capacity rising from 77 to 79 %.
- **BAT_OV after a recovery visit is normal.** The recovery runs Sony's charger driver, which
  charges to 4.30 V. Back on Alpine, the battery is above the 4.10 V cap, the PMIC sets its
  battery over-voltage flag and does not charge. Nothing is wrong. With USB connected, the system
  runs from USB and the battery stays near 4.30 V for a long time.
- The mainline driver enables auto-recharge with a 100 mV threshold, so charging restarts below
  about 4.00 V and stops at 4.10 V.
- Not yet validated: charge termination and the recharge cycle under mainline.

Early on, the voltage readings were wrong: the PM8950 VADC prescale for `vph_pwr` was 1/1
instead of 1/3, and the battery channels were missing. Rule followed by the project: no
unattended running until mainline could read the battery voltage and temperature correctly.

## Hardware JEITA

Read-only register checks under mainline (2026-11-28):

- The fuel gauge driver writes temperature thresholds at every probe: soft 10/40 degC, hard
  5/45 degC.
- The charger's JEITA hard limit is enabled (CHGR_CCMP_CFG bit 5 = 0), and soft-limit
  compensation is configured.

The mainline charger driver never writes those charger registers. Their values are either
one-time-programmed defaults or left over from Sony's kernel, and nobody knows what they are
after a complete PMIC power loss. **Do not rely on hardware JEITA.** The software watchdog is
designed to stand on its own.

## The battery watchdog

[rootfs/opt/xperia/battery-watch](../rootfs/opt/xperia/battery-watch), run by
[rootfs/etc/init.d/xperia-battery](../rootfs/etc/init.d/xperia-battery) under `supervise-daemon`
(restarted 5 s after any crash, without limit).

Every 30 seconds it reads the fuel gauge (`/sys/class/power_supply/qcom-battery`) and the
charger (`qcom-smbchg-usb`), logs one line to `/var/log/xperia-battery.log`, and sends the phone
to recovery through `/opt/xperia/to-recovery` when one of these holds for **two consecutive
readings**:

| Condition | Limit |
|---|---|
| Battery voltage too high | > 4.35 V |
| Battery temperature too high | > 45.0 degC |
| Charging while cold | < 10.0 degC and current > +50 mA |
| Voltage or temperature missing, not a number, or implausible | each sensor checked on its own |

Plausible ranges are 2.5 to 4.6 V, -20 to +80 degC and +-5 A; anything outside counts as a
missing value. If the current cannot be read while the battery is cold, the watchdog assumes
charging unless USB reports itself offline.

Why 4.35 V and not lower: the recovery charges to 4.30 V. A lower limit would bounce the phone
between Alpine and recovery forever.

If the reset fails, the watchdog does not exit. It logs CRITICAL to stdout, syslog and
`/dev/kmsg`, and retries every 10 seconds. After 60 identical readings (30 minutes) it warns that
the fuel gauge may be stuck, without tripping.

### Why the safe state is the recovery

The recovery runs Sony's legacy kernel with Sony's own charger and fuel gauge drivers, full JEITA
tables, thermal control and the 4.30 V float. As long as the reset works, that is a known-good
charging state.

### Remaining gaps

- No `power_supply` property is writable under mainline, so charging cannot be stopped from
  userspace. If the reset fails, the watchdog can only raise the alarm.
- A hung kernel stops the watchdog too. There is no working hardware watchdog to cover that
  case ([failed-experiments.md](failed-experiments.md#apss-hardware-watchdog)).

### Version 1 had a sign bug

The first watchdog assumed negative current meant charging. Under mainline the sign is the
opposite, so its cold-charging trip could never fire. It also validated voltage and temperature
as one concatenated string, accepted implausible values, called the reset with `exec` (so a failed
reset killed the watchdog) and ran without a supervisor. Version 2 fixes all of this.

### Tests (tested)

[tests/battery-watch/run-tests.sh](../tests/battery-watch/run-tests.sh) runs 28 simulated cases
against a fake sysfs tree, a fake `sleep` and a fake `to-recovery` that always fails (so every
trip also exercises the retry path):

```sh
tests/battery-watch/run-tests.sh "busybox sh"
tests/battery-watch/run-tests.sh dash
```

Both pass 28/28 (Debian busybox 1.37.0 and dash, rerun for this release). The suite has not
been run with Alpine's own busybox on the phone. The test hooks (`BAT`, `USB`, `TO_RECOVERY`,
`SLEEP` and others) are environment variables that the OpenRC service never sets.
