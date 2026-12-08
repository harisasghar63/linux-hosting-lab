#!/usr/bin/env bats
# lib/common.sh defines its own run(), which would replace bats' built-in
# run. So each test loads the library in a separate bash process.

lib() { bash -c "source '$BATS_TEST_DIRNAME/../lib/common.sh'; $1"; }

@test "run executes the command normally" {
  run lib 'DRY_RUN=0; run echo hello'
  [ "$status" -eq 0 ]
  [ "$output" = "hello" ]
}

@test "run only prints the command in dry-run mode" {
  f="$BATS_TEST_TMPDIR/should-not-exist"
  run lib "DRY_RUN=1; run touch '$f'"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[DRY-RUN] touch"* ]]
  [ ! -e "$f" ]
}

@test "confirm auto-accepts with ASSUME_YES=1" {
  run lib 'ASSUME_YES=1; confirm "continue?"'
  [ "$status" -eq 0 ]
}

@test "confirm rejects an empty answer" {
  run lib 'ASSUME_YES=0; DRY_RUN=0; confirm "continue?" <<<""'
  [ "$status" -ne 0 ]
}

@test "die exits non-zero with the message" {
  run lib 'die boom'
  [ "$status" -eq 1 ]
  [[ "$output" == *boom* ]]
}
