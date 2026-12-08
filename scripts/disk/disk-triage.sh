#!/usr/bin/env bash
# disk-triage.sh - read-only report of what is filling a filesystem.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/../../lib/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [-n TOP] [MOUNTPOINT]
Read-only. Reports space and inode usage, largest directories and files,
journal size, container logs and deleted-but-still-open files.
  -n TOP  rows per section (default 15)
EOF
}

TOP=15
while getopts ":n:h" opt; do
  case $opt in
    n) TOP=$OPTARG ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
MOUNT="${1:-/}"

[[ -d "$MOUNT" ]] || die "$MOUNT is not a directory"
[[ $EUID -eq 0 ]] || warn "not running as root: some paths will be skipped"

section "Space usage: $MOUNT"
df -h "$MOUNT"

section "Inode usage: $MOUNT"
df -i "$MOUNT"

section "Largest directories (same filesystem, depth 2)"
du -xh -d2 "$MOUNT" 2>/dev/null | sort -rh | top_n "$TOP" || true

section "Largest files over 100M (same filesystem)"
find "$MOUNT" -xdev -type f -size +100M -printf '%s\t%p\n' 2>/dev/null |
  sort -rn | top_n "$TOP" | numfmt --to=iec --field=1 --delimiter=$'\t' || true

if command -v journalctl >/dev/null; then
  section "systemd journal"
  journalctl --disk-usage 2>/dev/null || true
fi

if [[ -d /var/lib/docker/containers ]]; then
  section "Largest Docker container logs"
  du -sh /var/lib/docker/containers/*/*-json.log 2>/dev/null | sort -rh | top_n 5 || true
fi

if command -v lsof >/dev/null; then
  # Deleted files keep using space until the process holding them closes.
  section "Deleted files still held open (>100MB)"
  lsof -nP +L1 "$MOUNT" 2>/dev/null | awk 'NR == 1 || $7 > 104857600' || true
fi