# Tests

Unit and integration tests for the app, written with Swift Testing. Folders mirror
`Aletheia/`, so the tests for `Aletheia/Reader/` are in `Tests/Reader/`.

`Support/` holds shared fakes and fixtures: fake sources, pages and canvases, and stub
servers.

```sh
xcodebuild test -project Aletheia.xcodeproj -scheme Aletheia \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

Add `-only-testing:Tests/<Suite>` to run one suite.
