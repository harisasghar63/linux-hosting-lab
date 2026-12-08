#!/usr/bin/env bash
# mailq-purge.sh - targeted deletion from the Postfix queue.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/../../lib/common.sh"

DEAD_RE='over quota|quota exceeded|mailbox full|host not found|connection refused|connection timed out|relay access denied|recipient address rejected|user unknown|lost connection|try again later'

usage() {
  cat <<EOF
Usage: $(basename "$0") [-n] [-y] (-s SENDER | -b | -r REGEX | -D | -a)
Delete messages from the Postfix queue. Shows a count and asks first.
  -s SENDER  all messages from this envelope sender
  -b         bounces (empty sender, shown as MAILER-DAEMON by mailq)
  -r REGEX   deferred messages whose delay reason matches REGEX (case-insensitive)
  -D         deferred messages to dead destinations (over quota, host not
             found, connection refused/timed out, relay denied, ...)
  -a         everything (equivalent to postsuper -d ALL)
  -n         dry run
  -y         do not ask for confirmation
EOF
}

mode=''
arg=''
set_mode() {
  [[ -z "$mode" ]] || die "use only one of -s -b -r -D -a"
  mode=$1
}

while getopts ":s:br:Danyh" opt; do
  case $opt in
    s) set_mode sender; arg=$OPTARG ;;
    b) set_mode bounce ;;
    r) set_mode reason; arg=$OPTARG ;;
    D) set_mode reason; arg=$DEAD_RE ;;
    a) set_mode all ;;
    n) DRY_RUN=1 ;;
    y) ASSUME_YES=1 ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
[[ -n "$mode" ]] || { usage >&2; exit 2; }

require_root
require_cmd postqueue postsuper jq

# shellcheck disable=SC2016  # $arg is a jq variable, not a shell variable
case $mode in
  sender) filter='select(.sender == $arg)' ;;
  bounce) filter='select(.sender == "")' ;;
  reason) filter='select(.queue_name == "deferred" and any(.recipients[]; (.delay_reason // "") | test($arg; "i")))' ;;
  all) filter='.' ;;
esac

mapfile -t ids < <(postqueue -j | jq -r --arg arg "$arg" "$filter | .queue_id")
log "queue size: $(postqueue -j | wc -l), matching [$mode]: ${#ids[@]}"
((${#ids[@]} > 0)) || { ok "nothing to delete"; exit 0; }

printf '  %s\n' "${ids[@]}" | top_n 10
confirm "Delete ${#ids[@]} message(s)?" || die "aborted by user"

if [[ "$DRY_RUN" == 1 ]]; then
  log "[DRY-RUN] would pipe ${#ids[@]} queue IDs to: postsuper -d -"
  exit 0
fi

printf '%s\n' "${ids[@]}" | postsuper -d -
ok "queue size now: $(postqueue -j | wc -l)"