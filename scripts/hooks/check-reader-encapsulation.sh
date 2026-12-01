#!/bin/sh
# Guards the reader refactor's encapsulation. Run from the repo root.
status=0
fail() { echo "reader-encapsulation: $1"; status=1; }

engine=Aletheia/Reader/Engine/ReaderEngine.swift

# A line cap must never be met by widening access. Swift `private` does not
# cross files, so an extension that needs private state belongs in the type's file.
for f in Aletheia/Reader/Engine/ReaderEngine+*.swift; do
    [ -e "$f" ] && fail "$f: ReaderEngine extensions in other files force its state internal; keep the conformance in ReaderEngine.swift (raise its cap in the plan, do not widen access)"
done
for f in Aletheia/Screens/Reader/ReaderViewModel+*.swift; do
    [ -e "$f" ] || continue
    [ "$f" = Aletheia/Screens/Reader/ReaderViewModel+Types.swift ] && continue
    fail "$f: ReaderViewModel extensions in other files force its state internal; keep the code in ReaderViewModel.swift"
done

# Engine collaborators and observable flags stay private to the engine.
if [ -f "$engine" ]; then
    bad=$(grep -nE '^    (var|let) (order|series|runner|preloader|board|window|isLoading|isZoomed|isAutoScrolling|autoAdvanceProgress|error)\b' "$engine")
    [ -n "$bad" ] && fail "$engine: engine state must be private / private(set), found:
$bad"
fi

# No global-state shims in tests: replace engine callbacks with a recording ReaderEngineEvents host.
bad=$(grep -rnE 'static (var|let) [A-Za-z_]+: *\[ObjectIdentifier *:' Tests)
[ -n "$bad" ] && fail "global identity tables in tests dodge the frozen-assertions rule; use a recording host (e.g. RecordingEngineEvents) instead:
$bad"

exit $status
