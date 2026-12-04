# Hardware and support status

## The phone

| Item | Value |
|---|---|
| Model | Sony Xperia X **F5122** (dual SIM), codename **suzu**, Sony "loire" platform |
| Device tree | Upstream `msm8956-sony-xperia-loire-suzu.dts`, compatible `sony,suzu-row` |
| SoC | Qualcomm MSM8956 (msm-id 266, rev 0x10001, board-id 8): 4x Cortex-A53 + 2x Cortex-A72 |
| PMICs | PM8950 (SPMI SID 0) and PMI8950 (SID 2: charger and fuel gauge; WLED on SID 3) |
| RAM | Two banks from S1: 0x20000000 + 0x60000000 and 0x80000000 + 0x60000000. Mainline reports `Memory: 2819904K/3145728K available` |
| eMMC | HS200 under mainline. userdata is mmcblk0p51, 52240384 KiB |
| Wi-Fi | Broadcom BCM43455c0 (chip 0x4345 rev 6) on SDIO (SDC3) |
| USB | micro-USB, ChipIdea controller at 0x078db000, ULPI PHY, peripheral mode only |
| Notification LED | AMS AS3668 on BLSP2 I2C, address 0x42 (not a PMIC LED) |
| Battery | Sony LIP1621ERPC, 2620 mAh, 3.8 V nominal Li-polymer. No public datasheet was found; the cell's maximum charge voltage is not known |
| Bootloader | Sony S1 `1299-4841_S1_Boot_MSM8956_LA1.0.1_O_168`, unlocked |
| Stock firmware used for reference | F5122 34.4.A.2.118 |

The project does not document how the bootloader was unlocked. Sony offered an official
unlock procedure for this model. Unlocking a Sony phone erases the DRM keys stored in the TA
partition, and that cannot be undone without a TA backup made before unlocking.

## Partition map

Verified from the recovery system on this phone. Check your own phone before writing
anything: by-name links, not partition numbers, are the reliable reference.

| Name | Device | Use in this project |
|---|---|---|
| TA | mmcblk0p1 | Never touched |
| aboot / abootbak | mmcblk0p20 / p21 | Never touched |
| boot | mmcblk0p22 | Mainline kernel + DTB + initramfs |
| cache | mmcblk0p24 | Unused |
| FOTAKernel | mmcblk0p42 | Recovery (TWRP-based) |
| userdata | mmcblk0p51 | Alpine root filesystem (ext4) |
| system | mmcblk0p52 | Unused |

## Support status under mainline

| Area | Status |
|---|---|
| CPUs | 4x A53 online. cpufreq-dt policy0 200 to 1401.6 MHz, schedutil governor, cluster voltages fixed in the DT |
| eMMC | Works (HS200) |
| USB gadget | Works: g_ether (CDC ECM) with fixed MAC addresses |
| Wi-Fi | Works: brcmfmac, 5 GHz, about -40 dBm and a 390 to 433 Mbit/s link rate next to the access point |
| Charger and fuel gauge | Work: smbchg + pmi8994_fg. Battery voltage, current and temperature readable |
| Backlight (PMI8950 WLED) | Driver works. Switched off at boot because there is no display |
| Notification LED (AS3668) | Works as a module. Set to a steady low green at boot |
| Hardware RNG | `qcom,prng` registers nothing ("TRNG support not detected"). The kernel CRNG is still ready 3 to 4 s after boot |
| Display, DRM | Not supported. No panel node in the DT. The desktop runs on a virtual output over VNC ([desktop.md](desktop.md)) |
| Cortex-A72 cores | Not usable (below) |
| APSS hardware watchdog | Not usable, never enable it (below) |
| Modem, audio, camera, NFC, Bluetooth, GPU | Not attempted |
| UART | Sony did not publish the pads for loire. Never used |

### Cortex-A72 cores

The shared msm8976 device tree describes four A72 cores, but the MSM8956 has two. The
production command line uses `maxcpus=4`, so only the A53 cluster starts.

- Booting with `maxcpus=6` hangs the phone early: no USB, no panic reset. The cause is not
  known. The A72 bring-up itself, or the clock and cpufreq code touching the A72 clock mux,
  are the suspects (hypothesis).
- Bringing a core online at runtime (`echo 1 > /sys/devices/system/cpu/cpu4/online`) does not
  hang. PSCI starts the core, and then the kernel refuses it:
  `CPU4: Detected conflict for capability 80 (Spectre-v2)`. A core affected by Spectre-v2
  cannot join late after an A53-only boot, so the A72s would have to come up at boot.
- Related observations: the A72 PLL runs at 1190.4 MHz with enable count 0, the A72 APCS mux at
  0xb011000 reports rate 0 ("Can't find parent with src 0"), and the firmware implements SMCCC
  v1.0 without ARCH_WORKAROUND_1.
- Ideas not tried: `maxcpus=6 cpufreq.off=1`; a DT parent list for the A72 mux; a fixed-rate
  A72 cluster.

### APSS hardware watchdog

Do not add a watchdog node for `watchdog@b017000` to a DTB you boot. On this firmware a
watchdog bite hangs the phone instead of resetting it, and only a forced power-off brings it
back. The counter also stops while CPU0 is power-collapsed, so the effective timeout on an idle
phone is minutes instead of seconds. Details in
[failed-experiments.md](failed-experiments.md#apss-hardware-watchdog).

### Display and backlight

The upstream loire device tree never enables the WLED backlight driver. The S1 bootloader leaves
its splash backlight at about 50 %, so without a driver the backlight stays on behind an
unpowered LCD panel. The production DT enables WLED with values equal to the registers S1 leaves
behind, and the `xperia-backlight-off` service switches it off at boot.

Before ever turning the backlight on again, check the boost current limit: the ILIM_OVERWRITE
bit (bit 7) reads 0 after the module is disabled. Why is not known.
