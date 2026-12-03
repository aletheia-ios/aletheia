# Demos

UI test target that drives the app through scripted flows to capture screenshots and videos.
It runs against the debug demo data in `Aletheia/Demo/`.

| Folder | Contents |
| --- | --- |
| `ScreenMap/` | Cases that visit every screen and state for the screen map |
| `SiteClips/` | Flows recorded as the feature clips on [app.aletheia.moe](https://app.aletheia.moe) |
| `MatchingDemo.swift` | The source-matching demo, recorded by `Scripts/Demo/demo` |
| `DemoCase.swift`, `Locators.swift` | Shared launch setup and element lookups |

Run these through `Scripts/ScreenMap/` and `Scripts/Demo/`, not directly.
