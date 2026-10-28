#!/bin/sh
set -eu

main() {
    branch=$1
    subject=$2
    sim=$(xcrun simctl list devices available | grep -E '^ +iPhone' | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
    destination=${CI_DESTINATION:-"id=$sim"}
    if [ "$destination" = "id=" ]; then
        echo "no iphone simulator available - create one or set CI_DESTINATION"
        exit 1
    fi
    root=$(git rev-parse --show-toplevel)
    log=$root/.local/merge-local.log

    cd "$root"
    mkdir -p .local
    if ! mkdir .local/merge-local.lock 2>/dev/null; then
        echo "merge-local already running"
        exit 1
    fi
    trap 'rmdir .local/merge-local.lock' EXIT INT TERM
    git switch "$branch"

    passed=.local/merge-local-passed
    tree=$(git rev-parse "$branch^{tree}")
    changed=$(git diff --name-only "main...$branch")

    xb() {
        TEST_RUNNER_CI=true xcodebuild "$@" \
            -project aletheia.xcodeproj \
            -scheme aletheia \
            -destination "$destination" \
            -derivedDataPath .local/dd-ci \
            -parallel-testing-enabled NO \
            CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER=
    }

    if [ -n "$changed" ] && ! echo "$changed" | grep -qv '\.md$'; then
        echo "docs-only change - tests skipped"
    elif [ -f "$passed" ] && [ "$(cat "$passed")" = "$tree" ]; then
        echo "tree $tree already passed - tests skipped"
    else
        echo "testing $branch on $destination (log: $log)"
        start=$(date +%s)
        if ! xb build-for-testing >"$log" 2>&1; then
            grep -aE "error:|' failed on|✘" "$log" | head -20
            echo "tests failed - $branch was not merged"
            exit 1
        fi
        built=$(date +%s)
        if ! xb test-without-building >>"$log" 2>&1; then
            grep -aE "error:|' failed on|✘" "$log" | head -20
            echo "tests failed - $branch was not merged"
            exit 1
        fi
        finished=$(date +%s)
        grep -aE "Test run with|TEST SUCCEEDED" "$log" | tail -2
        echo "build $((built - start))s, tests $((finished - built))s"
        echo "slowest tests:"
        sed -nE '/Test run with/d; s/^.* Test (.*) passed after ([0-9.]+) seconds.*/\2s \1/p' "$log" | sort -rn | head -10
        echo "$tree" >"$passed"
    fi

    git switch main
    git pull --ff-only origin main

    body=$(git log --reverse --format='- %s' "main..$branch")
    git merge --squash "$branch"
    ALETHEIA_LOCAL_MERGE=1 git commit -m "$subject" -m "$body"
    ALETHEIA_LOCAL_MERGE=1 git push origin main
    git branch -D "$branch"
    git push origin --delete "$branch" 2>/dev/null || true
    git log --oneline -1
}

main "$@"
