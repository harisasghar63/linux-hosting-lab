#!/usr/bin/env bash
# scratch-fs.sh - throwaway XFS filesystem on a loop file, so disk-full and
# filesystem-repair drills never touch a real disk.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/../../lib/common.sh"

IMG=/srv/lab/scratch.img
MNT=/mnt/scratch
SIZE="${SIZE:-1G}"

usage() { echo "Usage: [SIZE=1G] $(basename "$0") create|destroy|status"; }

require_root
case ${1:-} in
  create)
    require_cmd mkfs.xfs
    mountpoint -q "$MNT" && die "$MNT is already mounted"
    mkdir -p "$(dirname "$IMG")" "$MNT"
    truncate -s "$SIZE" "$IMG"
    mkfs.xfs -q -f "$IMG"
    mount -o loop "$IMG" "$MNT"
    ok "scratch XFS ($SIZE) mounted at $MNT"
    df -h "$MNT"
    ;;
  destroy)
    mountpoint -q "$MNT" && umount "$MNT"
    rm -f "$IMG"
    ok "scratch filesystem removed"
    ;;
  status)
    df -h "$MNT"
    df -i "$MNT"
    ;;
  *) usage >&2; exit 2 ;;
esac