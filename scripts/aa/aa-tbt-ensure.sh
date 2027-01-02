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
    # EV model shim is lost on AppProjection restart (AP<->client); re-inject.
    if [ -n "$P" ] && [ -f "$AA/boot_ev" ] && [ -f "$AA/ev/ev_aa_model.so" ] \
       && [ -x "$AA/ev/ndg_inject" ] && [ -f /tmp/ev_aa_model.conf ] \
       && ! grep -q 'ev_aa_model.so' "/proc/$P/maps" 2>/dev/null; then
        "$AA/ev/ndg_inject" "$P" "$AA/ev/ev_aa_model.so" >> "$LOG" 2>&1
    fi
    if [ -f "$AA/boot_ev" ] && [ -x "$AA/bin/ev-soc-follow.sh" ] && [ -f /tmp/ev_aa_model.conf ]; then
        if [ ! -f "$AA/ev-soc.pid" ] || ! kill -0 "$(cat "$AA/ev-soc.pid" 2>/dev/null)" 2>/dev/null; then
            setsid "$AA/bin/ev-soc-follow.sh" </dev/null >/dev/null 2>&1 &
        fi
    fi
    if [ -x "$AA/bin/aa-tbt-follow" ] && ! pidof aa-tbt-follow >/dev/null 2>&1; then
        setsid "$AA/bin/aa-tbt-follow" /dev/ttyS1 </dev/null >> /tmp/aa_tbt_follow.log 2>&1 &
    fi
    sleep 3
done
