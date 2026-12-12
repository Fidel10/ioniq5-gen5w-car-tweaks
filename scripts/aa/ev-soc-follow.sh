#!/bin/sh
# Keep the EV shim's SoC in sync with the battery daemon (tabs: Battery).
# The shim's own /PhevInterface get_bat_state reply is not a usable 0-100
# value on this car, so feed it through the control FIFO instead.
set -u
AA=/rw_data/aa
PIDF=$AA/ev-soc.pid
LOG=$AA/ev_soc_follow.log
if [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF" 2>/dev/null)" 2>/dev/null; then
    exit 0
fi
echo $$ > "$PIDF"
trap 'rm -f "$PIDF"; exit 0' EXIT INT TERM
while :; do
    SOC=$(grep -o '"soc_pct":[0-9.]*' /rw_data/battery/status.json 2>/dev/null | head -1 | cut -d: -f2 | cut -d. -f1)
    if [ -n "$SOC" ] && [ -p /tmp/ev_aa_model.cmd ]; then
        timeout 2 sh -c "echo soc $SOC > /tmp/ev_aa_model.cmd" 2>/dev/null
        echo "$(date -u 2>/dev/null) soc=$SOC" >> "$LOG" 2>/dev/null
    fi
    sleep 30
done
