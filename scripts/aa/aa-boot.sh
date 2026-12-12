#!/bin/sh
# Opt-in boot entry: waits for /rw_data, then does nothing without boot_aa.
set -u
AA=/rw_data/aa
LOG=$AA/boot.log
i=0
while [ ! -d "$AA" ] && [ "$i" -lt 60 ]; do
    i=$((i + 1))
    sleep 1
done
if [ ! -f "$AA/boot_aa" ]; then
    echo "$(date -u 2>/dev/null) no marker after ${i}s wait; inert" >> "$LOG" 2>/dev/null
    exit 0
fi
echo "$(date -u 2>/dev/null) marker present after ${i}s; starting aa-on --boot" >> "$LOG" 2>/dev/null
export AA_WATCHDOG_SECONDS=${AA_WATCHDOG_SECONDS:-0}
exec "$AA/bin/aa-on.sh" --boot
