#!/bin/sh
# SPDX-FileCopyrightText: 2026 The SCOURGE Project contributors
# SPDX-License-Identifier: AGPL-3.0-only
# Stop the AP started by ap-up.sh and leave wlan0 ready for the client.
DIR=/rw_data/wifi
LOG=$DIR/ap.log
BB=$DIR/bin/busybox
echo "=== ap-down $(date)" >>"$LOG"

[ -f "$DIR/ap-udhcpd.pid" ] && kill "$(cat "$DIR/ap-udhcpd.pid")" 2>/dev/null
[ -f "$DIR/ap-wpa.pid" ] && kill "$(cat "$DIR/ap-wpa.pid")" 2>/dev/null
"$BB" pkill -f 'udhcpd .*ap-udhcpd.conf' >/dev/null 2>&1
"$BB" pkill -f 'wpa_supplicant.*ap-wpa.conf' >/dev/null 2>&1
sleep 1
ip addr flush dev wlan0 >/dev/null 2>&1
ip link set wlan0 down >/dev/null 2>&1
ip link set wlan0 up >/dev/null 2>&1
exit 0
