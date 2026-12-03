#!/bin/sh
# Gate: every commit this branch adds must pass the commit-msg rules (type prefix, lowercase
# subject, 71 characters at most, no body). The commit-msg hook runs these locally, but only
# where lefthook is installed; agent worktrees without it once let four commits over
# 71 characters through, and they had to be reworded after review.
#
# Usage: .github/scripts/commit-subjects.sh [base]   (default: origin/main)

base=${1:-origin/main}
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT

status=0
for sha in $(git rev-list --no-merges "$base"..HEAD); do
	git log -1 --format=%B "$sha" > "$tmp/msg"
	if ! sh Scripts/Hooks/commit-msg.sh "$tmp/msg" > "$tmp/out" 2>&1; then
		echo "$sha $(git log -1 --format=%s "$sha")"
		sed 's/^/  /' "$tmp/out"
		status=1
	fi
done
exit $status
