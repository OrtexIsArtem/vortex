#!/bin/sh
# The package tests, part after part, for GitHub's runners. In one process all tests share one main thread and one another's
# time: on three slow cores each waits for all the others, past every time limit. A part has a process of its own.
# What no part names runs in the last one, so a new module is never forgotten.
set -eu
cd "$(git rev-parse --show-toplevel)"

swift build --build-tests --package-path Packages "$@"

part() {
  echo "=== swift test $*"
  swift test --skip-build --package-path Packages "$@" > tests.log 2>&1 || failed=1
  # What failed, and the count; a part that ran nothing is a mistake in its name.
  grep -E '✘|error:|Fatal|Test run with' tests.log || true
  grep -qE 'Test run with [1-9]' tests.log || failed=1
}

failed=0
rest=""
for name in 'VortexShellTests\.[A-L]' 'VortexShellTests\.[M-O]' 'VortexShellTests\.[P-Z]' 'VortexPlatformTests\.' \
  'FeatureAgentsTests\.' 'FeatureAirAlertsTests\.' 'FeatureHomeTests\.'; do
  part --filter "^$name"
  rest="$rest --skip ^$name"
done
# shellcheck disable=SC2086
part $rest
rm -f tests.log
exit $failed
