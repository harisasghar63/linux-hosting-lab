#!/usr/bin/env bats

setup() {
  TRUNC="$BATS_TEST_DIRNAME/../scripts/disk/safe-log-truncate.sh"
  CLEAN="$BATS_TEST_DIRNAME/../scripts/disk/tmp-cleanup.sh"
  LOGDIR="$BATS_TEST_TMPDIR/logs"
  mkdir -p "$LOGDIR"
  truncate -s 2M "$LOGDIR/big.log"
  truncate -s 10K "$LOGDIR/small.log"
  truncate -s 2M "$LOGDIR/archive.log.gz"
}

@test "truncate: dry run changes nothing" {
  run bash "$TRUNC" -n -t 1M "$LOGDIR"
  [ "$status" -eq 0 ]
  [[ "$output" == *big.log* ]]
  [[ "$output" != *small.log* ]]
  [ "$(stat -c %s "$LOGDIR/big.log")" -eq 2097152 ]
}

@test "truncate: only files over threshold, skips .gz" {
  run bash "$TRUNC" -y -t 1M "$LOGDIR"
  [ "$status" -eq 0 ]
  [ "$(stat -c %s "$LOGDIR/big.log")" -eq 0 ]
  [ "$(stat -c %s "$LOGDIR/small.log")" -eq 10240 ]
  [ "$(stat -c %s "$LOGDIR/archive.log.gz")" -eq 2097152 ]
}

@test "truncate: rejects keep >= threshold" {
  run bash "$TRUNC" -t 1M -k 2M "$LOGDIR"
  [ "$status" -ne 0 ]
}

@test "truncate: no path shows usage" {
  run bash "$TRUNC"
  [ "$status" -eq 2 ]
}

@test "tmp-cleanup: deletes old files, keeps new ones" {
  d="$BATS_TEST_TMPDIR/tmp"
  mkdir -p "$d"
  touch -d '2 hours ago' "$d/old"
  touch "$d/new"
  run bash "$CLEAN" -y -a 60 "$d"
  [ "$status" -eq 0 ]
  [ ! -e "$d/old" ]
  [ -e "$d/new" ]
}

@test "tmp-cleanup: refuses /" {
  run bash "$CLEAN" -y /
  [ "$status" -ne 0 ]
}