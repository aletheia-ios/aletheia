#!/usr/bin/env python3

import hashlib
import json
import sys
from datetime import datetime, timezone
from pathlib import Path


def main(manifest_path: Path, archive: Path) -> None:
    manifest = json.loads(manifest_path.read_text())
    payload = archive.read_bytes()
    stamp = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    index = {
        "name": "Demo Fixtures",
        "updatedDate": stamp,
        "sources": [
            {
                "slug": manifest["slug"],
                "name": manifest["name"],
                "version": manifest["version"],
                "minAppVersion": manifest["minAppVersion"],
                "contractVersion": manifest["contractVersion"],
                "contentRating": manifest["contentRating"],
                "languages": manifest["languages"],
                "size": len(payload),
                "sha256": hashlib.sha256(payload).hexdigest(),
                "updatedDate": stamp,
                "downloadURL": f"packages/{archive.name}",
                "iconURL": "icon.png",
                "replaces": manifest.get("replaces", []),
                "builtWith": "Scripts/Demo/demo",
            }
        ],
    }

    json.dump(index, sys.stdout, indent=2)
    sys.stdout.write("\n")


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]))
