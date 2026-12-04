# Desktop

The phone has no working display under mainline, but it still runs a graphical desktop. Sway
renders into a virtual output in RAM, using the CPU only, and WayVNC streams that output over
the network. The session lives inside tmux, so it survives the SSH session that started it.

This page describes the configuration collected from the phone on 2026-12-04. The files are in
[desktop/](../desktop/). Except for one line noted below, they are exactly what runs on the phone.

## Architecture

```
 SSH login (regular user)
   desktop start
     -> tmux session "xperia-desktop" (detached, persistent)
          desktop-start
            -> dbus-run-session (private session bus)
                 sway  (wlroots: headless backend, pixman renderer)
                   output HEADLESS-1, 1280x720, no input devices, no Xwayland
                   foot terminal started by the sway config
                 quickshell  (Claudito Shell bar and launcher, Qt Quick software renderer)
                 wayvnc  (captures HEADLESS-1, max 15 fps, port 5900)
 VNC client on another machine  ->  wayvnc
```

| Layer | Package (version on the phone) | Role |
|---|---|---|
| Compositor | `sway` 1.12_rc3 with `wlroots0.20` 0.20.2 | Tiling Wayland compositor |
| Rendering | `pixman` 0.46.4 | CPU rasterizer used by wlroots (`WLR_RENDERER=pixman`) |
| Output | wlroots headless backend | Virtual output `HEADLESS-1` in memory (`WLR_BACKENDS=headless`) |
| Shell | `quickshell` 0.3.1 (built by the project, [quickshell.md](quickshell.md)) running Claudito Shell | Bar and application launcher |
| Remote access | `wayvnc` 0.10.0 with `neatvnc` 1.0.0 | VNC server for the headless output |
| Terminal | `foot` 1.27.0 | Started with the session, `$mod+Return` |
| Session | `tmux` 3.7c, `dbus` 1.16.2 | Persistence and session bus |

Packages present but not part of this session: `weston` 14 with its RDP backend and terminal,
`swaybar`, `swaybg`, `swaynag`, `sway-wallpapers`. There is no Xwayland package, and the sway config
says `xwayland disable`, so only native Wayland applications run.

## Why software rendering

