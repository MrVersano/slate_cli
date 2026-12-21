import hashlib
import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location("homebrew_formula", Path(__file__).resolve().parents[2] / "scripts/homebrew_formula.py")
formula = importlib.util.module_from_spec(spec)
spec.loader.exec_module(formula)


class FormulaTests(unittest.TestCase):
    def test_requires_both_architectures_and_matching_release(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "source.tar.gz"
            source.write_bytes(b"source")
            with self.assertRaises(ValueError):
                formula.generate("main", source)
            with self.assertRaises(ValueError):
                formula.generate("v0.5.0", source, root)
            for platform in ("arm64_sequoia", "sequoia"):
                name = f"slate--0.5.0.{platform}.bottle.tar.gz"
                (root / name).write_bytes(platform.encode())
                metadata = {"mrversano/tap/slate": {
                    "formula": {"pkg_version": "0.5.0"},
                    "bottle": {"cellar": "any_skip_relocation", "tags": {platform: {
                        "local_filename": name, "filename": name,
                        "sha256": hashlib.sha256(platform.encode()).hexdigest(),
                    }}},
                }}
                (root / f"{platform}.bottle.json").write_text(json.dumps(metadata))
            result = formula.generate("v0.5.0", source, root)
            self.assertIn("arm64_sequoia:", result)
            self.assertIn("sequoia:", result)
            self.assertIn(hashlib.sha256(b"source").hexdigest(), result)
            (root / name).write_bytes(b"corrupted")
            with self.assertRaisesRegex(ValueError, "checksum mismatch"):
                formula.generate("v0.5.0", source, root)


if __name__ == "__main__":
    unittest.main()
