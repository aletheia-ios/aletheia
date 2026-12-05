# Scripts

Developer tooling. Nothing here ships in the app. Checks shared with CI live in
`.github/scripts/`.

| Path | Contents |
| --- | --- |
| `Hooks/` | Git hooks installed by `lefthook install`: commit subject format, release tag check |
| `Perf/` | `run.sh` runs the `Performance` target, `idle.sh` measures idle CPU with the `Demos` target, and `collect.py` records results in `Results/` |
| `Demo/` | `demo` records demo videos against a local fixture source in `Fixtures/` |
| `ScreenMap/` | Captures the screen map and website clips from the `Demos` target |
| `lib.sh` | Helpers shared by the zsh scripts |

Run any script with no arguments to see its usage.

## JVM runtime

The runtime tooling lives in `MihonRuntime/`, not in `Scripts/`. Nothing there ships in the app
yet.

| Command | Contents |
| --- | --- |
| `sh MihonRuntime/fetch-runtime.sh` | Installs the pinned runtime |
| `sh MihonRuntime/check-runtime.sh` | Checks the installed runtime against the lock |
| `sh MihonRuntime/host/build-host.sh` | Builds the host tools |
| `sh MihonRuntime/host/shrink-jar.sh IN.jar OUT.jar` | Shrinks a jar with ProGuard, then cuts the ICU locale data down to the locales the jre keeps; `build-host.sh` runs it on the host jar |
| `sh MihonRuntime/openj9/build-all.sh` | Runs the OpenJ9 macOS and iOS builds, then packages the jre and copies in the host jar |
| `sh MihonRuntime/openj9/build-openj9-runtime.sh` | Compiles the shim for the device and simulator SDKs, links it against the prelinked `libopenj9.a` and creates the xcframework |
| `sh MihonRuntime/publish-runtime.sh` | Packages and publishes a new version, and rewrites `runtime.lock.json` (maintainers only) |
| `sh MihonRuntime/tests/tooling.sh` | Tests the fetch and check scripts in a temporary sandbox; needs a warm cache from `fetch-runtime.sh` |

`fetch-runtime.sh` needs `jq`, `curl`, `shasum` and `tar` with xz support. `check-runtime.sh` needs
`jq` and `shasum`. Rebuilding needs a JDK 21 `JAVA_HOME`, Gradle (through the oneechan-runtime
wrapper), ProGuard and Xcode. `publish-runtime.sh` needs `jq`, `shasum`, `tar`, `xz` (or the `XZ`
variable pointing at one) and an `rclone` remote named `r2` that can write to the `aletheia-assets`
bucket.

`RUNTIME_BASE` overrides the download base URL with a mirror. The lock's paths and sha256 values
still apply, so a mirror must serve the same bytes.

`ONEECHAN_RUNTIME_DIR` points the OpenJ9 build at a oneechan-runtime `jvm-ios` checkout. Its
default is `MihonRuntime/.build/oneechan-runtime/jvm-ios`. `host/build-host.sh` clones the whole
repository to `MihonRuntime/.build/oneechan-runtime`; `ONEECHAN_SRC` sets that clone's path instead.
An override must be at the pinned commit.

The pin and provenance live in `MihonRuntime/runtime.lock.json` and
`MihonRuntime/THIRD_PARTY_NOTICES.md`.

## Settings

Demo and screen map capture need things that live outside the repo: a demo seed, a demo-ready
simulator to clone, and where to publish. Copy `scripts.env.example` to `.local/scripts.env`
and fill it in. A script that needs a missing setting names it and stops.
