#!/bin/sh
# SPDX-FileCopyrightText: 2026 The SCOURGE Project contributors
# SPDX-License-Identifier: AGPL-3.0-only
# desc: ver o resultado do ultimo teste de AP (5 GHz / 2.4 GHz)
for f in /rw_data/wifi/ap5g-test.log /rw_data/wifi/ap24g-test.log; do
    echo "=== $f ==="
    tail -70 "$f" 2>/dev/null
done
echo "=== /rw_data/wifi/ap.log ==="
tail -35 /rw_data/wifi/ap.log 2>/dev/null
echo "=== iw ==="
iw dev wlan0 info 2>/dev/null | head -8
ip -4 addr show wlan0 2>/dev/null | grep inet
