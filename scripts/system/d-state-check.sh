#!/usr/bin/env bash
# d-state-check.sh - detect processes stuck in uninterruptible sleep (D state).
# Many D-state processes usually mean storage/NFS/IO trouble. They cannot be
# killed; if the cause cannot be cleared, the host needs a reboot/failover.
# Exit codes follow Nagios conventions: 0 OK, 1 WARNING, 2 CRITICAL.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/../../lib/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [-w WARN] [-c CRIT]
  -w WARN  warning threshold (default 10)
  -c CRIT  critical threshold (default 50)
EOF
}

WARN=10
CRIT=50
while getopts ":w:c:h" opt; do
  case $opt in
    w) WARN=$OPTARG ;;
    c) CRIT=$OPTARG ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
[[ "$WARN" =~ ^[0-9]+$ && "$CRIT" =~ ^[0-9]+$ ]] || die "thresholds must be numbers"

count=$(ps -eo state= | awk '/^D/ { n++ } END { print n + 0 }')
read -r l1 l5 l15 _ </proc/loadavg

section "Load average: $l1 $l5 $l15 ($(nproc) CPUs)"

if ((count > 0)); then
  section "Processes in D state"
  ps -eo pid,user,stat,wchan:32,etime,args | awk 'NR == 1 || $3 ~ /^D/' | top_n 26
  section "What they are waiting on (kernel wait channel)"
  ps -eo stat=,wchan:32= | awk '$1 ~ /^D/ { print $2 }' | sort | uniq -c | sort -rn | top_n 10
fi

if ((count >= CRIT)); then
  echo "CRITICAL - $count processes in D state"
  exit 2
elif ((count >= WARN)); then
  echo "WARNING - $count processes in D state"
  exit 1
fi
echo "OK - $count processes in D state"