<p align="center">
  <img src=".github/assets/icon.png" width="112" alt="Aletheia app icon">
</p>

<h1 align="center">Aletheia</h1>

<p align="center">
  An offline-first reader for manga, manhwa and manhua on iPhone.
</p>

<br>

<p align="center">
  <a href="https://github.com/aletheia-ios/aletheia/actions/workflows/tests.yml"><img src="https://github.com/aletheia-ios/aletheia/actions/workflows/tests.yml/badge.svg" alt="Tests"></a>&nbsp;
  <a href="https://app.aletheia.moe/changelog"><img src="https://img.shields.io/github/v/tag/aletheia-ios/aletheia?label=version&sort=semver" alt="Version"></a>&nbsp;
  <a href="https://app.aletheia.moe/faq"><img src="https://img.shields.io/badge/platform-iOS%2026%2B-lightgrey?logo=apple" alt="Platform: iOS 26+"></a>&nbsp;
  <a href="https://developer.apple.com/swift/"><img src="https://img.shields.io/badge/Swift-SwiftUI%20%2B%20UIKit-F05138?logo=swift&logoColor=white" alt="Swift"></a>&nbsp;
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue" alt="License: GPL-3.0"></a>
</p>

<br>

<p align="center">
  <a href="https://app.aletheia.moe"><img src="https://img.shields.io/badge/app.aletheia.moe-visit%20the%20website-111111?style=for-the-badge" alt="Visit the website"></a>&nbsp;&nbsp;&nbsp;
  <a href="https://testflight.apple.com/join/pxcN5hVM"><img src="https://img.shields.io/badge/TestFlight-join%20the%20beta-0D96F6?style=for-the-badge&logo=apple&logoColor=white" alt="Join the TestFlight beta"></a>
</p>

<br>

Aletheia keeps your library and reading progress on your iPhone, merges releases from many
sources into one series, and downloads chapters to read offline. It hosts no content: you add
the sources yourself.

## Features

See each one in motion on
[app.aletheia.moe/features](https://app.aletheia.moe/features), or find any setting on the
[Feature Map](https://app.aletheia.moe/map).

<table>
  <tr>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/merge.gif" width="200" alt="One series, every source screenshot"></a>
      <h4>One series, every source</h4>
      <p><sub>Merge releases and choose which shows first.</sub></p>
    </td>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/reader.gif" width="200" alt="A fresh take on the reader screenshot"></a>
      <h4>A fresh take on the reader</h4>
      <p><sub>Scroll or page any direction, per series.</sub></p>
    </td>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/translate.gif" width="200" alt="Translate a speech bubble screenshot"></a>
      <h4>Translate a speech bubble</h4>
      <p><sub>Find, read aloud or translate page text.</sub></p>
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/recommendations.gif" width="200" alt="Find more like this one screenshot"></a>
      <h4>Find more like this one</h4>
      <p><sub>Recommendations worked out on device.</sub></p>
    </td>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/panels.gif" width="200" alt="Save a panel with a note screenshot"></a>
      <h4>Save a panel with a note</h4>
      <p><sub>Keep a snapshot and jump back to it.</sub></p>
    </td>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/smart-collections.gif" width="200" alt="Smart Collections screenshot"></a>
      <h4>Smart Collections</h4>
      <p><sub>Collections that fill themselves.</sub></p>
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/trackers.gif" width="200" alt="Sync with trackers screenshot"></a>
      <h4>Sync with trackers</h4>
      <p><sub>AniList, MyAnimeList and MangaBaka.</sub></p>
    </td>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/activity.gif" width="200" alt="See how you read screenshot"></a>
      <h4>See how you read</h4>
      <p><sub>Activity, Read History and Insights.</sub></p>
    </td>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/privacy.gif" width="200" alt="Your data stays on your iPhone screenshot"></a>
      <h4>Your data stays on your iPhone</h4>
      <p><sub>No accounts, ads or analytics.</sub></p>
    </td>
  </tr>
</table>

## Build from source

Requires Xcode with the iOS 26 SDK. Swift packages resolve on open.

### Signing

Set your team and bundle IDs on the `Aletheia` and `Recommendations` targets. Both share the
App Group `group.moe.aletheia`. If you change it, update:

- `Aletheia/Aletheia.entitlements`
- `Recommendations/Recommendations.entitlements`
- `Aletheia/Info.plist`
- `Aletheia/Constants/App.swift`

### Run and test

```sh
open Aletheia.xcodeproj    # scheme: Aletheia

xcodebuild test -project Aletheia.xcodeproj -scheme Aletheia \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

### Git hooks

```sh
lefthook install
```

### Layout

```text
Aletheia/           app: screens, reader engine, sources, trackers, storage
Recommendations/    background extension that downloads recommendation models
Tests/              Swift Testing suites
Demos/              UI tests that drive the screen map and site clips
Performance/        launch, scroll and screen performance tests
Scripts/Hooks/      git hooks, installed by lefthook
Scripts/Perf/       runs the Performance tests and records results
Scripts/Demo/       records demo videos against a fixture source
Scripts/ScreenMap/  captures the screen map and website clips
.github/scripts/    checks run in CI and by the hooks
```

## Contributing

- **Issues:** bug reports and feature requests are welcome in
  [Issues](https://github.com/aletheia-ios/aletheia/issues).
- **Pull requests:** limited to the maintainer.
- **Forks:** welcome, under the [licence](#license).
- **Questions:** check the [FAQ](https://app.aletheia.moe/faq), or email
  [support@aletheia.moe](mailto:support@aletheia.moe).

Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening an issue.

## License

- **Code:** [GNU General Public License v3.0](LICENSE).
- **Recommendation data:** models are trained on [MangaBaka](https://mangabaka.org) catalogue
  data under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). They are
  downloaded at runtime and are not in this repository.
- **Trademarks:** AniList, MyAnimeList, MangaBaka and others belong to their owners.

Full privacy policy, terms and acknowledgements are at
[app.aletheia.moe/legal](https://app.aletheia.moe/legal).
