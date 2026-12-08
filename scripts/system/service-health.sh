#!/usr/bin/env bash
# service-health.sh - check (and optionally restart) systemd units by pattern.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/../../lib/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [-r] [-n] [-y] PATTERN...
Show state of matching service units and recent logs for any that are down.
  -r  restart units that are not active, then re-check
  -n  dry run
  -y  do not ask for confirmation
Example: $(basename "$0") 'apache2*' 'nginx*' postfix
EOF
}

RESTART=0
while getopts ":rnyh" opt; do
  case $opt in
    r) RESTART=1 ;;
    n) DRY_RUN=1 ;;
    y) ASSUME_YES=1 ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
(($# > 0)) || { usage >&2; exit 2; }
require_cmd systemctl journalctl

mapfile -t units < <(systemctl list-units --all --type=service --no-legend --plain "$@" | awk '{print $1}')
((${#units[@]} > 0)) || die "no units match: $*"

printf '%-45s %-12s %-12s\n' UNIT ACTIVE SUB
bad=()
for u in "${units[@]}"; do
  active=$(systemctl show -p ActiveState --value "$u")
  sub=$(systemctl show -p SubState --value "$u")
  printf '%-45s %-12s %-12s\n' "$u" "$active" "$sub"
  [[ "$active" == active ]] || bad+=("$u")
done

if ((${#bad[@]} == 0)); then
  ok "all ${#units[@]} unit(s) active"
  exit 0
fi

for u in "${bad[@]}"; do
  section "$u: last 5 log lines"
  journalctl -u "$u" -n 5 --no-pager 2>/dev/null || true
done

[[ "$RESTART" == 1 ]] || exit 1

confirm "Restart ${#bad[@]} unit(s)?" || die "aborted by user"
for u in "${bad[@]}"; do
  run systemctl restart "$u" || warn "restart command failed: $u"
done
[[ "$DRY_RUN" == 1 ]] && exit 0

sleep 2
still_down=0
for u in "${bad[@]}"; do
  if systemctl is-active --quiet "$u"; then
    ok "$u is active"
  else
    warn "$u is still down: check journalctl -u $u"
    still_down=$((still_down + 1))
  fi
done
exit $((still_down > 0))