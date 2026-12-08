#!/bin/sh
# USB payload for the opt-in AA test control. Copy to the root of the stick
# together with ONE marker file:
#   aa_enable_ap   -> arm AA at boot, publish ListenSPP, start the AP
#   aa_disable_ap  -> disarm, StopListenSPP, back to client (IOT)
#   aa_status      -> only print the current state
# The car's USB payload runner executes this as root with the stick as cwd.
set -u
T=/rw_data/aa/bin/aa-ap-toggle.sh
OUT=./aa_result.txt
[ -x "$T" ] || { echo "missing $T (run install-aa-control.sh)" > "$OUT"; exit 1; }

{
    echo "AA USB control $(date -u 2>/dev/null)"
    if [ -f aa_enable_ap ]; then
        echo "== enable AP =="
        "$T" on
    fi
    if [ -f aa_disable_ap ]; then
        echo "== disable AP =="
        "$T" off
    fi
    if [ -f aa_status ] || { [ ! -f aa_enable_ap ] && [ ! -f aa_disable_ap ]; }; then
        echo "== status =="
        "$T" status
    fi
    if [ -f pull_all ]; then
        echo "== pull-all =="
        P=/rw_data/aa/bin/pull-all.sh
        if [ -x "$P" ]; then
            "$P" ./pull-all-out
        else
            echo "missing $P"
        fi
    fi
} > "$OUT" 2>&1
echo "done -> $OUT"
