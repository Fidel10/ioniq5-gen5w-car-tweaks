#!/bin/sh
# SPDX-FileCopyrightText: 2026 The SCOURGE Project contributors
# SPDX-License-Identifier: AGPL-3.0-only
# desc: TESTE AP 5 GHz ch149 (sobe ~30s, fica 5 min, volta sozinho a cliente)
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SRC="$HERE/ap-up-new.sh"
[ -f "$SRC" ] || SRC="$HERE/ap-up.sh"
[ -f "$SRC" ] || { echo "FALTA ap-up-new.sh na PEN"; exit 1; }
cp -f "$SRC" /rw_data/wifi/ap-up.sh || { echo "nao consegui copiar ap-up.sh"; exit 1; }
chmod 755 /rw_data/wifi/ap-up.sh
sed -i 's/^carplay_channel=.*/carplay_channel=149/' /rw_data/wifi/config.conf
sed -i 's/^carplay_band=.*/carplay_band=5/' /rw_data/wifi/config.conf

cat >/tmp/ap5g-run.sh <<'EOS'
#!/bin/bash
LOG=/rw_data/wifi/ap5g-test.log
exec >"$LOG" 2>&1
echo "=== ap5g $(date) ==="
# load channel 149 into the daemon
systemctl restart wifi-daemon.service
sleep 25
# start the AP
exec 3<>/dev/tcp/127.0.0.1/8090
printf 'POST /carplay/start HTTP/1.0\r\n\r\n' >&3
head -1 <&3
exec 3<&-
sleep 20
echo "=== iw info ==="; iw dev wlan0 info
echo "=== iw link ==="; iw dev wlan0 link
echo "=== ip ==="; ip -4 addr show wlan0 | grep inet
echo "=== ap log ==="; tail -35 /rw_data/wifi/ap.log
# keep the AP up for the phone test
sleep 240
# back to client
exec 3<>/dev/tcp/127.0.0.1/8090
printf 'POST /mode?value=client HTTP/1.0\r\n\r\n' >&3
head -1 <&3
exec 3<&-
sleep 25
systemctl restart wifi-daemon.service
echo "=== done $(date) ==="
EOS
chmod 755 /tmp/ap5g-run.sh
systemctl stop ap5g-test.service ap5g-test.timer 2>/dev/null
systemctl reset-failed ap5g-test.service ap5g-test.timer 2>/dev/null
systemd-run --unit=ap5g-test --on-active=2 /bin/bash /tmp/ap5g-run.sh
echo "AGENDADO: AP 5GHz ch149 sobe em ~30s; ao fim de 5 min volta a cliente."
echo "Telemovel: SSID IONIQ5-CarPlay / psk ioniq5ap."
