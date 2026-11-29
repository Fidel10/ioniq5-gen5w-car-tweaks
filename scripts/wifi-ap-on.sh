#!/bin/sh
# SPDX-FileCopyrightText: 2026 The SCOURGE Project contributors
# SPDX-License-Identifier: AGPL-3.0-only
# Start the 5 GHz AP (ConnMan tether via the WiFi daemon).
# ATENCAO: ligar o AP desliga o WiFi cliente -> perde-se o SSH.
# Para voltar: wifi-ap-off.sh (ou o botao "Desligar AP" na pagina WiFi).
[ -n "$BASH_VERSION" ] || exec /bin/bash "$0" "$@"

exec 3<>/dev/tcp/127.0.0.1/8090 || { echo "wifi_daemon not reachable"; exit 1; }
printf 'POST /carplay/start HTTP/1.0\r\nHost: 127.0.0.1\r\nContent-Length: 0\r\n\r\n' >&3
head -1 <&3
exec 3<&-

sleep 10
echo "--- ap ---"
iw dev wlan0 info 2>/dev/null | grep -E 'ssid|type|channel'
grep -E '^(carplay_ssid|carplay_band|carplay_channel)=' /rw_data/wifi/config.conf 2>/dev/null
