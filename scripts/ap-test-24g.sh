#!/bin/sh
# SPDX-FileCopyrightText: 2026 The SCOURGE Project contributors
# SPDX-License-Identifier: AGPL-3.0-only
# desc: TESTE AP 2.4 GHz ch6 (sobe ~30s, fica 5 min, volta sozinho a cliente)
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SRC="$HERE/ap-up-new.sh"
[ -f "$SRC" ] || SRC="$HERE/ap-up.sh"
[ -f "$SRC" ] || { echo "FALTA ap-up-new.sh na PEN"; exit 1; }
cp -f "$SRC" /rw_data/wifi/ap-up.sh || { echo "nao consegui copiar ap-up.sh"; exit 1; }
chmod 755 /rw_data/wifi/ap-up.sh
sed -i 's/^carplay_channel=.*/carplay_channel=6/' /rw_data/wifi/config.conf
sed -i 's/^carplay_band=.*/carplay_band=2.4/' /rw_data/wifi/config.conf

cat >/tmp/ap24g-run.sh <<'EOS'
#!/bin/bash
LOG=/rw_data/wifi/ap24g-test.log
exec >"$LOG" 2>&1
echo "=== ap24g $(date) ==="
systemctl restart wifi-daemon.service
sleep 25
exec 3<>/dev/tcp/127.0.0.1/8090
printf 'POST /carplay/start HTTP/1.0\r\n\r\n' >&3
head -1 <&3
exec 3<&-
sleep 20
echo "=== iw info ==="; iw dev wlan0 info
echo "=== iw link ==="; iw dev wlan0 link
echo "=== ip ==="; ip -4 addr show wlan0 | grep inet
echo "=== ap log ==="; tail -35 /rw_data/wifi/ap.log
sleep 240
exec 3<>/dev/tcp/127.0.0.1/8090
printf 'POST /mode?value=client HTTP/1.0\r\n\r\n' >&3
head -1 <&3
exec 3<&-
sleep 25
systemctl restart wifi-daemon.service
echo "=== done $(date) ==="
EOS
chmod 755 /tmp/ap24g-run.sh
systemctl stop ap24g-test.service ap24g-test.timer 2>/dev/null
systemctl reset-failed ap24g-test.service ap24g-test.timer 2>/dev/null
systemd-run --unit=ap24g-test --on-active=2 /bin/bash /tmp/ap24g-run.sh
echo "AGENDADO: AP 2.4GHz ch6 sobe em ~30s; ao fim de 5 min volta a cliente."
echo "Telemovel: SSID IONIQ5-CarPlay / psk ioniq5ap."
