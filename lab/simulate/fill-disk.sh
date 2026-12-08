#!/usr/bin/env bash
# fill-disk.sh - simulate disk-full, inode exhaustion or a deleted-but-open file.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/../../lib/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [-p PERCENT | -i FILES | -o] TARGET_DIR
  -p PERCENT  fill filesystem to PERCENT used (default 97)
  -i FILES    create FILES empty files to exhaust inodes
  -o          create a 200M file, hold it open with a background process,
              then delete it (practise lsof +L1)
Only runs inside /mnt/scratch or /tmp/lab. Clean up: rm -rf TARGET_DIR/fill
EOF
}

PERCENT=97
FILES=0
HOLD=0
while getopts ":p:i:oh" opt; do
  case $opt in
    p) PERCENT=$OPTARG ;;
    i) FILES=$OPTARG ;;
    o) HOLD=1 ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
(($# == 1)) || { usage >&2; exit 2; }

target=$(readlink -f "$1")
[[ "$target" == /mnt/scratch* || "$target" == /tmp/lab* ]] ||
  die "refusing: drills only run under /mnt/scratch or /tmp/lab"
mkdir -p "$target/fill"

if [[ "$HOLD" == 1 ]]; then
  f="$target/fill/held.log"
  fallocate -l 200M "$f"
  nohup tail -f "$f" >/dev/null 2>&1 &
  pid=$!
  sleep 1
  rm -f "$f"
  ok "deleted $f but PID $pid still holds it. Find it with: lsof +L1 $target"
  exit 0
fi

if ((FILES > 0)); then
  log "creating $FILES empty files in $target/fill"
  seq -f "$target/fill/f%.0f" 1 "$FILES" | xargs touch
  df -i "$target"
  exit 0
fi

read -r size used < <(df -B1 --output=size,used "$target" | tail -1)
want=$((size * PERCENT / 100 - used))
((want > 0)) || { ok "already at or above ${PERCENT}%"; exit 0; }
fallocate -l "$want" "$target/fill/bigfile.$$"
df -h "$target"