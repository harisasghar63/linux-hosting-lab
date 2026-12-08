# shellcheck shell=bash
# lib/common.sh - shared helpers for linux-hosting-lab scripts.
# Source this file; do not execute it.

DRY_RUN="${DRY_RUN:-0}"
ASSUME_YES="${ASSUME_YES:-0}"

if [[ -t 2 ]]; then
  C_RED=$'\e[31m' C_YEL=$'\e[33m' C_GRN=$'\e[32m' C_RST=$'\e[0m'
else
  C_RED='' C_YEL='' C_GRN='' C_RST=''
fi

_ts() { date '+%F %T'; }
log() { printf '%s [INFO] %s\n' "$(_ts)" "$*" >&2; }
ok() { printf '%s%s [ OK ] %s%s\n' "$C_GRN" "$(_ts)" "$*" "$C_RST" >&2; }
warn() { printf '%s%s [WARN] %s%s\n' "$C_YEL" "$(_ts)" "$*" "$C_RST" >&2; }
die() {
  printf '%s%s [FAIL] %s%s\n' "$C_RED" "$(_ts)" "$*" "$C_RST" >&2
  exit 1
}

section() { printf '\n%s=== %s ===%s\n' "$C_GRN" "$*" "$C_RST"; }

# Like head -n, but reads all input, so it never triggers SIGPIPE under pipefail.
top_n() { awk -v n="$1" 'NR <= n'; }

require_root() { [[ $EUID -eq 0 ]] || die "must run as root (try sudo)"; }

require_cmd() {
  local c
  for c in "$@"; do
    command -v "$c" >/dev/null 2>&1 || die "required command not found: $c"
  done
}

# Run a command, or only print it when DRY_RUN=1.
run() {
  if [[ "$DRY_RUN" == 1 ]]; then
    printf '[DRY-RUN] %s\n' "$*" >&2
  else
    "$@"
  fi
}

# Ask before destructive actions. Auto-yes with -y or in dry-run mode.
confirm() {
  [[ "$ASSUME_YES" == 1 || "$DRY_RUN" == 1 ]] && return 0
  local reply=''
  read -r -p "$1 [y/N] " reply || true
  [[ "$reply" =~ ^[Yy](es)?$ ]]
}