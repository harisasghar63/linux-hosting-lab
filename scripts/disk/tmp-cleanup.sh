#!/usr/bin/env bash
# tmp-cleanup.sh - free space and inodes in a temp directory by removing old files.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/../../lib/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [-n] [-y] [-a MINUTES] [DIR]
Delete regular files older than MINUTES under DIR (default /tmp).
Skips systemd-private-* directories (used by running services) and
never crosses into other filesystems.
  -a MIN  minimum file age in minutes (default 60)
  -n      dry run: list what would be deleted
  -y      do not ask for confirmation
EOF
}

AGE=60
while getopts ":a:nyh" opt; do
  case $opt in
    a) AGE=$OPTARG ;;
    n) DRY_RUN=1 ;;
    y) ASSUME_YES=1 ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
DIR="${1:-/tmp}"

[[ -d "$DIR" ]] || die "$DIR is not a directory"
[[ "$AGE" =~ ^[0-9]+$ ]] || die "age must be a whole number of minutes"
[[ "$(readlink -f "$DIR")" != "/" ]] || die "refusing to run on /"

find_old() {
  find "$DIR" -xdev -path '*/systemd-private-*' -prune -o -type f -mmin +"$AGE" -print0
}

inodes() { df -i --output=ipcent "$DIR" | tail -1 | tr -d ' '; }

count=$(find_old | tr -cd '\0' | wc -c)
log "inode usage: $(inodes), files older than ${AGE}m in $DIR: $count"
((count > 0)) || { ok "nothing to clean"; exit 0; }

if [[ "$DRY_RUN" == 1 ]]; then
  find_old | tr '\0' '\n' | top_n 50
  log "[DRY-RUN] would delete $count file(s) (first 50 shown)"
  exit 0
fi

confirm "Delete $count file(s)?" || die "aborted by user"
find_old | xargs -0 -r rm -f --
ok "deleted $count file(s), inode usage now: $(inodes)"