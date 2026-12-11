#!/bin/sh
# Opt-in boot entry: does nothing without /rw_data/aa/boot_aa.
set -u
[ -f /rw_data/aa/boot_aa ] || exit 0
export AA_WATCHDOG_SECONDS=${AA_WATCHDOG_SECONDS:-0}
exec /rw_data/aa/bin/aa-on.sh --boot
