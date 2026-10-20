#!/bin/sh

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

printf '%s' "$subject" | grep -Eq '^(feat|fix|docs|style|refactor|test|chore|perf|ci|build): [a-z0-9]' \
    || fail "subject must be \"<type>: <subject>\" with a lowercase start, type one of feat fix docs style refactor test chore perf ci build"
[ "${#subject}" -le 72 ] || fail "subject is ${#subject} characters, keep it to 72"
case $subject in *.) fail "subject ends with a period" ;; esac
if [ -z "${ALETHEIA_LOCAL_MERGE:-}" ]; then
    printf '%s\n' "$message" | sed '1d' | grep -q '[^[:space:]]' && fail "subject only, no body"
fi

exit $status
