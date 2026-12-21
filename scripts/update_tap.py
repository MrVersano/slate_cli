"""Copy a published formula into the tap without allowing release downgrades."""
import argparse
import re
from pathlib import Path


def version_of(formula):
    match = re.search(r'url "https://github.com/MrVersano/slate_cli/archive/refs/tags/v([0-9]+\.[0-9]+\.[0-9]+)\.tar\.gz"', formula)
    if not match:
        raise ValueError("Formula must use Slate's versioned source archive")
    return tuple(map(int, match[1].split(".")))


def update(tag, source, destination):
    if not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", tag):
        raise ValueError("Invalid release tag")
    incoming = source.read_text()
    version = version_of(incoming)
    if version != tuple(map(int, tag[1:].split("."))):
        raise ValueError("Published formula does not match requested release")
    if destination.exists() and version_of(destination.read_text()) > version:
        print("A newer release is already packaged; skipping this release.")
        return
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(incoming)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tag")
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    update(args.tag, args.source, args.destination)
