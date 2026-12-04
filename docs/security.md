# Security notes

This setup traded some security for recoverability while it was being built. This page explains
what the phone actually ran, what the risks are, and what this repository changes or recommends.

The bootloader is unlocked. Anyone with physical access and a USB cable can `fastboot boot` their
own image and read or change everything on the phone. Physical access already means full access.

## Rescue shells

### Initramfs rescue shell (unchanged, USB only)

[boot/initramfs/init](../boot/initramfs/init) is the tested production init. It falls back to a
rescue shell when:

- the command line contains `xperia.rescue=1`, or
- no partition named `userdata` is found, or
- mounting it fails, or
- the init target (`/sbin/init` or stage2) is missing on the root filesystem.

The last three can happen without anyone asking for them, for example after filesystem damage. The
rescue shell gives `usb0` the address 172.16.42.1/24 and starts busybox `telnetd -l /bin/sh`: a
root shell **without authentication**. telnetd listens on all interfaces, but the initramfs has no
Wi-Fi client, so only `usb0` has an address. In practice it is reachable from the computer at the
other end of the USB cable.

Risk: whoever is connected to the USB port gets root without a password. That person already has
physical access, which the unlocked bootloader turns into full access anyway. The file is kept
as tested because it is the only way into a phone whose root filesystem is broken. Do not extend
this shell to any other network interface.

### Stage2 telnet fallback (removed in this repository)

What the phone ran (stage2 v4, tested): when booted with `xperia.stage2=1`, or when `/sbin/init` was
missing, stage2 retried sshd for 180 seconds. If sshd still failed, it started the same
unauthenticated `telnetd -l /bin/sh` on all interfaces and then brought up Wi-Fi in the background.
In that situation a passwordless root shell could become reachable from the whole Wi-Fi network.
The fallback never triggered after SSH was set up.

What this repository ships: [rootfs/opt/xperia/stage2](../rootfs/opt/xperia/stage2) no longer
starts telnetd. If sshd cannot start, it logs an emergency message to the kernel log, leaves Wi-Fi
down and idles. To get in, force a restart into recovery, or `fastboot boot` an image with
`xperia.rescue=1` for the USB-only shell above. **This adjustment has not been tested on the
device.**

## WayVNC

### What the phone ran (tested)

[desktop/wayvnc/config.as-tested](../desktop/wayvnc/config.as-tested): WayVNC listened on the
phone's LAN address (written there as the placeholder `<PHONE_LAN_ADDRESS>`; the real address and
the credentials were left out on purpose) with:

```
enable_auth=true
relax_encryption=true
allow_broken_crypto=true
```

According to the WayVNC manual and README, `relax_encryption` stops WayVNC from requiring encryption
after authentication, and `allow_broken_crypto` allows insecure methods such as DES authentication,
"for legacy client compatibility on a trusted network". The README states that DES authentication
"provides **no encryption** of the VNC session".

Consequences: a client could log in with classic VNC password authentication, after which the
screen contents and every keystroke crossed the network in clear text. Classic VNC authentication
only uses the first 8 characters of the password and can be attacked offline from a captured
handshake. Everyone on the Wi-Fi network could reach the port, and so could every Tailscale peer
(next section).

This file is kept only as a record of the tested setup.

### Recommended for new installations (not tested on the phone)

[desktop/wayvnc/config.recommended](../desktop/wayvnc/config.recommended):

- `address=127.0.0.1`, so WayVNC is not reachable from the network directly. Connect through an
  SSH tunnel, which the WayVNC README calls "the best way to protect your VNC connection":
  ```sh
  ssh -L 5900:localhost:5900 user@phone
  # then connect the VNC client to localhost:5900
  ```
- Authentication stays on, with RSA-AES (encryption, trust on first use) instead of the legacy
  options. Your VNC client must support RSA-AES.
- Authentication matters even on localhost, because of Tailscale's userspace mode.

## Tailscale in userspace mode

In userspace networking mode, tailscaled delivers incoming tailnet connections to local services
through loopback. Every service that listens only on 127.0.0.1 (on this phone, nginx on
127.0.0.1:8080, and WayVNC if you follow the recommendation above) is reachable by every device on
the tailnet. sshd sees such logins as coming from 127.0.0.1. Use Tailscale ACLs to limit which
peers can reach the phone, or switch to kernel TUN mode (needs the `tun` module).

## Other points

- SSH accepts keys only; password and keyboard-interactive logins are refused ([alpine.md](alpine.md#5-ssh-tested)).
- `wpa_supplicant.conf` holds the derived Wi-Fi PSK, which is enough to join the network. Keep it
  mode 600 and never copy it into a repository. The same applies to the WayVNC config and its key.
- The desktop control script starts the system D-Bus service through `doas`. The doas rule is not
  part of this repository; limit it to that command.
- `devmem` access to physical memory is enabled (`CONFIG_DEVMEM=y`, without `IO_STRICT_DEVMEM`),
  because the reset path needs it. Any root process can write hardware registers.
