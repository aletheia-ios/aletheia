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

## Settings

Demo and screen map capture need things that live outside the repo: a demo seed, a demo-ready
simulator to clone, and where to publish. Copy `scripts.env.example` to `.local/scripts.env`
and fill it in. A script that needs a missing setting names it and stops.
