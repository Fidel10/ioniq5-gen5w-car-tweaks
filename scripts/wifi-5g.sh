#!/bin/sh
# SPDX-FileCopyrightText: 2026 The SCOURGE Project contributors
# SPDX-License-Identifier: AGPL-3.0-only
# Join a 5 GHz SSID from the car and apply its static profile.
# Correr NO CARRO: Tweaks -> Scripts -> Refresh (ficheiro no PEN/store) ou
# copiar para /media/usb/<x>/store/.
#
# Edita os valores abaixo (ou passa-os no ambiente: SSID=... PSK=...).
# O endpoint /client/join grava ssid/psk/static_ip/gw/mask; o import por
# wifi.txt NAO aceita static_ip (ver docs/01-wifi.md).
#
# A rede tem de estar na mesma VLAN/subnet do IP indicado. O carro nao tem
# cliente DHCP: um IP da sub-rede errada da "ligado sem IP".
[ -n "$BASH_VERSION" ] || exec /bin/bash "$0" "$@"

SSID="${SSID:-<YOUR_5G_SSID>}"
PSK="${PSK:-<YOUR_PSK>}"
IP="${IP:-192.168.2.228}"
GW="${GW:-192.168.2.1}"
MASK="${MASK:-255.255.255.0}"

urlenc() { printf '%s' "$1" | sed 's/ /%20/g; s/&/%26/g; s/+/%2B/g; s/#/%23/g'; }

Q="ssid=$(urlenc "$SSID")&psk=$(urlenc "$PSK")&ip=$IP&gw=$GW&mask=$MASK"

exec 3<>/dev/tcp/127.0.0.1/8090 || { echo "wifi_daemon not reachable"; exit 1; }
printf 'POST /client/join?%s HTTP/1.0\r\nHost: 127.0.0.1\r\nContent-Length: 0\r\n\r\n' "$Q" >&3
head -1 <&3
exec 3<&-

sleep 10
echo "--- link ---"
iw dev wlan0 link 2>/dev/null | head -6
ip -4 addr show wlan0 2>/dev/null | grep inet
echo "--- config ---"
grep -E '^(ssid|static_ip|static_gw)=' /rw_data/wifi/config.conf 2>/dev/null
