# Licensing

This repository does not have one license for everything. Material derived from other projects
keeps its original license. Nothing here grants rights to third-party software that is referenced
but not included.

## Files derived from other projects

| Path | Derived from | License |
|---|---|---|
| `dts/upstream-to-production.diff` | Linux kernel device tree sources: `msm8976.dtsi`, `msm8956.dtsi`, `msm8956-sony-xperia-loire.dtsi`, `msm8956-sony-xperia-loire-suzu.dts`, `pm8950.dtsi` (BSD-3-Clause, Copyright (c) 2016-2022 AngeloGioacchino Del Regno and contributors) and `pmi8950.dtsi` (GPL-2.0, Copyright (c) 2019 AngeloGioacchino Del Regno). Checked against the SPDX headers in the v7.2.3-r0 sources | Contains context lines from those files. Distribute under GPL-2.0, which is compatible with the BSD-3-Clause parts, and keep the notices in the file header |
| `docs/device-tree.md`, section "In source form" | Transcription of the same changes using upstream labels | Same as above |
| `kernel/config-7.2.3-msm8956-v2` | postmarketOS `config-postmarketos-qcom-msm8956.aarch64` (the pmaports repository's LICENSE file is GPL-3.0; the kernel package itself is declared GPL-2.0-only) processed by the Linux Kconfig system (GPL-2.0) | Under the terms of its sources. Not yours to relicense |
| `kernel/xperia-lab.config`, `kernel/as3668-module.config` | Lists of Linux Kconfig symbol settings | Very likely too small to carry copyright, but treat them like the full config to be safe |

## Third-party material that is NOT included

- Sony's Broadcom Wi-Fi firmware and NVRAM: proprietary. Extract them from your own phone.
- Sony stock firmware, boot and recovery images, and any part of Android.
- Kernel images, DTBs, boot images, kernel modules, initramfs archives and the Quickshell `.apk`:
  build them yourself. If you distribute binaries built from GPL or LGPL sources, the source
  obligations of those licenses apply to you.
- Quickshell (LGPL-3.0, per the LICENSE file in the v0.3.1 source; the repository also carries a
  GPL-3.0 text) and CLI11 (BSD-3-Clause, Copyright University of Cincinnati): only referenced.
  The APKBUILD packages Quickshell but contains none of its code.
- **Claudito Shell** by Linux en Casa (<https://gitlab.com/linux-en-casa/claudito-shell>; its
  repository declares GPL-3.0-or-later). None of its files are included. The project's local
  launcher change is described in [docs/desktop.md](docs/desktop.md#claudito-shell) but not
  distributed until its licensing is confirmed. If it is added later, it is a modification of
  GPL-3.0-or-later code and must be distributed under that license, not MIT.
- Sony Open Devices kernel sources and the legacy device tree: only referred to and described.

## Files under the MIT license

Everything below was written for Xperia Lab and contains no third-party code. It is released under
the MIT license in [LICENSE](LICENSE):

- All documentation: `README.md`, `CREDITS.md`, `LICENSING.md`, `docs/*.md` (except the "In source
  form" section of `docs/device-tree.md`), `rootfs/README.md`, `research/README.md`.
- `boot/`: `initramfs/init`, `initramfs/to-recovery`, `initramfs/initramfs.list` and the three build
  scripts.
- `dts/make-dtb.sh` (the script only; not the diff).
- `rootfs/`: all files.
- `desktop/`: `bin/desktop`, `bin/desktop-start`, both GTK `settings.ini` files,
  `wayvnc/config.as-tested`, `wayvnc/config.recommended` and `sway/xperia.conf`. The sway file was
  written for this project; some key bindings follow the conventions of sway's example
  configuration. Sway is also MIT-licensed, so if parts are
  considered derived, the same terms apply and the copyright notice from sway's LICENSE file should
  be kept with them.
- `tools/`, `tests/`, `research/stub/` (`stub-v02.S`, `xl-mkstub.py`, `build.sh`),
  `research/debug-init/init-panic-dump`.
- `packaging/quickshell/APKBUILD`.
- `.gitignore`.

The MIT license does **not** cover the files in "Files derived from other projects" above. In
particular, `dts/upstream-to-production.diff` and the "In source form" section of
`docs/device-tree.md` stay under the kernel's licenses, and the `kernel/` configs stay under the
terms of the postmarketOS and Linux sources they came from.
