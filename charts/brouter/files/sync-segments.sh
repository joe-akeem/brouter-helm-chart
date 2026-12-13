#!/bin/sh
# Downloads BRouter segment files (.rd5) into SEGMENTS_DIR.
#
#   sync-segments.sh missing   download only tiles that are not there yet (init container)
#   sync-segments.sh update    also refresh existing tiles if the server has a newer file (CronJob)
#
# Environment: SEGMENTS_DIR, SEGMENTS_BASE_URL, SEGMENTS_TILES (space separated, e.g. "E5_N45"),
# SEGMENTS_MIN_BYTES.
#
# A tile is downloaded into a temporary file next to the target, checked and then moved into place
# with a rename, so BRouter never sees a partial file. Requests with an existing file send
# If-Modified-Since, so unchanged tiles are not transferred again.
set -eu

mode="${1:-missing}"
dir="${SEGMENTS_DIR:?}"
base_url="${SEGMENTS_BASE_URL:?}"
min_bytes="${SEGMENTS_MIN_BYTES:-1048576}"
host="$(uname -n)"

case "$mode" in
  missing|update) ;;
  *) echo "usage: $0 missing|update" >&2; exit 2 ;;
esac

# Leftovers of interrupted downloads (older than a day, so parallel downloads are not disturbed).
find "$dir" -maxdepth 1 -name '.*.rd5.*.tmp' -mmin +1440 -exec rm -f {} + 2>/dev/null || true

failed=0
for tile in ${SEGMENTS_TILES:?}; do
  case "$tile" in
    [EW][0-9]*_[NS][0-9]*) ;;
    *) echo "$tile: invalid tile name" >&2; failed=1; continue ;;
  esac
  target="$dir/$tile.rd5"
  tmp="$dir/.$tile.rd5.$host.tmp"

  if [ -s "$target" ] && [ "$mode" = missing ]; then
    echo "$tile: present, skipping"
    continue
  fi

  set -- --fail --silent --show-error --location \
    --retry 5 --retry-connrefused --retry-delay 15 \
    --connect-timeout 30 --max-time 3600 \
    --remote-time --output "$tmp" --write-out '%{http_code}'
  if [ -s "$target" ]; then
    set -- "$@" --time-cond "$target"
  fi

  rm -f "$tmp"
  echo "$tile: downloading $base_url/$tile.rd5"
  if ! code="$(curl "$@" "$base_url/$tile.rd5")"; then
    echo "$tile: download failed" >&2
    rm -f "$tmp"
    failed=1
    continue
  fi

  if [ "$code" = 304 ] || [ ! -e "$tmp" ]; then
    echo "$tile: unchanged"
    rm -f "$tmp"
    continue
  fi

  size="$(wc -c < "$tmp" | tr -d ' ')"
  if [ "$size" -lt "$min_bytes" ]; then
    echo "$tile: only $size bytes (HTTP $code), discarding" >&2
    rm -f "$tmp"
    failed=1
    continue
  fi

  mv -f "$tmp" "$target"
  echo "$tile: updated ($size bytes)"
done

exit "$failed"
