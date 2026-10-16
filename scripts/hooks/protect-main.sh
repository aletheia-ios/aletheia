#!/bin/sh

[ -n "${ALETHEIA_LOCAL_MERGE:-}" ] && exit 0

if [ "$1" = "commit" ]; then
    [ "$(git branch --show-current)" = "main" ] || exit 0
    echo "main: commit on a branch and open a pull request instead"
    exit 1
fi

status=0
while read -r local_ref local_sha remote_ref remote_sha; do
    [ "$remote_ref" = "refs/heads/main" ] || continue
    echo "main: push a branch and merge it through a pull request instead"
    status=1
done

exit $status
