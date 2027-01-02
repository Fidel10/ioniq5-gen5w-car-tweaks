#!/bin/sh
# Ensure the AA TBT capture shim is injected in AppProjection and the Gen3
# HUD/cluster follower is running.  Started by aa-on.sh; stopped by aa-off.sh.
set -u
AA=/rw_data/aa
LOG=$AA/aa_tbt.log
PIDFILE=$AA/tbt-ensure.pid
echo $$ > "$PIDFILE" 2>/dev/null
while :; do
    P=$(pidof AppProjection 2>/dev/null | awk '{print $1}')
    if [ -n "$P" ] && [ -f "$AA/tbt/tbt_aa.so" ] && [ -x "$AA/ev/ndg_inject" ] \
       && ! grep -q 'tbt_aa.so' "/proc/$P/maps" 2>/dev/null; then
        "$AA/ev/ndg_inject" "$P" "$AA/tbt/tbt_aa.so" >> "$LOG" 2>&1
    fi
    if [ -x "$AA/bin/aa-tbt-follow" ] && ! pidof aa-tbt-follow >/dev/null 2>&1; then
        setsid "$AA/bin/aa-tbt-follow" /dev/ttyS1 </dev/null >> /tmp/aa_tbt_follow.log 2>&1 &
    fi
    sleep 3
done
