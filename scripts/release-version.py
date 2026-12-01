#!/usr/bin/env python3
"""Validate stable versions and stamp a built bundle, never the source plist."""
import argparse
import plistlib
import re
from pathlib import Path


def normalize(value: str) -> str:
    if not re.fullmatch(r"v?(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)", value):
        raise ValueError("Expected a stable version such as v2.0.1; prerelease tags are not supported")
    return value.removeprefix("v")


def stamp(path: Path, version: str) -> None:
    version = normalize(version)
    with path.open("rb") as source:
        info = plistlib.load(source)
    info["CFBundleShortVersionString"] = version
    info["CFBundleVersion"] = version
    with path.open("wb") as destination:
        plistlib.dump(info, destination, sort_keys=False)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("version")
    parser.add_argument("--plist", type=Path)
    args = parser.parse_args()
    try:
        version = normalize(args.version)
        if args.plist:
            stamp(args.plist, version)
    except (ValueError, OSError, plistlib.InvalidFileException) as error:
        parser.exit(2, f"{error}\n")
    print(version)
