<p align="center">
  <img src=".github/assets/icon.png" width="112" alt="Aletheia app icon">
</p>

<h1 align="center">Aletheia</h1>

<p align="center">
  A modern take on an offline-first reader, built for iOS.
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
sources into one series, and downloads chapters to read offline.

> [!IMPORTANT]
> This repository is built and tailored for the Aletheia app only. There is no involvement with upstream sources and does not build, publish, host or maintain any. For questions/issues regarding a source, investigate/raise requests in the corresponding source's upstream repository.
> See the [disclaimer](#disclaimer).

## Background

Aletheia is a personal project maintained by one developer. It started as a way to branch off of web-dev ~2023 to learn mobile development (initially with React-Native but then pivoting to purely Swift) and has grown into machine learning work as well via recommendation engines and panel detection with models trained through MLX and run on-device through Core ML.

The project is open source so the effort is public and others can read, learn from or fork it. It is not intended as a community project, where its main purpose will continue to reside as a personal learning vector. Therefore, pull requests are limited to the maintainer and the app's direction stays personal. See [CONTRIBUTING.md](CONTRIBUTING.md) for how that works in practice.

Feel free to refer to archived iterations of this project [here](https://github.com/search?q=user%3Aangelocarasig+in%3Aname+aletheia+OR+in%3Aname+alethia&type=repositories)

## Features

Explore more at
[app.aletheia.moe/features](https://app.aletheia.moe/features), or view them all in the
[Feature Map](https://app.aletheia.moe/map).

<table>
  <tr>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/merge.gif" width="200" alt="One Series, Every Source screenshot"></a>
      <h4>One Series, Every Source</h4>
      <p><sub>Merge releases and choose which shows first.</sub></p>
    </td>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/reader.gif" width="200" alt="A Fresh Take on the Reader screenshot"></a>
      <h4>A Fresh Take on the Reader</h4>
      <p><sub>Scroll or page any direction, per series.</sub></p>
    </td>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/translate.gif" width="200" alt="Translate a Speech Bubble screenshot"></a>
      <h4>Translate In-App</h4>
      <p><sub>Find, read aloud or translate page text.</sub></p>
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/recommendations.gif" width="200" alt="Find More Like This One screenshot"></a>
      <h4>Find More Like This One</h4>
      <p><sub>Recommendations worked out on device.</sub></p>
    </td>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/panels.gif" width="200" alt="Save a Panel with a Note screenshot"></a>
      <h4>Save a Panel with a Note</h4>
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
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/trackers.gif" width="200" alt="Sync with Trackers screenshot"></a>
      <h4>Sync with Trackers</h4>
      <p><sub>With support for AniList, MyAnimeList and MangaBaka.</sub></p>
    </td>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/activity.gif" width="200" alt="See How You Read screenshot"></a>
      <h4>See How You Read</h4>
      <p><sub>Activity, Read History and Insights.</sub></p>
    </td>
    <td align="center" valign="top" width="33%">
      <a href="https://app.aletheia.moe/features"><img src=".github/assets/features/privacy.gif" width="200" alt="Your Data Stays on Your iPhone screenshot"></a>
      <h4>Your Data Stays on Your iPhone</h4>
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

### JVM runtime

The app does not load the runtime yet, so an ordinary Xcode build and `xcodebuild test` do not
need it. Nothing in this section is required to build or test the app locally. CI's test job
fetches the runtime and runs `sh MihonRuntime/tests/tooling.sh` before the tests.

To install the pinned runtime, run `sh MihonRuntime/fetch-runtime.sh`. To check that it is
installed and matches the lock, run `sh MihonRuntime/check-runtime.sh`, which exits 0 only when it
matches.

The pin is `MihonRuntime/runtime.lock.json`, runtime version `2026-11-19-4a414a0`, with a sha256
for each archive. Archives are cached under `~/Library/Caches/Aletheia/runtimes`. A cached archive
whose sha256 does not match the lock stops `fetch-runtime.sh` until you delete it.

To rebuild the runtime from source, run, in this order:

```sh
sh MihonRuntime/host/build-host.sh
sh MihonRuntime/openj9/build-all.sh
sh MihonRuntime/openj9/build-openj9-runtime.sh
```

Doing so needs a JDK 21, Gradle (through the oneechan-runtime checkout's wrapper), ProGuard and
Xcode.

`ONEECHAN_RUNTIME_DIR` is the oneechan-runtime `jvm-ios` checkout the OpenJ9 build runs from. Its
default is `MihonRuntime/.build/oneechan-runtime/jvm-ios`. `host/build-host.sh` clones the whole
oneechan-runtime repository to `MihonRuntime/.build/oneechan-runtime` (set `ONEECHAN_SRC` to use
another path) and checks out the pinned commit; `jvm-ios` is a folder inside that clone. If you
point `ONEECHAN_RUNTIME_DIR` at another checkout, that checkout must be at the same commit.

Xcode Cloud fetches the runtime through `ci_scripts/ci_post_clone.sh`.

Licensing and provenance are in `MihonRuntime/THIRD_PARTY_NOTICES.md`.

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
MihonRuntime/       native JVM runtime: pinned fetch, check, publish and source builds
.github/scripts/    checks run in CI and by the hooks
```

## Contributing

Aletheia is a personal learning project, open sourced to share the work. That shapes what
contributing looks like:

- **Issues:** bug reports and feature requests are welcome in
  [Issues](https://github.com/aletheia-ios/aletheia/issues).
- **Pull requests:** not open to outside contributions; the maintainer is the only one who
  merges, so the app's direction and pace stay personal.
- **Forks:** welcome, under the [licence](#license).
- **Sources:** not handled here, see the [disclaimer](#disclaimer).
- **Questions:** check the [FAQ](https://app.aletheia.moe/faq), or email
  [support@aletheia.moe](mailto:support@aletheia.moe).

Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening an issue.

## Disclaimer

The developer of Aletheia has no affiliation with any source or the sites they read from, and
Aletheia hosts no content.

This repository is the Aletheia app only. It contains no sources and does not build, publish,
host or maintain any. Every source is a separate project with its own repository, and issues
here about a source are closed without action. Take these to that source's repository instead:

- a source that fails to search, load chapters, show pages or covers
- a source that needs a login or site check that doesn't work
- requests for a new source, or for a change to an existing one
- anything about a site's content, including it's availability

## License

- **Code:** [GNU General Public License v3.0](LICENSE).
- **Recommendation data:** models are trained on [MangaBaka](https://mangabaka.org) catalogue
  data under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). They are
  downloaded at runtime and are not in this repository.
- **Trademarks:** AniList, MyAnimeList, MangaBaka and others belong to their owners.

Full privacy policy, terms and acknowledgements are at
[app.aletheia.moe/legal](https://app.aletheia.moe/legal).
