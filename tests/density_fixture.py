"""Write only synthetic comments to a new sidecar in a local test directory."""
import argparse
import json
from pathlib import Path

PRESETS = {"long": (1250, 100), "max": (15000, 20), "dense": (2700, 6)}


def rows(preset):
    count, interval = PRESETS[preset]
    for i in range(count):
        yield {
            "vposMs": (i + 1) * interval,
            "commands": [
                "ue" if i % 11 == 0 else "shita" if i % 19 == 0 else "naka",
                "cyan" if i % 4 == 0 else "yellow" if i % 5 == 0 else "white",
                "small" if i % 3 == 0 else "medium",
            ],
            "body": f"試験 {i+1} 番目",
            "userId": str(i % 72 + 11),
        }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("preset", choices=PRESETS)
    parser.add_argument("sidecar", type=Path)
    args = parser.parse_args()
    if not args.sidecar.name.endswith(".comments.json"):
        parser.error("Specify a new NAME.comments.json in a scratch directory")
    with args.sidecar.open("x", encoding="utf-8") as out:
        json.dump(list(rows(args.preset)), out, ensure_ascii=False, separators=(",", ":"))
