#!/usr/bin/env bash
# safe-log-truncate.sh - truncate oversized log files in place.
#
# Why truncate and not rm: a running daemon keeps writing to the open file
# handle, so rm frees no space until the daemon restarts. truncate empties
# the same inode, so space is freed immediately.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/../../lib/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [-n] [-y] [-t SIZE] [-k SIZE] PATH...
Truncate log files bigger than a threshold. Compressed (.gz) archives are skipped.
  -t SIZE  only touch files larger than SIZE (default 500M)
  -k SIZE  truncate down to SIZE (default 0). Note: truncate keeps the
           START of a file (oldest lines). Copy it first if you need the content.
  -n       dry run
  -y       do not ask for confirmation
Example: $(basename "$0") -n -t 1G /var/log
EOF
}

THRESHOLD=500M
KEEP=0
while getopts ":t:k:nyh" opt; do
  case $opt in
    t) THRESHOLD=$OPTARG ;;
    k) KEEP=$OPTARG ;;
    n) DRY_RUN=1 ;;
    y) ASSUME_YES=1 ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
(($# > 0)) || { usage >&2; exit 2; }

thr_bytes=$(numfmt --from=iec "$THRESHOLD") || die "invalid size: $THRESHOLD"
keep_bytes=$(numfmt --from=iec "$KEEP") || die "invalid size: $KEEP"
((keep_bytes < thr_bytes)) || die "keep size must be smaller than threshold"

mapfile -d '' files < <(
  find "$@" -xdev -type f -size +"$((thr_bytes / 1024))"k \
    \( -name '*.log' -o -name '*.log.[0-9]' -o -name 'syslog' -o -name 'syslog.[0-9]' \
    -o -name 'messages' -o -name 'messages.[0-9]' \) -print0 2>/dev/null
)

if ((${#files[@]} == 0)); then
  ok "no log files larger than $THRESHOLD"
  exit 0
fi

reclaim=0
for f in "${files[@]}"; do
  size=$(stat -c %s "$f")
  log "$(numfmt --to=iec "$size")  $f"
  reclaim=$((reclaim + size - keep_bytes))
done
log "${#files[@]} file(s), ~$(numfmt --to=iec "$reclaim") reclaimable"

confirm "Truncate these files to $KEEP?" || die "aborted by user"
for f in "${files[@]}"; do
  run truncate -s "$KEEP" "$f"
done
ok "done"