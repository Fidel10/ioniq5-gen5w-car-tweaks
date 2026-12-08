#!/bin/sh
# pull-all — read-only snapshot of the head unit's mounted partitions to USB.
# One tar per mount, media excluded, maps/navi skipped. Nothing on the car is
# written. Usage: pull-all.sh <output-dir>
set -u
OUT=${1:-./pull-all-out}
mkdir -p "$OUT" || exit 1
MAN="$OUT/manifest.txt"

# Media and bulk data are not useful for a diagnosis and can fill the stick.
EXC="--exclude=*.mp4 --exclude=*.mkv --exclude=*.avi --exclude=*.mov
     --exclude=*.iso --exclude=*.mp3 --exclude=*.flac --exclude=*.astc
     --exclude=navi_data --exclude=mnt-backup --exclude=lost+found
     --exclude=*.core --exclude=core.*"

say(){ echo "$*" | tee -a "$MAN"; }
: > "$MAN"
say "pull-all $(date -u 2>/dev/null)"
say "== mounts"
grep -E '^(/dev|tmpfs|none)' /proc/mounts 2>/dev/null | awk '{print $2" "$3" "$1}' >> "$MAN"
say "== free on output"
df -h "$OUT" >> "$MAN" 2>&1

# Real, useful mounts only. /media is the stick itself; /run and /tmp are noise.
for m in / /app /Data /rw_data /log_data /vr /etc /usr /opt /var /home; do
    [ -d "$m" ] || continue
    case "$m" in
        /run|/tmp|/proc|/sys|/dev|/media) continue ;;
    esac
    # Only snapshot a mount whose own filesystem is here (skip bind mounts of
    # the same device that we already captured).
    dev=$(awk -v p="$m" '$2==p {print $1; exit}' /proc/mounts 2>/dev/null)
    [ -n "$dev" ] || continue
    name=$(echo "$m" | sed 's#^/##; s#/#_#g'); [ -n "$name" ] || name=root
    tarball="$OUT/$name.tar"
    say "-- $m ($dev) -> $name.tar"
    # shellcheck disable=SC2086
    if tar -C "$m" --one-file-system $EXC -cf "$tarball" . 2>"$OUT/$name.err"; then
        sz=$(du -h "$tarball" 2>/dev/null | cut -f1)
        sum=$(sha256sum "$tarball" 2>/dev/null | cut -d' ' -f1)
        say "   ok $sz sha256=$sum"
    else
        say "   FAILED (see $name.err)"
    fi
done

sync 2>/dev/null
say "== done"
say "files:"
ls -lh "$OUT" >> "$MAN" 2>&1
echo "pull-all done: $OUT"
