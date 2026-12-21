"""Generate a version-pinned formula, optionally merging verified bottle metadata."""
import argparse
import hashlib
import json
import re
from pathlib import Path
from urllib.parse import unquote


def generate(tag, source_archive, bottles=None):
    if not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", tag):
        raise ValueError("Expected a release tag such as v0.5.0")
    version = tag[1:]
    template = Path(__file__).resolve().parents[1] / "packaging/homebrew/slate.rb.in"
    checksum = hashlib.sha256(source_archive.read_bytes()).hexdigest()
    formula = template.read_text().replace("@VERSION@", version).replace("@SHA256@", checksum)
    if bottles is not None:
        tags = {}
        for metadata_path in sorted(bottles.glob("*.bottle.json")):
            entries = json.loads(metadata_path.read_text())
            entry = entries["mrversano/tap/slate"]
            if entry["formula"]["pkg_version"] != version:
                raise ValueError("Bottle version does not match release")
            bottle = entry["bottle"]
            cellar = bottle["cellar"]
            if cellar not in ("any", "any_skip_relocation"):
                raise ValueError(f"Bottle is not relocatable: {cellar}")
            for platform, info in bottle["tags"].items():
                if platform in tags:
                    raise ValueError(f"Duplicate bottle: {platform}")
                destination = bottles / unquote(info["filename"])
                archive = bottles / info["local_filename"]
                if not archive.exists():
                    archive = destination
                if hashlib.sha256(archive.read_bytes()).hexdigest() != info["sha256"]:
                    raise ValueError(f"Bottle checksum mismatch: {platform}")
                # Homebrew's download filename differs from its local bottle filename.
                if destination != archive:
                    archive.rename(destination)
                tags[platform] = (cellar, info["sha256"])
        if set(tags) != {"arm64_sequoia", "sequoia"}:
            raise ValueError(f"Expected Apple silicon and Intel macOS 15 bottles; got {sorted(tags)}")
        block = ["  bottle do", f'    root_url "https://github.com/MrVersano/slate_cli/releases/download/{tag}"']
        width = max(len(platform) for platform in tags)
        for platform, (cellar, digest) in sorted(tags.items()):
            block.append(f'    sha256 cellar: :{cellar}, {platform + ":":<{width + 1}} "{digest}"')
        block.append("  end")
        formula = formula.replace('  license "MIT"\n', '  license "MIT"\n\n' + "\n".join(block) + "\n")
    return formula


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tag")
    parser.add_argument("source_archive", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--bottles", type=Path)
    args = parser.parse_args()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(generate(args.tag, args.source_archive, args.bottles))
