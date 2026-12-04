# Kernel

## Source

| Item | Value |
|---|---|
| Tree | https://codeberg.org/msm8956-mainline/linux, tag **v7.2.3-r0** (Linux 7.2.3) |
| Obtained as | The postmarketOS source tarball `linux-postmarketos-qcom-msm8956-v7.2.3-r0.tar.gz`, sha256 `93d852ccd991fffcb3e003e01523c333c6538509e1cd17ea5740c22d5e19b91b` |
| Packaging reference | postmarketOS pmaports, `device/testing/linux-postmarketos-qcom-msm8956`, commit `fa1fa51199216b4aaba3480588e90fec7c535cb8` |
| Baseline config | `config-postmarketos-qcom-msm8956.aarch64` from that pmaports commit |
| Toolchain | Debian clang/LLD 19.1.7 (`LLVM=1`), host Debian 13 |
| Release string | `7.2.3-msm8956-v2` |

The suzu device tree was merged upstream by AngeloGioacchino Del Regno, with Konrad Dybcio and
Marijn Suijten, originally to boot to a UART console.

## Configuration

Start from the postmarketOS config and apply [kernel/xperia-lab.config](../kernel/xperia-lab.config).
The fragment lists exactly the symbols that differ between the pmOS baseline and the production
kernel; the only other differences are compiler-version symbols that `olddefconfig` sets on its
own.

The complete production config is [kernel/config-7.2.3-msm8956-v2](../kernel/config-7.2.3-msm8956-v2)
(sha256 `40cd2be31afede328cbea9b0faa5aca29f34292191f6f8704f87edcadb23e5ae`).

What the fragment does:

- **USB Ethernet gadget built in** (`USB_ETH=y` and its function drivers). The first
  network link to the phone, before Wi-Fi existed.
- **PMI8950 charger built in** (`CHARGER_QCOM_SMBCHG=y`, `QCOM_PMIC_SEC_WRITE=y`).
- **Wi-Fi built in**: `CFG80211`, `RFKILL`, `BRCMUTIL`, `BRCMFMAC`, `BRCMFMAC_SDIO`,
  `BRCMFMAC_PROTO_BCDC`. Because brcmfmac is built in and requests firmware before the root
  filesystem is mounted, the firmware has to be in the initramfs.

Everything is built in because the phone ran for a long time without any `/lib/modules`.
The baseline already enables `BATTERY_PMI8994_FG`, `QCOM_SPMI_VADC`, `EXTCON_USB_DUMMY`,
`PSTORE`, `PSTORE_RAM`, `DEVMEM`, `STRICT_DEVMEM`, `BACKLIGHT_QCOM_WLED`, `QCOM_WDT` and others
the project relies on. `TUN`, `WIREGUARD`, `USB_CONFIGFS` and `DRM_MSM` stay modules (there
are 526 `=m` lines) and are not installed on the phone.

Known gap: the config has no `SOFTLOCKUP_DETECTOR` or `DETECT_HUNG_TASK`, so a hang cannot
report itself.

## Building (tested)

```sh
tar xf linux-postmarketos-qcom-msm8956-v7.2.3-r0.tar.gz    # unpacks to linux/ (rename as you like)
mkdir kernel-build
cp config-postmarketos-qcom-msm8956.aarch64 kernel-build/.config
# merge kernel/xperia-lab.config, for example with scripts/kconfig/merge_config.sh,
# or start directly from kernel/config-7.2.3-msm8956-v2
make -C linux O=../kernel-build ARCH=arm64 LLVM=1 olddefconfig
make -C linux O=../kernel-build ARCH=arm64 LLVM=1 -j4 Image.gz dtbs
```

The production build ran `make -C kernel-src O=../kernel-build-v2 ARCH=arm64 LLVM=1 -j4 Image.gz dtbs`
and took about 23 minutes on the project's laptop. The config steps above are the documented
equivalent; the exact merge commands were not recorded.

Outputs you need:

- `arch/arm64/boot/Image.gz`
- `arch/arm64/boot/dts/qcom/msm8956-sony-xperia-loire-suzu.dtb` (the upstream DTB, input to
  [dts/make-dtb.sh](../dts/make-dtb.sh))
- `usr/gen_init_cpio` (used by [boot/make-initramfs.sh](../boot/make-initramfs.sh))

Check the image header after building: `image_size` must stay below 29.5 MiB (see
[boot-chain.md](boot-chain.md#boot-image-format)). The production Image has text_offset 0 and
image_size 0x1b50000.

## Building one module later (tested)

The AS3668 LED driver was added after the kernel was flashed. Instead of rebuilding the kernel,
the project copied the production build directory, enabled only
`CONFIG_LEDS_OSRAM_AMS_AS3668=m` ([kernel/as3668-module.config](../kernel/as3668-module.config))
and built only that module. The copy keeps the build's module signing key, so the module loads
into the running kernel without tainting it. Result: `leds-as3668.ko` with vermagic
`7.2.3-msm8956-v2 SMP preempt mod_unload aarch64`, signed with sha512.

The exact make invocation was not recorded. A single-target build looks like this:

```sh
cp -a kernel-build kernel-build-mod
# add CONFIG_LEDS_OSRAM_AMS_AS3668=m to kernel-build-mod/.config, then:
make -C linux O=../kernel-build-mod ARCH=arm64 LLVM=1 olddefconfig
make -C linux O=../kernel-build-mod ARCH=arm64 LLVM=1 drivers/leds/leds-as3668.ko
```

On the phone it needs `/lib/modules/7.2.3-msm8956-v2/` with the module plus `modules.builtin`
and `modules.builtin.modinfo` copied from the kernel build. Without those two files busybox
`depmod` fails. Then run `depmod 7.2.3-msm8956-v2`.

The module does not load automatically at boot: the I2C device appears before mdev is the
hotplug helper, and `mdev -s` only scans character and block devices. The `xperia-led` service
loads it.
