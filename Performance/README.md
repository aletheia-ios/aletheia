# Performance

XCTest performance target. Each test measures a signpost interval from
`Aletheia/Utilities/Signposts.swift`.

| File | Measures |
| --- | --- |
| `LaunchPerf.swift` | Cold launch |
| `TabPerf.swift` | Library, Search, Sources and Activity becoming ready |
| `ScreenPerf.swift` | Opening details, the reader, Read History, Insights, trackers, Settings and saved panels |
| `ScrollPerf.swift` | Scrolling the library and the reader |
| `PerfCase.swift` | Shared setup and signpost metrics |

Run with `Scripts/Perf/run.sh <udid> <label>`, which records medians and flags regressions.
