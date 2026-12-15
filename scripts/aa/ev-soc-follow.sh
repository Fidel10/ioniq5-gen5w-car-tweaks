#!/bin/sh
# Keep the EV shim's SoC in sync with the battery daemon (tabs: Battery).
# The shim's own /PhevInterface get_bat_state reply is not a usable 0-100
# value on this car, so feed it through the control FIFO instead.
set -u
AA=/rw_data/aa
PIDF=$AA/ev-soc.pid
LOG=$AA/ev_soc_follow.log
STATUS=/rw_data/battery/status.json
if [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF" 2>/dev/null)" 2>/dev/null; then
    exit 0
fi
echo $$ > "$PIDF"
trap 'rm -f "$PIDF"; exit 0' EXIT INT TERM
while :; do
    SOC=$(sed -n 's/.*"soc_pct"[[:space:]]*:[[:space:]]*\([0-9][0-9.]*\).*/\1/p' "$STATUS" 2>/dev/null | head -1 | cut -d. -f1)
    VALID=$(grep -o '"soc_valid":true' "$STATUS" 2>/dev/null | head -1)
    if [ -n "$SOC" ] && [ -n "$VALID" ] && [ "$SOC" -gt 0 ] && [ -p /tmp/ev_aa_model.cmd ]; then
        printf 'soc %s\n' "$SOC" > /tmp/ev_aa_model.cmd 2>/dev/null || true
        echo "$(date -u 2>/dev/null) soc=$SOC" >> "$LOG" 2>/dev/null
    fi
    sleep 30
done
