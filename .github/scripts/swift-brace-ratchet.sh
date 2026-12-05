#!/bin/sh
# Ratchet: a Swift file this branch changes may not gain a detached opening brace.
#
# swift-format leaves a trailing closure's `{` alone on its own line when the call's arguments wrap. ALE-15's formatting
# commits left four of those in four screens, and reviewer-2 flagged them as hard to read. A line holding only `{` right
# after a line ending in `)` is that shape. swift-format also puts the `{` alone after a wrapped `if`, `for`, `guard`
# condition and after a wrapped function signature, and lints clean that way, so those braces are not counted. This
# counts the rest in each changed file on the base and at HEAD and fails when HEAD has more. Files this branch does not
# change are not checked here.
#
# Usage: .github/scripts/swift-brace-ratchet.sh [base]   (default: origin/main)

base=${1:-origin/main}
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT

detached() {
	awk '
		/^[[:space:]]*$/ { next }
		/^[[:space:]]*\{[[:space:]]*$/ && prev ~ /\)[[:space:]]*$/ && prev !~ /->/ && !cond { n++ }
		/^[[:space:]]*(\}[[:space:]]*)?(if|guard|while|for|else|func|init|subscript)[[:space:]]/ { cond = 1 }
		/\{[[:space:]]*$/ { cond = 0 }
		{ prev = $0 }
		END { print n + 0 }
	' "$1"
}

status=0
for file in $(git diff --name-only --diff-filter=AM "$base"...HEAD -- '*.swift'); do
	head_count=$(detached "$file")
	base_count=0
	if git cat-file -e "$base:$file" 2>/dev/null; then
		mkdir -p "$tmp/$(dirname "$file")"
		git show "$base:$file" > "$tmp/$file"
		base_count=$(detached "$tmp/$file")
	fi
	if [ "$head_count" -gt "$base_count" ]; then
		echo "swift-brace: $file has $head_count detached opening braces, $base_count on $base. Put the { on the line of the closing ) of the call, and keep the trailing closure's arguments on their own lines."
		status=1
	fi
done
exit $status
