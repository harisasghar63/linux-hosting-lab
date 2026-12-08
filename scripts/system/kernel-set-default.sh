#!/usr/bin/env bash
# kernel-set-default.sh - make GRUB boot a specific installed kernel (Ubuntu).
# Uses a drop-in in /etc/default/grub.d/ instead of editing /etc/default/grub,
# so the change is easy to see and to revert (delete the file + update-grub).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/../../lib/common.sh"

DROPIN=/etc/default/grub.d/99-hostlab-kernel.cfg

usage() {
  cat <<EOF
Usage: $(basename "$0") -l
       $(basename "$0") [-n] KERNEL_VERSION
  -l  list installed kernels (* = running)
  -n  dry run
Example: $(basename "$0") 6.8.0-49-generic
EOF
}

LIST=0
while getopts ":lnh" opt; do
  case $opt in
    l) LIST=1 ;;
    n) DRY_RUN=1 ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))

if [[ "$LIST" == 1 ]]; then
  cur=$(uname -r)
  for f in /boot/vmlinuz-*; do
    [[ -e "$f" ]] || continue
    v=${f#/boot/vmlinuz-}
    if [[ "$v" == "$cur" ]]; then printf '* %s (running)\n' "$v"; else printf '  %s\n' "$v"; fi
  done
  exit 0
fi

(($# == 1)) || { usage >&2; exit 2; }
KVER=$1
require_root
require_cmd update-grub
[[ -e "/boot/vmlinuz-$KVER" ]] || die "kernel $KVER is not installed (see -l)"

entry="Advanced options for Ubuntu>Ubuntu, with Linux $KVER"
log "running kernel: $(uname -r)"
log "new GRUB default: $entry"

if [[ "$DRY_RUN" == 1 ]]; then
  printf '[DRY-RUN] write %s: GRUB_DEFAULT="%s"\n' "$DROPIN" "$entry" >&2
else
  mkdir -p "$(dirname "$DROPIN")"
  [[ -f "$DROPIN" ]] && cp -a "$DROPIN" "$DROPIN.bak"
  printf '# managed by kernel-set-default.sh\nGRUB_DEFAULT="%s"\n' "$entry" >"$DROPIN"
fi

run update-grub

if [[ "$DRY_RUN" != 1 ]]; then
  grep -qF "'Ubuntu, with Linux $KVER'" /boot/grub/grub.cfg ||
    die "menu entry not found in grub.cfg; check $DROPIN"
fi
ok "default kernel set to $KVER. Reboot, then verify with: uname -r"