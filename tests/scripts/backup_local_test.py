import json
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts" / "backup_local.py"


class BackupLocalTest(unittest.TestCase):
    def test_backs_up_every_database_with_verified_integrity(self):
        with tempfile.TemporaryDirectory() as tmp:
            source = Path(tmp) / "work"
            for relative, rows in [("nova.sqlite", 3), ("nested/driver.sqlite", 2)]:
                path = source / relative
                path.parent.mkdir(parents=True, exist_ok=True)
                db = sqlite3.connect(path)
                db.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, value TEXT)")
                db.executemany(
                    "INSERT INTO items(value) VALUES (?)", [(f"v{i}",) for i in range(rows)]
                )
                db.commit()
                db.close()
            destination = Path(tmp) / "backups"
            result = subprocess.run(
                [sys.executable, str(SCRIPT), "--source", str(source), "--destination", str(destination)],
                capture_output=True,
                text=True,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            backups = list(destination.iterdir())
            self.assertEqual(len(backups), 1)
            manifest = json.loads((backups[0] / "manifest.json").read_text())
            self.assertEqual(len(manifest["databases"]), 2)
            self.assertTrue(all(entry["integrity"] == "ok" for entry in manifest["databases"]))
            self.assertTrue(all(len(entry["sha256"]) == 64 for entry in manifest["databases"]))
            db = sqlite3.connect(backups[0] / "nova.sqlite")
            try:
                self.assertEqual(db.execute("SELECT COUNT(*) FROM items").fetchone()[0], 3)
            finally:
                db.close()
            self.assertEqual(
                sum(entry["rows"] for entry in manifest["databases"]), 5
            )

    def test_missing_or_empty_source_fails_with_a_clear_message(self):
        with tempfile.TemporaryDirectory() as tmp:
            empty = Path(tmp) / "empty"
            empty.mkdir()
            for source in [Path(tmp) / "missing", empty]:
                result = subprocess.run(
                    [sys.executable, str(SCRIPT), "--source", str(source), "--destination", str(Path(tmp) / "out")],
                    capture_output=True,
                    text=True,
                )
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("No", result.stdout)


if __name__ == "__main__":
    unittest.main()
