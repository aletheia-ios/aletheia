#!/bin/sh
# commit-msg hook: a single "<type>: <subject>" line, lowercase start, 71 characters at most
# usage: Scripts/Hooks/commit-msg.sh <message-file>

message=$(sed '/^# -* >8 -*$/,$d' "$1" | grep -v '^#')
subject=$(printf '%s\n' "$message" | sed -n '1p')

case $subject in
    "Merge "* | "Revert "* | "fixup! "* | "squash! "* | "amend! "*) exit 0 ;;
esac

status=0
fail() {
    echo "commit message: $1"
    status=1
}
case $subject in
    "revert: "*) fail "\"revert:\" is not a type here, so the message is rejected: write it as fix: (or chore:) and say what it undoes, such as \"fix: drop the wrapped week page pin\". Git's own \"Revert \\\"...\\\"\" subject is allowed."; exit 1 ;;
esac

printf '%s' "$subject" | grep -Eq '^(feat|fix|docs|style|refactor|test|chore|perf|ci|build): [a-z0-9]' \
    || fail "subject must be \"<type>: <subject>\" with a lowercase start, type one of feat fix docs style refactor test chore perf ci build"
[ "${#subject}" -le 71 ] || fail "subject is ${#subject} characters, keep it to 71"
case $subject in *.) fail "subject ends with a period" ;; esac
printf '%s\n' "$message" | sed '1d' | grep -q '[^[:space:]]' && fail "subject only, no body"

exit $status
