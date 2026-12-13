"""Tests for migrate_d_drive.py on temporary folders: no network, no real assets.

python -m unittest character_integration/tools/test_migrate_d_drive.py   (from experiments/godot-tribola)
"""
import hashlib
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import migrate_d_drive as mig  # noqa: E402


def digest(data):
    return hashlib.sha256(data).hexdigest()


class MigrateTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        self.source = root / "D" / "SENTINEL"
        self.assets = root / "sentinel-assets"
        (self.assets / ".git").mkdir(parents=True)
        (self.assets / ".gitattributes").write_text("*.glb filter=lfs diff=lfs merge=lfs -text\n", encoding="utf-8")
        self.body = b"glTF approved body"
        self.anims = b"approved animation library"
        # the approved files sit at arbitrary depths on the PC, beside a decoy with the same name and other bytes
        (self.source / "Lab" / "assets").mkdir(parents=True)
        (self.source / "Old").mkdir(parents=True)
        (self.source / "Lab" / "assets" / "body.glb").write_bytes(self.body)
        (self.source / "Old" / "body.glb").write_bytes(b"an older body, not approved")
        (self.source / "Lab" / "assets" / "anims.res").write_bytes(self.anims)
        manifest = {"status": "approved", "character": {
            "glb": "humanoids/body.glb", "sha256": digest(self.body), "bytes": len(self.body),
            "textures": [{"sha256": "f" * 64}],  # an embedded map: hash only, never copied on its own
            "animation_library": {"file": "humanoids/anims.res", "sha256": digest(self.anims)}},
            "equipment": {"x": {"glb": "runtime/equipment/X/x.glb", "sha256": "0" * 64}}}
        self.manifest = root / "m.json"
        self.manifest.write_text(json.dumps(manifest), encoding="utf-8")
        self.plan = mig.build_plan([self.manifest])

    def tearDown(self):
        self.tmp.cleanup()

    def test_plan_lists_files_with_paths_only(self):
        self.assertEqual([f["path"] for f in self.plan["files"]],
                         ["humanoids/anims.res", "humanoids/body.glb", "runtime/equipment/X/x.glb"])

    def test_dry_run_writes_nothing(self):
        report, _ = mig.migrate(self.plan, self.source, self.assets, False, [])
        self.assertEqual(len(report["copied"]), 2)
        self.assertEqual(report["missing"], ["runtime/equipment/X/x.glb"])
        self.assertFalse((self.assets / mig.DEST).exists())

    def test_apply_copies_only_verified_bytes(self):
        report, untracked = mig.migrate(self.plan, self.source, self.assets, True, [])
        dest = self.assets / mig.DEST
        self.assertEqual((dest / "humanoids/body.glb").read_bytes(), self.body)  # not the decoy
        self.assertEqual((dest / "humanoids/anims.res").read_bytes(), self.anims)
        written = json.loads((dest / "MIGRATION-MANIFEST.json").read_text(encoding="utf-8"))
        self.assertEqual({f["path"] for f in written["files"]}, {"humanoids/body.glb", "humanoids/anims.res"})
        self.assertEqual(untracked, ["*.res"])
        again, _ = mig.migrate(self.plan, self.source, self.assets, True, [])
        self.assertEqual(sorted(again["present"]), ["humanoids/anims.res", "humanoids/body.glb"])
        self.assertEqual(again["copied"], [])

    def test_never_overwrites_a_different_file(self):
        dest = self.assets / mig.DEST / "humanoids" / "body.glb"
        dest.parent.mkdir(parents=True)
        dest.write_bytes(b"someone else's edit")
        report, _ = mig.migrate(self.plan, self.source, self.assets, True, [])
        self.assertEqual(report["conflicts"], ["humanoids/body.glb"])
        self.assertEqual(dest.read_bytes(), b"someone else's edit")

    def test_roster_adds_handoff_files(self):
        roster_dir = self.source / "SENTINEL-M3.4B-HANDOFF"
        roster_dir.mkdir()
        profile = b'{"profiles": {}}'
        (roster_dir / "attachment-profiles.json").write_bytes(profile)
        (roster_dir / "SHA256SUMS").write_text(f"{digest(profile)}  attachment-profiles.json\n", encoding="ascii")
        report, _ = mig.migrate(self.plan, self.source, self.assets, False, [roster_dir / "SHA256SUMS"])
        self.assertIn("attachment-profiles.json", [r["path"] for r in report["copied"]])

    def test_rejects_paths_outside_the_checkout(self):
        for bad in ("../x.glb", "/abs/x.glb", "C:/x.glb"):
            with self.assertRaises(ValueError):
                mig.safe_relative(bad)

    def test_cli_exit_codes(self):
        plan = Path(self.tmp.name) / "plan.json"
        script = str(Path(mig.__file__))
        subprocess.run([sys.executable, script, "plan", "--manifest", str(self.manifest), "--out", str(plan)], check=True,
                       capture_output=True)
        run = subprocess.run([sys.executable, script, "migrate", "--plan", str(plan), "--source", str(self.source),
                              "--assets", str(self.assets)], capture_output=True, text=True)
        self.assertEqual(run.returncode, 2, run.stdout + run.stderr)  # one planned file is not on the PC
        self.assertIn("Dry run", run.stdout)


if __name__ == "__main__":
    unittest.main()
