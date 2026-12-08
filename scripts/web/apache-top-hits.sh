#!/usr/bin/env bash
# apache-top-hits.sh - summarise an Apache access log to spot floods and abuse.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/../../lib/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [-f LOG] [-n TOP] [-V] [-d DOMAIN] [-A]
Summarise an Apache access log (plain or .gz). Default: today's entries only.
  -f LOG     log file (default /var/log/apache2/access.log)
  -n TOP     rows per section (default 10)
  -V         log uses vhost_combined format (first field is vhost:port)
  -d DOMAIN  only requests for this vhost (implies -V)
  -A         all entries, not just today
Examples:
  $(basename "$0") -V -f /var/log/apache2/other_vhosts_access.log
  $(basename "$0") -d shop.example.com -f /var/log/apache2/other_vhosts_access.log
EOF
}

LOG=/var/log/apache2/access.log
TOP=10
VHOST=0
DOMAIN=''
ALL=0
while getopts ":f:n:Vd:Ah" opt; do
  case $opt in
    f) LOG=$OPTARG ;;
    n) TOP=$OPTARG ;;
    V) VHOST=1 ;;
    d) DOMAIN=$OPTARG; VHOST=1 ;;
    A) ALL=1 ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done

[[ -r "$LOG" ]] || die "cannot read $LOG"

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
today=$(LC_ALL=C date +%d/%b/%Y)

zcat -f -- "$LOG" | awk -v all="$ALL" -v day="[$today:" -v dom="$DOMAIN" '
  (all == 1 || index($0, day)) && (dom == "" || index($1, dom ":") == 1)
' >"$tmp"

total=$(wc -l <"$tmp")
scope="today ($today)"
[[ "$ALL" == 1 ]] && scope="all entries"
section "Requests analysed: $total, $scope${DOMAIN:+, vhost $DOMAIN}"
((total > 0)) || exit 0

o=$VHOST # vhost_combined shifts every field right by one
tally() { sort | uniq -c | sort -rn | top_n "$TOP"; }

if [[ "$VHOST" == 1 && -z "$DOMAIN" ]]; then
  section "Top vhosts"
  awk '{ sub(/:[0-9]+$/, "", $1); print $1 }' "$tmp" | tally
fi

section "Top client IPs (with reverse DNS)"
awk -v o="$o" '{ print $(1 + o) }' "$tmp" | tally | while read -r hits ip; do
  printf '%8s  %-39s  %s\n' "$hits" "$ip" "$(getent hosts "$ip" | awk '{print $2}' || true)"
done

section "Top requested paths"
awk -v o="$o" '{ split($(7 + o), p, "?"); print $(6 + o), p[1] }' "$tmp" | tr -d '"' | tally

section "HTTP status codes"
awk -v o="$o" '{ print $(9 + o) }' "$tmp" | sort | uniq -c | sort -rn

section "Top user agents"
awk -F'"' '{ print $6 }' "$tmp" | tally

section "WordPress login / XML-RPC POSTs by IP"
awk -v o="$o" '$(6 + o) == "\"POST" && $(7 + o) ~ /(xmlrpc|wp-login)\.php/ { print $(1 + o) }' "$tmp" | tally

log "before banning, verify:  getent hosts IP ; whois IP"