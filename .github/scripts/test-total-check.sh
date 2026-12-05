#!/bin/sh
# Truncation check: a test run must report every test the suite declares.
#
# A test that hits its time limit ends the run, and the tests after it are never reported. ALE-15's baseline printed
# "1368 passed, 1 failed" for a suite that declares 1591 tests: its xcresult held 1378, and the rest never ran. Each
# declared test that runs is reported, so a reported total below the count of @Test declarations means the run was cut
# short. Parameterized tests only raise the reported count, so the check stays true as tests are added.
#
# Usage: .github/scripts/test-total-check.sh <results.xcresult>

if [ $# -ne 1 ]; then
	echo "usage: $0 <results.xcresult>" >&2
	exit 2
fi

summary=$(xcrun xcresulttool get test-results summary --path "$1" --compact) || {
	echo "test-total: cannot read the summary of $1" >&2
	exit 2
}
reported=$(echo "$summary" | jq -r '.totalTestCount // 0')
declared=$(grep -rhoE '@Test\b' Tests | wc -l | tr -d ' ')

if [ "$reported" -lt "$declared" ]; then
	echo "test-total: the run reported $reported tests, but Tests declares $declared. The run stopped early, so the rest never ran (look for a test that hit its time limit in the log). Do not accept the pass count."
	exit 1
fi
echo "test-total: $reported reported, $declared declared"
