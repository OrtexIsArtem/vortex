#!/bin/sh
# The package tests, part after part, for GitHub's runners. In one process all tests share one main thread and one another's
# time: on three slow cores each waits for all the others, past every time limit. A part has a process of its own.
# What no part names runs in the last one, so a new module is never forgotten.
set -eu
cd "$(git rev-parse --show-toplevel)"

swift build --build-tests --package-path Packages

part() {
  echo "=== swift test $*"
  swift test --skip-build --package-path Packages "$@" > tests.log 2>&1 || failed=1
  # What failed, and the count. Without a count it crashed: its last words. One that ran nothing has a mistake in its name.
  grep -E '✘|↳|error:|Fatal|Test run with' tests.log || true
  grep -q 'Test run with' tests.log || tail -40 tests.log
  grep -qE 'Test run with [1-9]' tests.log || failed=1
}

failed=0
rest=""
own() {
  part --filter "^$1"
  rest="$rest --skip ^$1"
}
for names in A-L M-O P-Z; do own "VortexShellTests\.[$names]"; done
own 'VortexPlatformTests\.'
# A feature that is gone has no part.
for feature in Agents AirAlerts Home; do
  if [ -d "Packages/Features/$feature" ]; then own "Feature${feature}Tests\."; fi
done
# shellcheck disable=SC2086
part $rest
rm -f tests.log
exit $failed
