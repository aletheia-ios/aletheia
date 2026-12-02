#!/bin/sh
# Ratchet: a Swift file this branch changes may not gain swift-format findings.
#
# swift-format was never run in CI, so ALE-3's shared reader components reached review with
# new LineLength and UseLetInEveryBoundCaseVariable warnings and blank lines before closing
# braces. This counts the findings in each changed file on the base and at HEAD and fails when
# HEAD has more. Files this branch does not change are not checked here.
#
# Usage: scripts/checks/swift-format-ratchet.sh [base]   (default: origin/main)

base=${1:-origin/main}
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT

findings() {
	xcrun swift-format lint --strict --configuration .swift-format "$1" 2>&1 | grep -c ': error:' || true
}

status=0
for file in $(git diff --name-only --diff-filter=AM "$base"...HEAD -- '*.swift'); do
	head_count=$(findings "$file")
	base_count=0
	if git cat-file -e "$base:$file" 2>/dev/null; then
		mkdir -p "$tmp/$(dirname "$file")"
		git show "$base:$file" > "$tmp/$file"
		base_count=$(findings "$tmp/$file")
	fi
	if [ "$head_count" -gt "$base_count" ]; then
		echo "swift-format: $file has $head_count findings, $base_count on $base. Fix the new ones: xcrun swift-format lint --strict --configuration .swift-format $file"
		status=1
	fi
done
exit $status
