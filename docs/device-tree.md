# Device tree changes

All hardware enablement after the first boot was done in the device tree, on top of the
upstream suzu DTB built from msm8956-mainline v7.2.3-r0. No kernel source patches were used.

## Files

- [dts/upstream-to-production.diff](../dts/upstream-to-production.diff): the complete change set
  from the upstream DTB to the DTB that is flashed on the phone. It is a diff between two
  decompiled DTS files (dtc 1.7.2), so it uses raw phandle numbers instead of labels.
- [dts/make-dtb.sh](../dts/make-dtb.sh): decompiles your upstream DTB, applies the diff and
  compiles the result.

Checked for this release: applied to the decompiled upstream DTB, the diff reproduces the
production DTS exactly, except for the Wi-Fi MAC address (replaced by a placeholder) and one
comment. The script itself has not been run end to end.

Why a decompiled diff and not a source patch: the project iterated on flat decompiled DTS files,
one per boot image. A clean patch against the upstream `.dts`/`.dtsi` sources has not been
written yet. The section [In source form](#in-source-form) below is a starting point for that.

## The changes, in the order they were made

| Image | Change | Why |
|---|---|---|
| v05 | ramoops: `no-map`, `ecc-size = <0>` | The legacy kernel in recovery can then read mainline's crash log from RAM |
| v07 | ULPI PHY: `v1p8-supply = <&pm8950_l7>`, `v3p3-supply = <&pm8950_l13>` | Upstream gives these supplies to the wrong PHY node; without them USB never comes up |
| v08 | Fuel gauge disabled (temporarily) | It oopsed, and the oops stalled RPM bring-up, which blocked the PHY and the eMMC |
| v09 | `linux,extcon-usb-dummy` as VBUS source for the controller and PHY | suzu has micro-USB and no VBUS description; the controller never saw a cable |
| v12a | `simple-battery` node; charger (smbchg) enabled | Charging with a 4.10 V cap (see [battery.md](battery.md)) |
| v12b | PM8950 VADC `vph_pwr` and `vcoin` prescale 1/1 to 1/3 | Readings were three times too low |
| v12g | Fuel gauge enabled with `monitored-battery` and `power-supplies` (Xiaomi kenzo pattern) | Fixes the oops; battery V, I, T readable |
| v13w | Wi-Fi: SDC3 enabled, pin states, `mmc-pwrseq-simple`, PM8950 GPIO2 as 32 kHz clock, fixed 3.3 V supply, `brcm,bcm4329-fmac` node | Wi-Fi |
| v17 | PMI8950 WLED enabled with values equal to what S1 leaves in the registers | Lets Linux switch the backlight off |
| v18b | BLSP2 I2C2 enabled; `ams,as3668` LED controller at 0x42 | Notification LED |

### USB (v07, v09)

1. The loire dtsi puts `vdda1p8-supply`/`vdda3p3-supply` on the 28nm femto PHY (`usb_hs_phy`),
   but the controller uses the ULPI PHY (`usb_hs_phy_8916` inside the `ulpi` node), which has
   no supplies. The fix is `v1p8-supply = <&pm8950_l7>` and `v3p3-supply = <&pm8950_l13>` on
   the ULPI PHY, the same pattern as the Xiaomi kenzo and Longcheer l9360 device trees.
2. The PMI8950 fuel gauge oopsed (NULL pointer dereference in `pmi8994_fg_get_property`)
   because it had no charger supply. That the oops stalled the system workqueue and with it RPM
   bring-up is a hypothesis supported by disabling the node (v08).
3. A `linux,extcon-usb-dummy` node, referenced by `extcon` on both the controller and the
   ULPI PHY, provides the VBUS state.

### Wi-Fi (v13w)

Wired up from the legacy (Sony 4.9) device tree read from the running recovery kernel:

- SDC3 pins: gpio44 clock, gpio43 command, gpio39 to 42 data.
- WL_REG_ON is gpio48, driven by `mmc-pwrseq-simple` (`reset-gpios`, active low,
  50 ms post-power-on delay). Strongly supported, never checked against a schematic.
- PM8950 GPIO2 in `func1` provides the BCM43455 low-power clock (32.768 kHz).
  Hypothesis, supported by the firmware coming up.
- A fixed 3.3 V regulator for `vmmc-supply`. It controls nothing; it only gives the MMC core
  an OCR mask the SDIO card accepts (pattern from the Sony shinano mainline DT).
- Stage A settings: 4-bit bus, 50 MHz, UHS modes masked with `sdhci-caps-mask`, no
  out-of-band interrupt. Out-of-band host wake on gpio45 (stage B) and UHS (stage C) were not
  attempted.
- The NVRAM file contains Broadcom's placeholder MAC (00:90:4c:...). The real MAC lives in the
  TA partition, which this project never touches, so the DT sets a locally administered
  `local-mac-address`. Choose your own.

A pin control detail worth knowing: the legacy 4.9 kernel writes `qcom,drive-strength` to the
PMIC GPIO register as a raw value, while mainline translates the binding constants. To get the
same register value as legacy's `<1>`, mainline needs `<3>` (`PMIC_GPIO_STRENGTH_LOW`).
The observed MODE_CTL was 0x25 instead of the predicted 0x15. It is harmless; the input buffer
being left enabled is the likely reason (hypothesis).

### Backlight (v17)

`pmi8950_wled` (`leds@d800`) enabled with `qcom,num-strings = <3>`,
`qcom,current-limit-microamp = <20000>`, `qcom,current-boost-limit = <450>`,
`qcom,ovp-millivolt = <29500>`, `qcom,switching-freq = <800>`, `default-brightness = <0>`.
Each value maps to an exact qcom-wled table entry and equals the live S1 register value, so the
driver rewrites what is already there. The only register that changes is short-circuit
protection, which legacy also enables. `qcom,external-pfet` is deliberately left out: it would
write a secure TEST register.

### Notification LED (v18b)

`blsp2_i2c2` (`i2c@7af6000`) enabled, with an `ams,as3668` controller at 0x42 and three LEDs:
led@0 blue (max 120), led@1 red (max 50), led@2 green (max 80). The maximums are Sony's
current caps for suzu, in 100 uA steps.

## Things not to add

- **No watchdog node.** v18 also added a `sleep-clk` fixed clock (32764 Hz) and
  `watchdog@b017000` (`qcom,kpss-wdt`). The watchdog hangs the phone on a bite. See
  [failed-experiments.md](failed-experiments.md#apss-hardware-watchdog).
- **No `qcom,trng`** without testing: it was tried together with other changes in an image
  that hung for an unrelated reason (the command line), so it was never tested on its own. The
  production DT keeps `qcom,prng`.

## In source form

**Untested.** This is a transcription of the tested changes into upstream DTS syntax, to help
whoever writes a real patch. It has not been compiled. Labels are from the v7.2.3-r0 sources;
nodes without a label in upstream need one added or need a full path.

```dts
/* msm8956-sony-xperia-loire.dtsi, reserved-memory/ramoops@57f00000 */
	no-map;
	ecc-size = <0>;

/ {
	battery: battery {
		compatible = "simple-battery";
		charge-full-design-microamp-hours = <2620000>;
		constant-charge-current-max-microamp = <1000000>;
		charge-term-current-microamp = <100000>;
		voltage-min-design-microvolt = <3200000>;
		voltage-max-design-microvolt = <4100000>;	/* 24/7 server cap, Sony uses 4.30 V */
	};

	usb_extcon: extcon-usb-dummy {
		compatible = "linux,extcon-usb-dummy";
	};

	wlan_pwrseq: wlan-pwrseq {
		compatible = "mmc-pwrseq-simple";
		reset-gpios = <&tlmm 48 GPIO_ACTIVE_LOW>;
		post-power-on-delay-ms = <50>;
		pinctrl-names = "default";
		pinctrl-0 = <&wlan_en_default &wlan_sleep_clk_default>;
	};

	wlan_vbat: wlan-vbat-regulator {
		compatible = "regulator-fixed";
		regulator-name = "wlan-vbat";
		regulator-min-microvolt = <3300000>;
		regulator-max-microvolt = <3300000>;
		regulator-always-on;
	};
};

&otg {
	extcon = <&usb_extcon>, <0>;	/* decompiled: extcon = <&usb_extcon 0> */
};

&usb_hs_phy_8916 {
	v1p8-supply = <&pm8950_l7>;
	v3p3-supply = <&pm8950_l13>;
	extcon = <&usb_extcon>;
};

&pm8950_vadc {
	channel@5 { qcom,pre-scaling = <1 3>; };	/* vcoin */
	channel@7 { qcom,pre-scaling = <1 3>; };	/* vph_pwr */
};

&pmi8950_smbcharger {
	monitored-battery = <&battery>;
	status = "okay";
};

&pmi8950_fg {
	monitored-battery = <&battery>;
	power-supplies = <&pmi8950_smbcharger>;
	status = "okay";
};

&pmi8950_wled {
	qcom,num-strings = <3>;
	qcom,current-limit-microamp = <20000>;
	qcom,current-boost-limit = <450>;
	qcom,ovp-millivolt = <29500>;
	qcom,switching-freq = <800>;
	default-brightness = <0>;
	status = "okay";
};

&sdhc_3 {
	bus-width = <4>;
	non-removable;
	keep-power-in-suspend;
	max-frequency = <50000000>;
	sdhci-caps-mask = <0x7 0x0>;
	vmmc-supply = <&wlan_vbat>;
	vqmmc-supply = <&pm8950_l5>;
	mmc-pwrseq = <&wlan_pwrseq>;
	pinctrl-names = "default", "sleep";
	pinctrl-0 = <&sdc3_default>;
	pinctrl-1 = <&sdc3_sleep>;
	#address-cells = <1>;
	#size-cells = <0>;
	status = "okay";

	wifi@1 {
		compatible = "brcm,bcm4329-fmac";
		reg = <1>;
		local-mac-address = [02 00 00 00 00 10];	/* choose your own */
	};
};

&blsp2_i2c2 {
	status = "okay";

	led-controller@42 {
		compatible = "ams,as3668";
		reg = <0x42>;
		#address-cells = <1>;
		#size-cells = <0>;

		led@0 { reg = <0>; color = <LED_COLOR_ID_BLUE>;  function = LED_FUNCTION_STATUS; max-brightness = <120>; };
		led@1 { reg = <1>; color = <LED_COLOR_ID_RED>;   function = LED_FUNCTION_STATUS; max-brightness = <50>; };
		led@2 { reg = <2>; color = <LED_COLOR_ID_GREEN>; function = LED_FUNCTION_STATUS; max-brightness = <80>; };
	};
};

&tlmm {
	sdc3_default: sdc3-default-state {
		clk-pins  { pins = "gpio44"; function = "sdc3"; drive-strength = <16>; bias-disable; };
		cmd-pins  { pins = "gpio43"; function = "sdc3"; drive-strength = <10>; bias-pull-up; };
		data-pins { pins = "gpio39", "gpio40", "gpio41", "gpio42"; function = "sdc3"; drive-strength = <10>; bias-pull-up; };
	};
	sdc3_sleep: sdc3-sleep-state {
		clk-pins  { pins = "gpio44"; function = "sdc3"; drive-strength = <2>; bias-disable; };
		cmd-pins  { pins = "gpio43"; function = "sdc3"; drive-strength = <2>; bias-pull-up; };
		data-pins { pins = "gpio39", "gpio40", "gpio41", "gpio42"; function = "sdc3"; drive-strength = <2>; bias-pull-up; };
	};
	wlan_en_default: wlan-en-state {
		pins = "gpio48"; function = "gpio"; drive-strength = <2>; bias-disable;
	};
};

&pm8950_gpios {
	wlan_sleep_clk_default: wlan-sleep-clk-state {
		pins = "gpio2";
		function = "func1";
		output-high;
		bias-disable;
		power-source = <0>;
		qcom,drive-strength = <3>;	/* PMIC_GPIO_STRENGTH_LOW: same register value as legacy <1> */
	};
};
```

The color and function constants come from `dt-bindings/leds/common.h`; the decompiled DTB
has the raw values (blue 3, red 1, green 2, "status").

Upstreaming these fixes (ULPI supplies, extcon VBUS, VADC prescale, fuel gauge, Wi-Fi, WLED,
AS3668) has not been started.
