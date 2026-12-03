#!/usr/bin/env python3

import re
import shutil
import sys
from datetime import datetime, time, timedelta, timezone
from pathlib import Path

TOKEN = re.compile(r'"\{\{daysAgo:(\d+)\}\}"')


def resolve(text: str, now: datetime) -> str:
    def replace(match: re.Match) -> str:
        moment = now - timedelta(days=int(match.group(1)))
        return str(int(moment.timestamp() * 1000))

    return TOKEN.sub(replace, text)


def main(source: Path, destination: Path) -> None:
    # noon utc keeps daysAgo dates on the same calendar day from utc-11 to utc+11
    now = datetime.combine(datetime.now(timezone.utc).date(), time(12, tzinfo=timezone.utc))

    if destination.exists():
        shutil.rmtree(destination)

    for path in sorted(source.rglob("*")):
        target = destination / path.relative_to(source)
        if path.is_dir():
            target.mkdir(parents=True, exist_ok=True)
            continue
        target.parent.mkdir(parents=True, exist_ok=True)
        if path.suffix == ".json":
            target.write_text(resolve(path.read_text(), now))
        else:
            shutil.copy2(path, target)


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]))
