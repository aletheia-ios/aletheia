#!/usr/bin/env python3
import argparse
import glob
import json
import os
import plistlib
import subprocess
import sys
from pathlib import Path

repo = Path(__file__).resolve().parents[2]


def built_version():
    apps = sorted(glob.glob(str(repo / ".local/dd/Build/Products/Debug-iphonesimulator/*.app")))
    if not apps:
        sys.exit("no built app in .local/dd, pass --version")
    with open(Path(apps[0]) / "Info.plist", "rb") as f:
        return plistlib.load(f)["CFBundleShortVersionString"]


def git(*args):
    return subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True)


def release_commit(version):
    tagged = git("rev-list", "-n", "1", f"v{version}")
    target = tagged.stdout.strip() if tagged.returncode == 0 and tagged.stdout.strip() else "HEAD"

    return git("rev-parse", "--short", target).stdout.strip()


def stamp(nodes_path, shots, version, commit, since=None):
    data = json.loads(nodes_path.read_text())
    data["app"] = {"version": version, "commit": commit}

    for node in data["nodes"]:
        png = shots / f"{node['id']}.png"

        if png.exists() and (since is None or png.stat().st_mtime > since):
            node["shotVersion"] = version

    nodes_path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("shots", type=Path)
    parser.add_argument("--since", type=Path)
    parser.add_argument("--version")
    parser.add_argument("--commit")
    args = parser.parse_args()

    nodes = Path(os.environ.get("SCREEN_MAP_NODES") or repo / "Demos/ScreenMap/screens.json")

    if not nodes.is_file():
        sys.exit(f"no screens.json at {nodes}")

    version = args.version or built_version()

    stamp(
        nodes, args.shots, version, args.commit or release_commit(version),
        args.since.stat().st_mtime if args.since else None,
    )
