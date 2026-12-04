# Credits

Xperia Lab would not exist without these projects and the people behind them.

## Software the phone runs or that built it

| Project | Used for | Link |
|---|---|---|
| Linux kernel | The kernel | https://kernel.org/ |
| msm8956-mainline | Linux 7.2.3 tree for MSM8956/MSM8976, including the suzu device tree | https://codeberg.org/msm8956-mainline/linux |
| postmarketOS (pmaports) | Kernel package, source tarball and baseline kernel config | https://gitlab.postmarketos.org/postmarketOS/pmaports |
| Alpine Linux | Root filesystem, apk, OpenRC packaging | https://alpinelinux.org/ |
| OpenRC | Init and service management | https://github.com/OpenRC/openrc |
| BusyBox | Initramfs tools, `devmem`, init | https://busybox.net/ |
| Debian | Static busybox package, host system, clang/LLD toolchain | https://www.debian.org/ |
| LLVM / Clang | Kernel compiler | https://llvm.org/ |
| Android `mkbootimg` | Boot image packing | https://android.googlesource.com/platform/system/tools/mkbootimg |
| Device Tree Compiler (dtc) | DTB compile and decompile | https://git.kernel.org/pub/scm/utils/dtc/dtc.git |
| TWRP | Base of the recovery system; reference boot image layout | https://twrp.me/ |
| OpenSSH | Remote access | https://www.openssh.com/ |
| wpa_supplicant, iw | Wi-Fi | https://w1.fi/wpa_supplicant/ |
| Tailscale | Remote access over a tailnet | https://tailscale.com/ |
| Quickshell | QML desktop shell toolkit, packaged for aarch64 | https://quickshell.org/ |
| CLI11 | Build dependency of Quickshell | https://github.com/CLIUtils/CLI11 |
| Dropbear SSH | SSH in the recovery system | https://matt.ucc.asn.au/dropbear/dropbear.html |
| Sway and wlroots | Wayland compositor for the remote desktop | https://swaywm.org/, https://gitlab.freedesktop.org/wlroots/wlroots |
| Pixman | CPU rendering for wlroots | https://pixman.org/ |
| WayVNC and Neat VNC | VNC server for the headless output | https://github.com/any1/wayvnc |
| foot | Terminal | https://codeberg.org/dnkl/foot |
| tmux | Persistent desktop session | https://github.com/tmux/tmux |
| Papirus icon theme | Desktop icons | https://github.com/PapirusDevelopmentTeam/papirus-icon-theme |
| Podman, QEMU | arm64 build container on an amd64 host | https://podman.io/, https://www.qemu.org/ |
| Claudito Shell, by Linux en Casa | Quickshell bar and launcher configuration used on the phone | https://gitlab.com/linux-en-casa/claudito-shell |

## References

| Source | Used for |
|---|---|
| Sony Open Devices kernel (sonyxperiadev/kernel), 4.9 and 4.14 loire branches | Reset path (`msm-poweroff.c`, the "oemF" reason), pstore, PMIC pin control, charger, WLED, AS3668 and watchdog details |
| Xiaomi kenzo (MSM8956) and Longcheer l9360 (MSM8976) mainline device trees | Patterns for the USB PHY supplies, extcon and the fuel gauge |
| Sony shinano mainline device tree | Pattern for the Wi-Fi supply description |
| lk2nd (msm8916-mainline) | Tried as a secondary bootloader early on |
| SoMainline | Background on Sony mainlining |

## Upstream authors

The suzu and loire device trees and the MSM8976 SoC support in Linux are the work of
AngeloGioacchino Del Regno, with Konrad Dybcio and Marijn Suijten among the contributors.
Xperia Lab only adds to their work.

## Project

Xperia Lab was carried out by the phone's owner. ChatGPT assisted in the early phase. Claude Code
by Anthropic did most of the later research, builds, scripts and documentation, including this
repository.
