#!/bin/sh
# pre-push hook: a pushed v* tag must be new, annotated, on main, and match both
# MARKETING_VERSION and the newest changelog entry in the tagged commit
# usage: run by lefthook with the refs being pushed on stdin

zero=0000000000000000000000000000000000000000
status=0

while read -r local_ref local_sha remote_ref remote_sha; do
    case $remote_ref in
        refs/tags/v*) ;;
        *) continue ;;
    esac
    [ "$local_sha" = "$zero" ] && continue

    tag=${remote_ref#refs/tags/}
    version=${tag#v}
    fail() {
        echo "tag $tag: $1"
        status=1
    }

    [ "$remote_sha" = "$zero" ] || fail "already on the remote - tags are never moved, release the next patch instead"
    [ "$(git cat-file -t "$local_sha")" = "tag" ] || fail "lightweight - use git tag -a $tag -m \"$version\""

    commit=$(git rev-parse "$local_sha^{commit}")
    git merge-base --is-ancestor "$commit" main || fail "its commit is not on main"

    git show "$commit:Aletheia.xcodeproj/project.pbxproj" | grep -q "MARKETING_VERSION = $version;" \
        || fail "MARKETING_VERSION in that commit is not $version"

    newest=$(git show "$commit:Aletheia/Screens/Settings/About/Changelog.swift" \
        | grep -m1 -o 'DatabaseVersion([0-9]*, [0-9]*, [0-9]*)' | tr -dc '0-9,' | tr ',' '.')
    [ "$newest" = "$version" ] || fail "the newest changelog entry is ${newest:-missing}, not $version"
done

exit $status
