#!/usr/bin/env python3
"""Disposable tests for the managed profile and snapshot commands."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1]/"rewind_profiles.py"


class Profiles(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="rewind-profiles-test-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.vault = self.root / "vault"

    def command(self, *args, ok=True, script=SCRIPT, env=None):
        result = subprocess.run(
            [sys.executable, str(script), "--vault", str(self.vault), *args],
            capture_output=True, text=True, env=env, timeout=12
        )
        self.assertEqual(result.returncode == 0, ok, result.stdout + result.stderr)
        return result.stdout.strip()

    def saved(self, name="play"):
        self.command("create", name)
        return Path(self.command("path", name))

    def snapshot(self):
        save = self.saved()
        (save / "practice").mkdir()
        (save / "practice" / "đường-ngắn.bin").write_bytes(b"exact bytes")
        (save / "empty").mkdir()
        self.command("snapshot", "play", "before")
        return self.vault / "snapshots" / "before"

    def test_explicit_create_never_replaces_and_bad_names_fail(self):
        save = self.saved()
        self.assertEqual(save, self.vault / "profiles" / "play" / "save")
        (save / "keep").write_bytes(b"unchanged")
        self.command("create", "play", ok=False)
        self.command("create", "../bad", ok=False)
        self.command("create", "x;touch nope", ok=False)
        self.assertEqual((save / "keep").read_bytes(), b"unchanged")

    def test_snapshot_preserves_bytes_and_empty_dirs_only_with_explicit_restore(self):
        snap = self.snapshot()
        self.command("verify", "before")
        meta = json.loads((snap / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(meta["files"][0]["sha256"], hashlib.sha256(b"exact bytes").hexdigest())
        self.assertIn("empty", meta["directories"])
        fresh = self.vault / "profiles" / "clone"
        self.command("restore", "before", "clone", "--preview")
        self.assertFalse(fresh.exists())
        self.command("restore", "before", "clone")
        self.command("restore", "before", "clone", ok=False)
        self.assertEqual((fresh / "save" / "practice" / "đường-ngắn.bin").read_bytes(), b"exact bytes")
        self.assertTrue((fresh / "save" / "empty").is_dir())

    def test_manifest_schema_digest_and_exact_tree_fail_closed(self):
        snap = self.snapshot()
        file = snap / "manifest.json"
        original = file.read_bytes()
        baseline = json.loads(original)
        for corrupt in [
            {"format": "unknown"},
            {**baseline, "directories": ["../escape"]},
            {**baseline, "files": [{**baseline["files"][0], "size": True}]},
            {**baseline, "files": [{**baseline["files"][0], "size": 2**31}]},
            {**baseline, "files": [{**baseline["files"][0], "path": "abs\u0000.txt"}]},
            {**baseline, "files": [{**baseline["files"][0], "path": "\ud800"}]},
            {**baseline, "files": [{**baseline["files"][0], "sha256": "f" * 64}]},
        ]:
            file.write_text(json.dumps(corrupt), encoding="utf-8")
            self.command("verify", "before", ok=False)
            self.command("restore", "before", "fresh", ok=False)
            self.assertFalse((self.vault / "profiles" / "fresh").exists())
        file.write_bytes(original.replace(b'"version":1', b'"version":1,"version":1', 1))
        self.command("verify", "before", ok=False)
        file.write_bytes(original)
        (snap / "save" / "unexpected").write_bytes(b"not covered")
        self.command("restore", "before", "fresh", ok=False)

    def test_links_and_special_files_fail_without_publishing(self):
        save = self.saved()
        other = self.root / "outside"
        other.write_bytes(b"untouched")
        candidate = save / "bad"
        for make in (
            lambda: candidate.symlink_to(other),
            lambda: os.link(other, candidate),
            lambda: os.mkfifo(candidate),
        ):
            make()
            self.command("snapshot", "play", "bad", ok=False)
            self.assertFalse((self.vault / "snapshots" / "bad").exists())
            candidate.unlink()
        (save / "bad-directory").symlink_to(self.root, target_is_directory=True)
        self.command("snapshot", "play", "bad", ok=False)
        self.assertEqual(other.read_bytes(), b"untouched")
        self.assertEqual(list((self.vault / "snapshots").glob(".pending-*")), [])
        shadow = self.root / "shadow"
        shadow.symlink_to(self.vault, target_is_directory=True)
        self.vault = shadow
        self.command("path", "play", ok=False)

    def test_category_restore_ignores_unselected_contents_but_full_verify_does_not(self):
        save = self.saved()
        (save / "interface-v3.bin").write_bytes(b"settings")
        (save / "interface-v4.bin").write_bytes(b"scale settings")
        (save / "keep.bin").write_bytes(b"private-x")
        self.command("snapshot", "play", "selective")
        snapshot = self.vault / "snapshots" / "selective" / "save"
        (snapshot / "keep.bin").write_bytes(b"private-y")
        self.command("verify", "selective", ok=False)
        preview = self.command("restore", "selective", "only", "--only", "settings", "--preview")
        self.assertIn("contents not read", preview)
        self.assertNotIn("keep.bin", preview)
        self.command("restore", "selective", "only", "--only", "settings")
        out = Path(self.command("path", "only"))
        self.assertEqual(sorted(i.name for i in out.iterdir()), ["interface-v3.bin", "interface-v4.bin"])
        self.assertEqual((out / "interface-v3.bin").read_bytes(), b"settings")
        self.assertEqual((out / "interface-v4.bin").read_bytes(), b"scale settings")
        self.assertEqual((save / "keep.bin").read_bytes(), b"private-x")

    def test_two_publishers_do_not_replace_one_destination(self):
        args = [sys.executable, str(SCRIPT), "--vault", str(self.vault), "create", "one"]
        former = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        latter = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        output = [process.communicate(timeout=12)[0] for process in (former, latter)]
        self.assertEqual(sorted((former.returncode, latter.returncode)), [0, 1], output)
        self.assertEqual(list((self.vault / "profiles").glob(".pending-*")), [])
        self.assertTrue(Path(self.command("path", "one")).is_dir())

    def test_only_numbered_builds_and_one_profile_never_cross_launches(self):
        end = self.root / "fake-checkout"
        (end / "scripts").mkdir(parents=True)
        (end / "dist").mkdir()
        script = end / "scripts" / SCRIPT.name
        shutil.copyfile(SCRIPT, script)
        shutil.copyfile(SCRIPT.with_name("rewind_profile_fs.py"), script.with_name("rewind_profile_fs.py"))
        for build in ("rewind-lan-5", "rewind-lan-6"):
            exe = end / "dist" / build
            exe.write_text(
                f"#!{sys.executable}\n"
                "import os, pathlib, sys\n"
                f"if sys.argv[1:]==['--version']: print('Rewind {build}'); exit(0)\n"
                "assert not sys.argv[1:]\n"
                "p=pathlib.Path(os.environ['REWIND_SAVE_DIR'])\n"
                "assert p.is_absolute()\n"
                "assert os.environ['REWIND_PROFILE_BUILD'].startswith('rewind-lan-')\n"
                "for k in ('CONFIG','DATA','CACHE','STATE'):\n"
                "    assert pathlib.Path(os.environ['XDG_'+k+'_HOME']).is_dir()\n"
                "assert 'REWIND_EDITOR_VERIFY_DIR' not in os.environ\n"
                "(p/'sentinel').write_text(os.environ['REWIND_PROFILE_NAME'])\n",
                encoding="utf-8",
            )
            exe.chmod(0o755)
        save = self.saved()
        self.command("launch", "play", "rewind-lan-6", script=script)
        self.assertEqual((save / "sentinel").read_text(), "play")
        self.command("launch", "play", "rewind-lan-5", script=script, ok=False)
        self.command("launch", "play", "../dist/rewind-lan-6", script=script, ok=False)
        self.command("snapshot", "play", "test")
        self.command("restore", "test", "new-play")
        self.command("launch", "new-play", "rewind-lan-5", script=script)
        self.assertEqual((save / "sentinel").read_text(), "play")
        self.assertEqual((Path(self.command("path", "new-play")) / "sentinel").read_text(), "new-play")


if __name__ == "__main__":
    unittest.main()
