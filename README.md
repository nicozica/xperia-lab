# Xperia Lab

I had an old Sony Xperia X (F5122, codename **suzu**) in a drawer and wanted to see whether it
could do something useful again. It now runs a mainline Linux kernel and Alpine Linux as a small
headless ARM64 server, with a remote desktop I reach over VNC. Android is gone; Sony's stock
bootloader is still there.

This is a documented hardware reuse experiment on one phone. It is not a distribution, not a
finished phone port, and nothing here is supported. The repository records what I did, what
worked, what failed, and enough detail for someone with the same phone to follow along or borrow
ideas. It contains no kernel images, boot images, firmware or device logs; you build or extract
those yourself.

> **Warning.** Following this erases Android and all user data. Mistakes with the bootloader, the
> TA partition or the battery settings can damage the phone permanently. Read
> [docs/boot-chain.md](docs/boot-chain.md) and [docs/battery.md](docs/battery.md) before you flash
> anything.

## What works

| Area | State |
|---|---|
| Linux 7.2.3 (msm8956-mainline) under the stock S1 bootloader | Works, flashed to the boot partition |
| Alpine Linux 3.24 on the internal eMMC, OpenRC, SSH (keys only) | Works |
| USB networking and Wi-Fi (BCM43455, Sony's firmware) | Works |
| Battery readings and a software battery watchdog | Works (watchdog: 28/28 simulated tests) |
| Reboot and reboot to recovery | Works through a custom reset path |
| Remote desktop: Sway (headless, CPU rendering), Quickshell, Claudito Shell, WayVNC | Works, over VNC only |
| Cortex-A72 cores, hardware watchdog | **Not usable** |
| Display, GPU, modem, audio, camera, Bluetooth, NFC | Not attempted |

Per-component details are in [docs/hardware.md](docs/hardware.md), and everything that is still
wrong is in [docs/known-issues.md](docs/known-issues.md).

## How it fits together

```
 Power on -> S1 bootloader -> mainline kernel + DTB (boot partition)
          -> initramfs: mount the old userdata partition, switch_root
          -> Alpine: OpenRC, sshd, Wi-Fi, battery watchdog

 Recovery: a TWRP-based rescue system in Sony's recovery slot (FOTAKernel)

 Desktop, started over SSH with "desktop start":
   tmux -> sway (virtual 1280x720 screen, pixman) + quickshell + wayvnc
```

The kernel's own reboot does not work on this firmware, so every reboot and safety trip goes
through a small script that sets the restart reason and drops PS_HOLD, like Sony's kernel does
([docs/recovery.md](docs/recovery.md)).

## Highlights

- Mainline Linux boots under Sony's unmodified bootloader, debugged without a serial console:
  kernel logs survived a warm reset in RAM and were read back from the recovery system.
- Three upstream device tree problems fixed for USB, with DTB changes only.
- A hidden bootloader command line limit was identified. The project uses a conservative
  limit of 236 characters.
- A battery watchdog that sends the phone to a recovery system with Sony's own charger driver
  whenever the battery leaves safe limits.
- Only two kernel builds were ever booted on the phone. Everything else was device tree,
  initramfs or command line work.

## Repository layout

| Path | What |
|---|---|
| [docs/](docs/) | Documentation |
| [kernel/](kernel/) | Kernel config fragment and the full production config |
| [dts/](dts/) | Device tree changes as a diff against upstream |
| [boot/](boot/) | Initramfs and boot image build scripts |
| [rootfs/](rootfs/) | Files installed on the Alpine root filesystem |
| [desktop/](desktop/) | Sway config, desktop scripts, GTK settings, WayVNC configs |
| [tools/](tools/), [tests/](tests/) | Host helpers and battery watchdog tests |
| [packaging/quickshell/](packaging/quickshell/) | APKBUILD for Quickshell on aarch64 |
| [research/](research/) | Bring-up tools: bare-metal stub, panic-dump init |

Suggested reading order: [hardware](docs/hardware.md), [boot chain](docs/boot-chain.md),
[kernel](docs/kernel.md), [device tree](docs/device-tree.md), [boot image](docs/boot-image.md),
[Alpine](docs/alpine.md), [networking](docs/networking.md), [battery](docs/battery.md),
[recovery](docs/recovery.md), [debugging](docs/debugging.md), [desktop](docs/desktop.md),
[Quickshell](docs/quickshell.md), [security](docs/security.md), then
[known issues](docs/known-issues.md), [failed experiments](docs/failed-experiments.md) and
[history](docs/history.md).

## Tested, untested, hypothesis

- **Tested** means it ran on the phone and was observed to work. It was not re-tested for this
  release.
- **Untested** marks anything written or changed for this repository. Notably: the generalized
  build scripts in `boot/` and `dts/` have not been run end to end (they use the same commands
  as the per-version scripts that built the tested images), the public `stage2` without its telnet
  fallback, and the recommended WayVNC configuration.
- **Hypothesis** is an explanation that fits what I saw but was never confirmed.

Security trade-offs, including what the phone originally ran, are in
[docs/security.md](docs/security.md).

## Credits and license

This builds on the msm8956-mainline kernel tree, postmarketOS, Alpine Linux, TWRP, Sony's Open
Devices kernel sources, Quickshell, Claudito Shell and many others ([CREDITS.md](CREDITS.md)).

Original Xperia Lab material is under the MIT license ([LICENSE](LICENSE)). Files derived from
the kernel and postmarketOS keep their own licenses; [LICENSING.md](LICENSING.md) lists which is
which.

I did the work on the phone with help from AI assistants: ChatGPT early on, and Claude Code for
most of the bring-up, the scripts and this documentation.
