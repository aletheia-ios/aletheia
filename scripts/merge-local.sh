#!/bin/sh
set -eu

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
git switch "$branch"

echo "testing $branch on $destination (log: $log)"
if ! TEST_RUNNER_CI=true xcodebuild test \
    -project aletheia.xcodeproj \
    -scheme aletheia \
    -destination "$destination" \
    -derivedDataPath .local/dd-ci \
    -parallel-testing-enabled NO \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER= \
    >"$log" 2>&1; then
    grep -E "error:|' failed on|✘" "$log" | head -20
    echo "tests failed - $branch was not merged"
    exit 1
fi
grep -E "Test run with|TEST SUCCEEDED" "$log" | tail -2

git switch main
git pull --ff-only origin main

body=$(git log --reverse --format='- %s' "main..$branch")
git merge --squash "$branch"
ALETHEIA_LOCAL_MERGE=1 git commit -m "$subject" -m "$body"
ALETHEIA_LOCAL_MERGE=1 git push origin main
git branch -D "$branch"
git push origin --delete "$branch" 2>/dev/null || true
git log --oneline -1
