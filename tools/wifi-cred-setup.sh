#!/bin/sh
# Create /etc/wpa_supplicant/wpa_supplicant.conf ON THE PHONE (Alpine, as root).
# v2: wpa_passphrase 2.11 disables echo itself (tcgetattr) and fails when its
# stdin is a pipe, so it now reads the passphrase straight from the terminal.
# Only its stdout is filtered (plaintext "#psk=" line dropped). The SSID is typed
# at a prompt; the passphrase never appears in argv, history, a pipe or a file.
# Only the derived WPA-PSK is stored, not the plaintext passphrase. The PSK is still a
# secret (it is enough to join the network): file mode 600, owner root.
# Run with a real tty:  ssh -o ControlMaster=no -o ControlPath=none -t root@<phone> sh /root/wifi-cred-setup.sh
# Undo: rm /etc/wpa_supplicant/wpa_supplicant.conf
set -eu
set -o pipefail
CONF=/etc/wpa_supplicant/wpa_supplicant.conf
command -v wpa_passphrase >/dev/null || { echo "install first: apk add wpa_supplicant"; exit 1; }
[ -e "$CONF" ] && { echo "$CONF exists; not overwriting (remove it first)"; exit 1; }
[ -t 0 ] || { echo "stdin is not a terminal; run with: ssh -t ..."; exit 1; }

umask 077
mkdir -p /etc/wpa_supplicant
# Leftovers of v1 (header lines only, no secrets).
rm -f /etc/wpa_supplicant/.conf.*

printf 'SSID: '
IFS= read -r SSID
[ -n "$SSID" ] || { echo "empty SSID"; exit 1; }

TMP=$(mktemp /etc/wpa_supplicant/.conf.XXXXXX)
trap 'rm -f "$TMP"' EXIT INT TERM
{
    echo 'ctrl_interface=/run/wpa_supplicant'
    echo 'update_config=0'
    echo
} > "$TMP"

echo "Passphrase (8..63 chars; wpa_passphrase reads it with echo off):"
wpa_passphrase "$SSID" | grep -v '^[[:space:]]*#psk=' >> "$TMP"

grep -q '^[[:space:]]*psk=[0-9a-f]\{64\}$' "$TMP" || { echo "wpa_passphrase failed (no psk hash)"; exit 1; }
chmod 600 "$TMP"
mv "$TMP" "$CONF"
trap - EXIT INT TERM
echo "wrote $CONF ($(wc -l < "$CONF") lines, mode $(stat -c %a "$CONF")); plaintext passphrase not stored"