The mainline device tree has no display or GPU nodes for suzu, and the MSM DRM driver is a
kernel module that is not installed ([hardware.md](hardware.md#display-and-backlight)). So:

- wlroots uses the headless backend and the pixman renderer (`WLR_BACKENDS=headless`,
  `WLR_RENDERER=pixman`). `WLR_LIBINPUT_NO_DEVICES=1` lets sway start with no keyboard or mouse;
  input arrives through VNC.
- Qt uses its Wayland platform plugin with the Qt Quick software renderer
  (`QT_QPA_PLATFORM=wayland`, `QT_QUICK_BACKEND=software`).
- WayVNC is limited to 15 frames per second (`-f 15`; the default is 30).

Mesa (26.1.6) is installed as a dependency of the applications. Which applications use Mesa's
software OpenGL at runtime was not checked.

## Session lifecycle

[desktop/bin/desktop](../desktop/bin/desktop) is the control script, installed as
`~/.local/bin/desktop`:

| Command | What it does |
|---|---|
| `desktop start` | Refuses if the tmux session exists or a `sway` process runs. Starts the system D-Bus service through `doas rc-service dbus start` if it is not running. Starts tmux session `xperia-desktop` detached, running `desktop-start` |
| `desktop stop` | Sends Ctrl-C to the tmux session |
| `desktop status` | Shows whether the session exists, the RSS of sway, wayvnc and quickshell, and `free -m` |
| `desktop logs` | Prints the last 100 lines of the tmux pane |

The only change for this repository: `desktop start` printed the phone's LAN address and VNC port;
it now prints `<phone-address>:5900`.

[desktop/bin/desktop-start](../desktop/bin/desktop-start) (`~/.local/bin/desktop-start`) runs
inside tmux:

1. Wraps everything in `dbus-run-session`, so the desktop gets its own session bus that ends with it.
2. Creates `XDG_RUNTIME_DIR` as a new private directory under `~/.runtime/` (mode 700). The phone
   runs no elogind or seatd that would provide `/run/user/<uid>`.
3. Exports the environment (see the next section) and starts sway with
   [desktop/sway/xperia.conf](../desktop/sway/xperia.conf).
4. Waits 3 seconds, then finds sway's IPC socket and the Wayland socket in the runtime directory and
   exports `SWAYSOCK` and `WAYLAND_DISPLAY`. If either is missing it exits with an error.
5. Starts Quickshell with the Claudito Shell configuration in the background.
6. Runs `wayvnc -v -f 15 -o HEADLESS-1` in the foreground.

On Ctrl-C (`desktop stop`) the `INT` trap exits the shell, and the `EXIT` trap kills sway and
Quickshell. WayVNC runs in the foreground of the tmux pane, so the same Ctrl-C reaches it.

Each start creates a new `~/.runtime/desktop.*` directory and the script never deletes old ones.
They are small, but they accumulate.

### Environment

| Variable | Value | Purpose |
|---|---|---|
| `XDG_CURRENT_DESKTOP` | `sway` | Desktop identification for applications and portals |
| `XDG_SESSION_TYPE` | `wayland` | |
| `WLR_BACKENDS` | `headless` | Virtual output, no DRM device |
| `WLR_LIBINPUT_NO_DEVICES` | `1` | Start without input devices |
| `WLR_RENDERER` | `pixman` | CPU rendering |
| `QT_QPA_PLATFORM` | `wayland` | Qt applications use Wayland |
| `QT_QUICK_BACKEND` | `software` | Qt Quick without OpenGL |
| `SAL_USE_VCLPLUGIN` | `gtk3` | LibreOffice uses its GTK 3 interface |
| `QS_ICON_THEME` | `Papirus-Dark` | Icon theme for Quickshell |

## Sway configuration

[desktop/sway/xperia.conf](../desktop/sway/xperia.conf), started with `sway -c` instead of the
default config path:

- `output HEADLESS-1 mode --custom 1280x720`, solid background `#151515`.
- Mod key is the Super key (`Mod4`). Font DejaVu Sans 10, 2-pixel borders, 8-pixel inner gaps.
- Focus and move with the arrow keys, layouts (tabbed, stacking, split), five workspaces,
  `$mod+Shift+r` reload, `$mod+Shift+e` exit.
- Application keys: `$mod+Return` foot, `$mod+b` Firefox (with `MOZ_ENABLE_WAYLAND=1`),
  `$mod+n` Thunar, `$mod+g` Geany.
- `exec foot` opens a terminal when the session starts.

The keyboard layout used for VNC input is set in WayVNC's config (`xkb_layout`), not in sway.

## Look: GTK, icons and fonts

[desktop/gtk-3.0/settings.ini](../desktop/gtk-3.0/settings.ini) and
[desktop/gtk-4.0/settings.ini](../desktop/gtk-4.0/settings.ini) (in `~/.config/`) are identical:
Adwaita theme with the dark variant preferred, Papirus-Dark icons, DejaVu Sans 10.

Installed icon themes: `papirus-icon-theme`, `adwaita-icon-theme`, `breeze-icons`,
`kde-default-icon-theme`, `hicolor-icon-theme`, plus Inkscape's own icon themes. Installed fonts:
`font-dejavu`, `adwaita-fonts` (sans and mono), `font-jetbrains-mono-nerd`, `ghostscript-fonts`.

## Claudito Shell

The bar and launcher come from **Claudito Shell**, a Quickshell configuration checked out on the
phone at `~/src/claudito-shell` (commit `f0fbdb1a4126a49c23dae638d49690faa3c1ae4f`). Quickshell
loads `.config/alpine-dotfiles/quickshell/sway-bar/shell.qml` from that checkout.

The phone carries one local change, in `modules/LauncherPopup.qml`: the `iconSource()` function
first checks a fixed table that maps six launcher entries (Firefox, Geany, foot, btop, htop and
Thunar) to PNG files under `/usr/share/icons/hicolor/`, and returns that file directly. Other
icons still go through the normal theme lookup. The table works around icons that the theme
lookup did not find.

Claudito Shell is developed by Linux en Casa at
<https://gitlab.com/linux-en-casa/claudito-shell>. Get it from there; this repository does not
redistribute any of its files. The local launcher change is described above but not included as a
patch until its licensing is confirmed.

## Remote access

WayVNC captures `HEADLESS-1` on port 5900. There are two configurations in
[desktop/wayvnc/](../desktop/wayvnc/):

| File | Status |
|---|---|
| [config.as-tested](../desktop/wayvnc/config.as-tested) | **What the phone ran (tested).** Listens on the phone's LAN address, shown as the placeholder `<PHONE_LAN_ADDRESS>`. Authentication on, plus the compatibility options `relax_encryption` and `allow_broken_crypto`, which allow legacy (DES) authentication **without encryption of the session**. Kept as a record only |
| [config.recommended](../desktop/wayvnc/config.recommended) | **Recommended for new installations (not tested on the phone).** Listens on 127.0.0.1 only, reached through an SSH tunnel, with RSA-AES authentication and no compatibility options |

The address and the credentials were deliberately left out when the configuration was collected.
Read [security.md](security.md#wayvnc) before you set up VNC. The VNC client used by the project
was not recorded.

## Installed desktop applications

From the phone's package list. "In the session config" means the sway config or the launcher
references the application. **Installation does not mean an application was tested on the phone.**
Nothing here records which applications were actually used, or how well they run with software
rendering on four A53 cores.

| Application | Package version | In the session config |
|---|---|---|
| Firefox | 160.0 | Yes (`$mod+b`, launcher icon) |
| foot (terminal) | 1.27.0 | Yes (autostart, `$mod+Return`, launcher icon) |
| Thunar (file manager) | 4.20.8 | Yes (`$mod+n`, launcher icon) |
| Geany (editor) | 2.1 | Yes (`$mod+g`, launcher icon) |
| btop, htop | 1.4.6, 3.5.3 | Launcher icons |
| Mousepad (text editor) | 0.7.0 | No |
| Ristretto (image viewer) | 0.14.0 | No |
| Evince (document viewer) | 48.4 | No |
| File Roller (archives) | 44.5 | No |
| Galculator | 2.1.4 | No |
| GIMP | 3.2.4 | No |
| Inkscape | 1.4.2 | No |
| Kdenlive (video editor) | 26.04.2 | No |
| LibreOffice Writer and Calc | 25.8.7.3 | No (`SAL_USE_VCLPLUGIN=gtk3` is set for it) |
| weston-terminal | 14.0.2 | No |

Terminal tools also installed: tmux, git, lazygit, micro, mc, ncdu, jq, tree, fastfetch, lsof,
and for fun cmatrix, nethack and bsd-games.

No audio server runs (only the PipeWire client libraries are installed), and the phone's audio
hardware is not supported, so applications have no sound.

## Reproducing it (reconstructed, untested on a fresh system)

The project's phone got this setup by hand. On top of the Alpine system from
[alpine.md](alpine.md), the steps implied by the configuration are:

1. As root: `apk add sway foot tmux dbus wayvnc` plus the fonts, icon themes and applications you
   want, and the Quickshell package ([quickshell.md](quickshell.md)).
2. A regular user with a doas rule that allows `rc-service dbus start` (or add `dbus` to a
   runlevel instead).
3. As that user: copy `desktop/sway/xperia.conf` to `~/.config/sway/`, the two scripts to
   `~/.local/bin/` (on `PATH`), the GTK files to `~/.config/gtk-3.0/` and `~/.config/gtk-4.0/`, and
   copy `desktop/wayvnc/config.recommended` to `~/.config/wayvnc/config` (mode 600), fill in the
   placeholders and create the RSA key as described in that file.
4. Install a Quickshell configuration and point the `quickshell -p` line in `desktop-start` at its
   `shell.qml`.
5. `desktop start`, open an SSH tunnel (`ssh -L 5900:localhost:5900 user@phone`) and connect a VNC
   client to `localhost:5900`. `desktop start` still prints `<phone-address>:5900`, which matches
   the tested LAN setup, not the tunnel.

Memory and CPU use of the running desktop were not recorded; `desktop status` shows them.
