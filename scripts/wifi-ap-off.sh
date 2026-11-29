#!/bin/sh
# SPDX-FileCopyrightText: 2026 The SCOURGE Project contributors
# SPDX-License-Identifier: AGPL-3.0-only
# Stop the AP and return to client mode (saved SSID + static IP).
# Correr NO CARRO se o AP estiver ligado e o SSH tiver caido.
[ -n "$BASH_VERSION" ] || exec /bin/bash "$0" "$@"

exec 3<>/dev/tcp/127.0.0.1/8090 || { echo "wifi_daemon not reachable"; exit 1; }
printf 'POST /mode?value=client HTTP/1.0\r\nHost: 127.0.0.1\r\nContent-Length: 0\r\n\r\n' >&3
head -1 <&3
exec 3<&-

sleep 10
echo "--- link ---"
iw dev wlan0 link 2>/dev/null | head -6
ip -4 addr show wlan0 2>/dev/null | grep inet
