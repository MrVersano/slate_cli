"""Package the universal executable together with its license notices and smoke test."""
import argparse
import hashlib
import json
import subprocess
import zipfile
from pathlib import Path


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("binary", type=Path)
parser.add_argument("tag")
parser.add_argument("output", type=Path)
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
output = subprocess.check_output([str(args.binary.resolve()), "--version"], text=True).strip()
if output != f"slate {args.tag.removeprefix('v')}":
    raise SystemExit(f"Tag and executable version differ: {args.tag}, {output}")
args.output.parent.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(args.output, "w", compression=zipfile.ZIP_DEFLATED) as archive:
    archive.write(args.binary, "slate")
    archive.write(root / "LICENSE", "LICENSE")
    archive.write(root / "scripts/smoke_test.rb", "smoke_test.rb")
    for pin in json.loads((root / "Package.resolved").read_text())["pins"]:
        identity = pin["identity"]
        notice = root / ".build/checkouts" / identity / "LICENSE"
        archive.write(notice, f"THIRD_PARTY_LICENSES/{identity}/LICENSE")
    unicode_notice = root / ".build/checkouts/tree-sitter/lib/src/unicode/LICENSE"
    archive.write(unicode_notice, "THIRD_PARTY_LICENSES/tree-sitter/unicode/LICENSE")
digest = hashlib.sha256(args.output.read_bytes()).hexdigest()
args.output.with_suffix(args.output.suffix + ".sha256").write_text(f"{digest}  {args.output.name}\n")
