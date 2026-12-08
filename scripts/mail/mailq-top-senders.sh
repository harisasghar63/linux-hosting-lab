#!/usr/bin/env bash
# mailq-top-senders.sh - who is filling the Postfix queue, and which script sent it.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/../../lib/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [-n TOP] [-s SAMPLE]
Summarise the Postfix queue: messages per queue, top senders, top recipient
domains, top deferral reasons, and the PHP scripts that generated the mail.
  -n TOP     rows per section (default 10)
  -s SAMPLE  messages to inspect for X-PHP-Originating-Script (default 200)
EOF
}

TOP=10
SAMPLE=200
while getopts ":n:s:h" opt; do
  case $opt in
    n) TOP=$OPTARG ;;
    s) SAMPLE=$OPTARG ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done

require_root
require_cmd postqueue postcat jq

json=$(postqueue -j)
if [[ -z "$json" ]]; then
  ok "mail queue is empty"
  exit 0
fi

tally() { sort | uniq -c | sort -rn | top_n "$TOP"; }

section "Messages per queue (total: $(wc -l <<<"$json"))"
jq -r '.queue_name' <<<"$json" | sort | uniq -c | sort -rn

section "Top senders"
jq -r 'if .sender == "" then "<> (bounce / MAILER-DAEMON)" else .sender end' <<<"$json" | tally

section "Top recipient domains"
jq -r '.recipients[].address | (split("@")[1] // "unknown")' <<<"$json" | tally

section "Top deferral reasons"
jq -r '.recipients[].delay_reason // empty' <<<"$json" |
  sed -E 's/[0-9]{1,3}(\.[0-9]{1,3}){3}/<ip>/g' | cut -c1-110 | tally

section "Scripts that generated the mail (sample of $SAMPLE)"
jq -r '.queue_id' <<<"$json" | top_n "$SAMPLE" | while read -r id; do
  postcat -hq "$id" 2>/dev/null | sed -n 's/^X-PHP-Originating-Script: *//Ip' || true
done | tally

log "inspect a message:  postcat -q QUEUE_ID | less"
log "locate a script:    find /home /var/www -name 'SCRIPT.php' 2>/dev/null"