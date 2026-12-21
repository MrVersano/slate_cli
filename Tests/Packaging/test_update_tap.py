import importlib.util
import tempfile
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location("update_tap", Path(__file__).resolve().parents[2] / "scripts/update_tap.py")
tap = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tap)


class TapTests(unittest.TestCase):
    def test_updates_are_idempotent_and_cannot_downgrade(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "incoming.rb"
            destination = Path(directory) / "tap/slate.rb"

            def formula(version):
                return f'url "https://github.com/MrVersano/slate_cli/archive/refs/tags/v{version}.tar.gz"\n'

            source.write_text(formula("0.5.0"))
            tap.update("v0.5.0", source, destination)
            tap.update("v0.5.0", source, destination)
            self.assertEqual(destination.read_text(), formula("0.5.0"))
            source.write_text(formula("0.4.0"))
            tap.update("v0.4.0", source, destination)
            self.assertEqual(destination.read_text(), formula("0.5.0"))
            with self.assertRaises(ValueError):
                tap.update("v0.6.0", source, destination)
            self.assertEqual(destination.read_text(), formula("0.5.0"))


if __name__ == "__main__":
    unittest.main()
