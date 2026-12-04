#!/bin/sh
# Run on the HOST (Linux with nftables), not on the phone.
# Give the phone (172.16.42.0/24 on the USB cdc_ether link) internet access through
# the host's uplink interface. Not persistent: gone after the host reboots.
# Usage: ./host-usb-nat.sh <uplink-interface>      e.g. ./host-usb-nat.sh wlan0
# Undo: sudo nft delete table ip xperia; sudo sysctl -w net.ipv4.ip_forward=0
set -eu
UPLINK=${1:?usage: $0 <uplink-interface>}
sudo sysctl -w net.ipv4.ip_forward=1
sudo nft add table ip xperia
sudo nft 'add chain ip xperia post { type nat hook postrouting priority srcnat; policy accept; }'
sudo nft add rule ip xperia post ip saddr 172.16.42.0/24 oifname "$UPLINK" masquerade
sudo nft list table ip xperia
