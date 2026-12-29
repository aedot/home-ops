#!/bin/sh
# Mirrors the Barman archive on the NAS to R2 so Postgres survives losing the NAS.
set -euo pipefail
export LC_ALL=C

: "${SRC:?}" "${DST:?}"

# Deletions allowed in one run: a fifth of the source object count, never below the floor.
DELETE_DIVISOR=5
MAX_DELETE_FLOOR=500

rclone lsf --recursive --files-only --fast-list "$SRC" | sort > /tmp/source
rclone lsf --recursive --files-only --fast-list "$DST" | sort > /tmp/mirror

source_count=$(wc -l < /tmp/source)
stale_count=$(comm -13 /tmp/source /tmp/mirror | wc -l)
max_delete=$((source_count / DELETE_DIVISOR))
[ "$max_delete" -ge "$MAX_DELETE_FLOOR" ] || max_delete=$MAX_DELETE_FLOOR
echo "Source objects: $source_count, stale in mirror: $stale_count, max-delete: $max_delete"

# Checked before anything is written: --max-delete only stops part way, and a rebuilt archive
# reuses WAL names, so copying would overwrite the good copies.
if [ "$source_count" -eq 0 ]; then
  echo "FATAL: $SRC is empty, mirror left untouched"
  exit 1
fi
if [ "$stale_count" -gt "$max_delete" ]; then
  echo "FATAL: sync would delete $stale_count objects, mirror left untouched"
  exit 1
fi

rclone sync "$SRC" "$DST" \
  --checksum --fast-list --delete-after \
  --transfers=8 --checkers=8 \
  --s3-no-check-bucket \
  --stats=5m --stats-one-line --stats-log-level=NOTICE
