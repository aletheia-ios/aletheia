#!/bin/sh
# Gate: a test that holds a network request outlives Kingfisher's own timeout (ALE-25).

cd "$(dirname "$0")/../.." || exit 1

fail=0
for file in $(grep -rl 'HeldURLProtocol\.self' Tests --include='*.swift'); do
    [ -f "$file" ] || continue
    timeout=$(
        grep -E 'downloadTimeout[[:space:]]*=[[:space:]]*[0-9]+' "$file" |
            head -n 1 | sed -E 's/.*=[[:space:]]*([0-9]+).*/\1/'
    )
    if [ -z "$timeout" ]; then
        echo "$file: holds a request through HeldURLProtocol but sets no downloader.downloadTimeout."
        fail=1
    elif [ "$timeout" -lt 120 ]; then
        echo "$file: downloader.downloadTimeout is ${timeout}s, too short to outlast the test."
        fail=1
    fi
done

if [ "$fail" -ne 0 ]; then
    echo
    echo "A held request waits forever. Kingfisher otherwise cancels it at its 15 s default, so a"
    echo "cancellation test passes without the code under test cancelling anything: ALE-25's"
    echo "teardownCancelsLoad passed with the teardown removed until the downloader's timeout was"
    echo "raised. Set downloader.downloadTimeout above the test's time limit, and the time limit"
    echo "above it, as Tests/Reader/Engine/PagePrefetcherTests.swift does (300 s)."
    exit 1
fi
