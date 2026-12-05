#!/bin/sh
# Guards the reader's structure, presentation and localization rules. Run from the repo root.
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

# Presentation state is cleared synchronously by the action that saves it, so a Task
# that reads it runs after the clear and saves an empty value. Capture it first,
# as ReaderPresentation.saveNote(to:) does, and let the Task use only the captured value.
bad=$(grep -rnE 'Task[^/]*\{.*presentation\.' Aletheia/Screens/Reader)
[ -n "$bad" ] && fail "a Task reads presentation state after it may have been cleared; capture the value before the Task and call ReaderPresentation.saveNote(to:) (see ReaderPresentation.swift):
$bad"

# A binding setter runs when SwiftUI writes the binding, which may be before the button's
# action, so clearing presentation state there loses the action's input. Clear state
# in the button action or a Cancel button instead.
bad=$(grep -rnE 'set: *\{[^}]*presentation\.' Aletheia/Screens/Reader)
[ -n "$bad" ] && fail "a Binding setter must not change presentation state: SwiftUI may write it before the alert's action runs. Move the change into the button action (e.g. Cancel calls endNote()):
$bad"

# No global-state shims in tests: replace engine callbacks with a recording ReaderEngineEvents host.
bad=$(grep -rnE 'static (var|let) [A-Za-z_]+: *\[ObjectIdentifier *:' Tests)
[ -n "$bad" ] && fail "global identity tables in tests dodge the frozen-assertions rule; use a recording host (e.g. RecordingEngineEvents) instead:
$bad"

# Tests share UserDefaults.standard across runs and order, so a test passes or fails by
# what ran before it. Inject a per-test suite, as ReaderPresentationTests does.
bad=$(grep -rn 'UserDefaults\.standard' Tests)
[ -n "$bad" ] && fail "tests must inject a per-test UserDefaults suite(suiteName:), not .standard, so results do not depend on test order:
$bad"

bad=$(grep -rnF 'menuStyle(.button)' Aletheia/Screens/Reader --include='*.swift')
[ -n "$bad" ] && fail "a SwiftUI Menu with .menuStyle(.button) nests an unnamed button, so reader menus are built with ChromeMenu:
$bad"

# UIKit does not localize a plain String title, so a literal or a bare variable shows English
# (or the raw key) and never reaches the string catalog. Wrap it in String(localized:).
bad=$(grep -rnE 'UIAction\(title: ("|[a-z])' Aletheia/Screens/Reader --include='*.swift')
[ -n "$bad" ] && fail "UIAction titles are not localized by UIKit: wrap each title in String(localized:) so the string catalog carries it (see ReaderOverlay.swift, the incognito menu):
$bad"

# UIKit draws a UIAction or UIMenu title verbatim, so a plain String literal is never
# looked up and Xcode extracts no key for it. Wrap it in String(localized:) so the title
# resolves through the catalog, as PageCopy.title(index:) does for the page menu title.
bad=$(grep -rnE --include='*.swift' 'UIAction\(title: *"[^"]|UIMenu\(title: *"[^"]' Aletheia)
[ -n "$bad" ] && fail "a UIKit menu title is a plain string literal and can never be translated; wrap it in String(localized):
$bad"

# swift-format puts a long title: argument on its own line, where the rule above cannot
# see it. Catch the literal form on the line right after `UIAction(` or `UIMenu(` inside the reader.
bad=$(grep -rnE -A1 --include='*.swift' '(UIAction|UIMenu)\([[:space:]]*$' Aletheia/Reader | grep -E '^[^:]+-[0-9]+-[[:space:]]*title: *"[^"]')
[ -n "$bad" ] && fail "a reader menu title on its own line is a plain string literal; wrap it in String(localized):
$bad"

# String(localized:) falls back to the English literal when its key is missing from the
# catalog, and nothing else in CI reads the catalog, so an unregistered key ships English
# with no error. Xcode writes keys only on a build; check the committed file instead.
# Interpolated keys such as "Page \(…)" are not checked.
catalog=Aletheia/Resources/Localizable.xcstrings
missing=$(
    grep -rhoE 'String\(localized: "[^"\\]*"' Aletheia/Reader --include='*.swift' \
        | sed -E 's/.*String\(localized: "([^"]*)"/\1/' \
        | sort -u \
        | while IFS= read -r key; do
            grep -qF "\"$key\" : {" "$catalog" || printf '  %s\n' "$key"
        done
)
[ -n "$missing" ] && fail "a reader String(localized:) key is not in $catalog, so it falls back to English in every language:
$missing"

exit $status
