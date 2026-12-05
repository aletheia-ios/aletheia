#!/bin/sh
# Self-test for check-reader-encapsulation.sh: runs the guard on a throwaway tree of
# known-good and known-bad Swift, so a rule that starts flagging correct code, or stops
# flagging wrong code, fails CI here instead of in a reader PR.
set -u

guard="$(cd "$(dirname "$0")" && pwd)/check-reader-encapsulation.sh"
work=$(mktemp -d) || exit 1
trap 'rm -rf "$work"' EXIT
status=0

mkdir -p "$work/Aletheia/Reader/Engine" "$work/Aletheia/Resources" "$work/Aletheia/Screens/Reader" "$work/Tests"
cat > "$work/Aletheia/Resources/Localizable.xcstrings" <<'JSON'
{
  "sourceLanguage" : "en",
  "strings" : {
    "Find text" : {
    },
    "Chapter" : {
    }
  }
}
JSON

# expect <name> <pass|fail> <swift source for PageContextMenu.swift>
expect() {
    name=$1 want=$2
    printf '%s\n' "$3" > "$work/Aletheia/Reader/Engine/Fixture.swift"
    out=$(cd "$work" && sh "$guard" 2>&1)
    rc=$?
    got=pass
    [ "$rc" -eq 0 ] || got=fail
    if [ "$got" = "$want" ]; then
        echo "ok: $name ($got)"
    else
        echo "FAIL: $name: want $want, got $got"
        printf '%s\n' "$out" | sed 's/^/    /'
        status=1
    fi
}

expect "localized action title passes" pass \
'let a = UIAction(title: String(localized: "Find text")) { _ in }'

expect "empty action title is not a literal title" pass \
'let a = UIAction(title: "", image: nil) { _ in }'

expect "memberwise title on its own line is not a menu title" pass \
'let c = ReaderChapter(
    id: 1,
    title: "Chapter"
)'

expect "plain action title fails" fail \
'let a = UIAction(title: "Probe") { _ in }'

expect "plain menu title on its own line fails" fail \
'let m = UIMenu(
    title: "Probe",
    children: []
)'

expect "String(localized:) key missing from the catalog fails" fail \
'let s = String(localized: "Not in catalog")'

exit $status
