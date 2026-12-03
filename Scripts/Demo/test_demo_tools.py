#!/usr/bin/env python3

import importlib.util
import sys
from datetime import datetime, timezone
from pathlib import Path

HERE = Path(__file__).parent

sys.dont_write_bytecode = True


def load(name: str):
    importlib.invalidate_caches()
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), HERE / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


clips = load("demo-clips")
render = load("demo-render")

capture: list[str] = []
clips.print = capture.append


def test_clips_pad_both_edges(tmp: Path):
    log = tmp / "steps.log"
    log.write_text(
        "noise\n"
        "DEMO-CLIP match-states start 1000.0\n"
        "DEMO-CLIP match-states end 1006.0\n"
    )

    clips.main(log, 990.0)
    out = capture.pop().split()

    assert out[0] == "match-states", out
    assert float(out[1]) == 10.0 - clips.PAD, out
    assert float(out[2]) == 6.0 + clips.PAD, out


def test_clips_keep_flow_order(tmp: Path):
    log = tmp / "steps.log"
    log.write_text(
        "DEMO-CLIP second start 20.0\nDEMO-CLIP second end 21.0\n"
        "DEMO-CLIP first start 10.0\nDEMO-CLIP first end 11.0\n"
    )

    clips.main(log, 0.0)

    assert [line.split()[0] for line in capture] == ["second", "first"], capture
    capture.clear()


def test_clips_skip_unfinished_step(tmp: Path):
    log = tmp / "steps.log"
    log.write_text("DEMO-CLIP aborted start 5.0\n")

    clips.main(log, 0.0)

    assert capture == [], capture


def test_clips_never_seek_before_zero(tmp: Path):
    log = tmp / "steps.log"
    log.write_text("DEMO-CLIP early start 100.1\nDEMO-CLIP early end 103.0\n")

    clips.main(log, 100.0)

    assert float(capture.pop().split()[1]) == 0.0


def test_render_resolves_days_ago(tmp: Path):
    source, destination = tmp / "api", tmp / "root"
    (source / "series").mkdir(parents=True)
    (source / "series" / "chapters.json").write_text('[{"publishedDate": "{{daysAgo:3}}"}]')
    (source / "cover.png").write_bytes(b"\x89PNG")

    render.main(source, destination)

    written = (destination / "series" / "chapters.json").read_text()
    stamp = int(written.split(":")[1].strip(" }]"))
    noon = datetime.combine(
        datetime.now(timezone.utc).date(), datetime.min.time(), timezone.utc
    ).replace(hour=12)
    assert stamp == int((noon.timestamp() - 3 * 86400) * 1000), written
    assert (destination / "cover.png").read_bytes() == b"\x89PNG"


def test_render_replaces_a_stale_root(tmp: Path):
    source, destination = tmp / "api", tmp / "root"
    source.mkdir()
    (source / "kept.json").write_text("{}")
    destination.mkdir()
    (destination / "gone.json").write_text("{}")

    render.main(source, destination)

    assert (destination / "kept.json").exists()
    assert not (destination / "gone.json").exists()


if __name__ == "__main__":
    import tempfile

    failures = 0
    for name, case in sorted(globals().items()):
        if not name.startswith("test_"):
            continue
        capture.clear()
        with tempfile.TemporaryDirectory() as directory:
            try:
                case(Path(directory))
            except AssertionError as error:
                failures += 1
                sys.stderr.write(f"FAIL {name}: {error}\n")

    sys.stderr.write(f"{'FAILED' if failures else 'ok'} - {failures} failure(s)\n")
    sys.exit(1 if failures else 0)
