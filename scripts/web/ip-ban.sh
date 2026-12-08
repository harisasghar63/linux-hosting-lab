#!/usr/bin/env bash
# ip-ban.sh - timed IP bans with nftables, with safety checks and an audit log.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/../../lib/common.sh"

TABLE=hostlab
AUDIT_LOG=/var/log/ip-ban.log
ALLOWLIST=/etc/hostlab/allowlist # one IP per line, never banned
CRAWLER_RE='\.(googlebot\.com|google\.com|search\.msn\.com|applebot\.apple\.com|crawl\.yahoo\.net)\.?$'

usage() {
  cat <<EOF
Usage: $(basename "$0") [options] ban IP...
       $(basename "$0") [options] unban IP...
       $(basename "$0") list
Options:
  -d DAYS     ban length in days (default 3); bans expire automatically
  -c COMMENT  reason, recorded in $AUDIT_LOG
  -f          ban even if IP is a verified search-engine crawler
  -n          dry run
Safety: refuses to ban your own SSH source IP or anything in $ALLOWLIST.
EOF
}

DAYS=3
COMMENT='manual ban'
FORCE=0
while getopts ":d:c:fnh" opt; do
  case $opt in
    d) DAYS=$OPTARG ;;
    c) COMMENT=$OPTARG ;;
    f) FORCE=1 ;;
    n) DRY_RUN=1 ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
(($# >= 1)) || { usage >&2; exit 2; }
ACTION=$1
shift
[[ "$DAYS" =~ ^[0-9]+$ ]] || die "days must be a whole number"

require_root
require_cmd nft getent

ensure_table() {
  nft list table inet "$TABLE" >/dev/null 2>&1 && return 0
  log "creating nftables table inet $TABLE"
  [[ "$DRY_RUN" == 1 ]] && return 0
  nft -f - <<EOF
table inet $TABLE {
  set banned4 { type ipv4_addr; flags timeout; }
  set banned6 { type ipv6_addr; flags timeout; }
  chain input {
    type filter hook input priority -10; policy accept;
    ip saddr @banned4 counter drop
    ip6 saddr @banned6 counter drop
  }
}
EOF
}

ip_family() {
  if [[ $1 =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
    echo 4
  elif [[ $1 =~ ^[0-9A-Fa-f:]+$ && $1 == *:* ]]; then
    echo 6
  else
    return 1
  fi
}

ssh_source_ip() {
  local ip="${SSH_CLIENT:-}"
  ip="${ip%% *}"
  # sudo usually strips SSH_CLIENT, so fall back to who -m
  [[ -n "$ip" ]] || ip=$(who -m 2>/dev/null | sed -n 's/.*(\(.*\)).*/\1/p')
  echo "$ip"
}

# Reverse DNS can be faked, so confirm the name resolves back to the same IP.
is_verified_crawler() {
  local ip=$1 name
  name=$(getent hosts "$ip" | awk '{print $2}') || return 1
  [[ $name =~ $CRAWLER_RE ]] || return 1
  getent ahosts "$name" | awk -v ip="$ip" '$1 == ip { f = 1 } END { exit !f }'
}

audit() {
  [[ "$DRY_RUN" == 1 ]] && return 0
  printf '%s action=%s ip=%s days=%s by=%s reason="%s"\n' \
    "$(date -Is)" "$1" "$2" "$DAYS" "${SUDO_USER:-${USER:-root}}" "$COMMENT" >>"$AUDIT_LOG"
}

case $ACTION in
  ban)
    ensure_table
    me=$(ssh_source_ip)
    for ip in "$@"; do
      fam=$(ip_family "$ip") || { warn "invalid IP, skipping: $ip"; continue; }
      if [[ -n "$me" && "$ip" == "$me" ]]; then
        warn "refusing to ban your own SSH source address $ip"
        continue
      fi
      if [[ -f "$ALLOWLIST" ]] && grep -qxF "$ip" "$ALLOWLIST"; then
        warn "$ip is in $ALLOWLIST, skipping"
        continue
      fi
      if [[ "$FORCE" != 1 ]] && is_verified_crawler "$ip"; then
        warn "$ip is a verified search-engine crawler, skipping (-f to override)"
        continue
      fi
      run nft add element inet "$TABLE" "banned$fam" "{ $ip timeout ${DAYS}d }"
      audit ban "$ip"
      ok "banned $ip for ${DAYS}d"
    done
    ;;
  unban)
    for ip in "$@"; do
      fam=$(ip_family "$ip") || { warn "invalid IP, skipping: $ip"; continue; }
      run nft delete element inet "$TABLE" "banned$fam" "{ $ip }" ||
        { warn "$ip was not banned"; continue; }
      audit unban "$ip"
      ok "unbanned $ip"
    done
    ;;
  list)
    nft list set inet "$TABLE" banned4
    nft list set inet "$TABLE" banned6
    ;;
  *) usage >&2; exit 2 ;;
esac