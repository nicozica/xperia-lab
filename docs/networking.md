# Networking

The phone has two links: USB (always available while the cable is plugged in) and Wi-Fi.
SSH listens on both. Since the Wi-Fi setup was finished, the project's phone usually runs on
Wi-Fi only, with no USB data connection (and so no fastboot).

## USB networking

The kernel's g_ether gadget (CDC ECM) is built in. The kernel command line gives it fixed MAC
addresses (`g_ether.dev_addr` for the phone, `g_ether.host_addr` for the host side), so the host
always sees the same interface.

| Side | Address |
|---|---|
| Phone, `usb0` | 172.16.42.1/24, configured in [rootfs/etc/network/interfaces](../rootfs/etc/network/interfaces) |
| Host | 172.16.42.2/24 |

On a NetworkManager host, create a profile once with
[tools/host-nm-profile.sh](../tools/host-nm-profile.sh), passing the `g_ether.host_addr` you
built into the image. Without NetworkManager, assign 172.16.42.2/24 to the `cdc_ether`
interface by hand.

The phone's default route over USB points to the host with metric 100, behind Wi-Fi.
When Wi-Fi is down and the phone needs the internet, share the host's connection with
[tools/host-usb-nat.sh](../tools/host-usb-nat.sh) (nftables masquerade, not persistent).

ifupdown-ng gives a static gateway metric 1 by default; the `metric 100` line in `interfaces`
is needed to keep USB behind Wi-Fi.

## Wi-Fi

Hardware and firmware setup is in [device-tree.md](device-tree.md#wi-fi-v13w) and
[boot-image.md](boot-image.md#the-wi-fi-firmware). With both in place, `wlan0` appears at boot.

Result on the project's phone: associated on 5 GHz (channel at 5745 MHz), about -40 dBm,
390 to 433 Mbit/s link rate. `cfg80211: failed to load regulatory.db` in the kernel log is
expected and harmless.

### Credentials (tested)

Run [tools/wifi-cred-setup.sh](../tools/wifi-cred-setup.sh) on the phone, as root, with a real
terminal (`ssh -t`). It asks for the SSID, lets `wpa_passphrase` read the passphrase with echo
off, drops the plaintext `#psk=` comment and writes `/etc/wpa_supplicant/wpa_supplicant.conf`
with mode 600. The passphrase never appears in a command line, shell history, pipe or file.

The first version of this script failed: `wpa_passphrase` 2.11 turns echo off itself and fails
with "tcgetattr: Not a tty" when its input is a pipe.

### Static address (tested logic)

DHCP on the project's network handed out an address that another device already used. The fix
was a static address outside the router's DHCP pool, with a duplicate address check before
using it. [rootfs/opt/xperia/wifi-up](../rootfs/opt/xperia/wifi-up):

1. waits up to 30 s for `wlan0`, starts `wpa_supplicant`, waits up to 30 s for association,
2. runs `arping -D` for the configured address and aborts if anything answers
   (it decides on the reply count, because `arping` exits 0 even when not associated),
3. assigns the address, adds a default route with metric 10, writes `/etc/resolv.conf`.

Set your address, gateway and DNS in [rootfs/etc/conf.d/xperia-wifi](../rootfs/etc/conf.d/xperia-wifi).
In the tested version these values were written into the script; moving them to the conf.d file
is the only change for this release.

`xperia-wifi` runs after `networking` but nothing depends on it, so a Wi-Fi failure never fails
`networking` or blocks SSH over USB. Its log is `/run/wifi-up.log`.

## Tailscale

Alpine's `tailscale` package (1.98.10) needs `/dev/net/tun`. `CONFIG_TUN` is a module in this
kernel and no modules for it are installed, so `tailscaled` failed at startup.

Instead of rebuilding the kernel, the project switched Tailscale to userspace networking:

```sh
# /etc/conf.d/tailscale
command_args="--tun=userspace-networking"
```

```sh
rc-update add tailscale default
rc-service tailscale start
tailscale up --accept-dns=false     # leaves /etc/resolv.conf alone
```

It survives reboots. tailscaled adds about 22 MiB of RAM use.

**Side effect, unresolved:** in userspace mode, incoming tailnet connections reach local
services through loopback. Every service bound only to 127.0.0.1 (for example a web server on
127.0.0.1:8080) is therefore reachable from all tailnet peers, and sshd logs tailnet logins as
coming from 127.0.0.1. Restrict access with Tailscale ACLs, or build `tun.ko` and use kernel
mode.

## SSH access tips

- Pin the phone's host key in a project-specific `known_hosts` file.
- Turn off SSH connection multiplexing (`-o ControlMaster=no -o ControlPath=none`) for any test
  that checks whether the phone is alive or whether a login is refused. A shared connection
  answers instantly even when the phone has hung. This produced two false results in the project.
