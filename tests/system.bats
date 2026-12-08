#!/usr/bin/env bats

@test "d-state-check returns OK with high thresholds" {
  run bash "$BATS_TEST_DIRNAME/../scripts/system/d-state-check.sh" -w 100000 -c 100000
  [ "$status" -eq 0 ]
  [[ "$output" == *"OK - "* ]]
}

@test "d-state-check rejects bad thresholds" {
  run bash "$BATS_TEST_DIRNAME/../scripts/system/d-state-check.sh" -w abc
  [ "$status" -ne 0 ]
}

@test "kernel-set-default -l lists the running kernel" {
  [ -e "/boot/vmlinuz-$(uname -r)" ] || skip "no kernel image in /boot on this machine"
  run bash "$BATS_TEST_DIRNAME/../scripts/system/kernel-set-default.sh" -l
  [ "$status" -eq 0 ]
  [[ "$output" == *"$(uname -r)"* ]]
}