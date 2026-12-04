#!/bin/sh
# Run once on the HOST (NetworkManager). Creates a persistent profile for the phone's USB gadget link.
# The host-side MAC is fixed by g_ether.host_addr on the kernel command line, so the profile
# matches the same interface on every boot.
# Usage: ./host-nm-profile.sh <g_ether.host_addr>        e.g. ./host-nm-profile.sh 02:00:00:00:00:02
# Undo: nmcli connection delete xperia-usb
set -eu
HOST_MAC=${1:?usage: $0 <g_ether.host_addr MAC>}
nmcli connection add type ethernet con-name xperia-usb \
    802-3-ethernet.mac-address "$HOST_MAC" \
    ipv4.method manual ipv4.addresses 172.16.42.2/24 ipv4.never-default yes \
    ipv6.method disabled connection.autoconnect yes
nmcli connection show xperia-usb | grep -E 'connection.id|mac-address|ipv4.method|ipv4.addresses|autoconnect:'
