#!/usr/bin/env bash
# flood-mailq.sh - queue test messages as if a compromised PHP form were spamming.
# Point Postfix at an unroutable relay first so mail stays deferred:
#   postconf -e 'relayhost = [192.0.2.1]' && systemctl reload postfix
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/../../lib/common.sh"

usage() { echo "Usage: $(basename "$0") [-c COUNT] [-t RECIPIENT]"; }

COUNT=200
TO=victim@example.net
while getopts ":c:t:h" opt; do
  case $opt in
    c) COUNT=$OPTARG ;;
    t) TO=$OPTARG ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
require_cmd sendmail

if command -v php >/dev/null; then
  # mail.add_x_header=On adds X-PHP-Originating-Script, like on real shared hosting
  dir=/tmp/lab/www/site1
  mkdir -p "$dir"
  cat >"$dir/contact-form.php" <<'PHP'
<?php
$n  = (int)($argv[1] ?? 1);
$to = $argv[2] ?? 'victim@example.net';
for ($i = 1; $i <= $n; $i++) {
    mail($to, "Lab test $i", "Simulated spam message $i");
}
PHP
  php -d mail.add_x_header=On "$dir/contact-form.php" "$COUNT" "$TO"
else
  for ((i = 1; i <= COUNT; i++)); do
    printf 'Subject: Lab test %d\n\nSimulated message %d\n' "$i" "$i" |
      sendmail -f lab-sender@example.com "$TO"
  done
fi
ok "queued $COUNT messages. Investigate with: sudo scripts/mail/mailq-top-senders.sh"