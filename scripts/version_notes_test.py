#!/usr/bin/env python3
"""Offline catalogue view tests; no game launch or real profile needed."""
import contextlib
from io import BytesIO, StringIO
import hashlib
import json
import os
import shutil
import sys
import tarfile
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True

from version_notes import (
    ROOT, byte_usage, edition_report, notes_rows, run,
)


LIVE = "--installed" in sys.argv[1:]


class VersionNotesTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="rewind-notes-test-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.dist = self.root / "dist"
        self.dist.mkdir()

    def test_real_release_facts_and_layout_boundaries(self):
        notes = notes_rows()
        self.assertEqual([r["build"] for r in notes], [f"rewind-lan-{i}" for i in range(1, 18)])
        self.assertEqual(notes[0]["layout_capabilities"]["workshop_room_max_schema"], 2)
        self.assertEqual(notes[5]["layout_capabilities"]["pack_formats"], [])
        self.assertEqual(notes[7]["layout_capabilities"]["pack_formats"], ["RPK1"])
        self.assertEqual(notes[15]["layout_capabilities"]["workshop_room_max_schema"], 9)
        self.assertEqual(notes[16]["layout_capabilities"]["pack_formats"], ["RPK1", "RPK2"])
        self.assertEqual(notes[16]["title"], "Vệt & Máy")

    def test_inventory_only_known_independent_regular_artifacts(self):
        (self.dist / "rewind-lan-1").write_bytes(b"a"*10)
        (self.dist / "rewind-lan-17-linux-x86_64.tar.gz").write_bytes(b"b"*12)
        canary = self.root / "my-private-player"
        canary.write_bytes(b"do not open"*100)
        (self.dist / "rewind-lan-2").symlink_to(canary)
        os.link(canary, self.dist / "rewind-lan-3")
        os.mkfifo(self.dist / "rewind-lan-4")
        (self.dist / "rewind-lan-5").mkdir()
        for name in ["rewind-lan-0", "rewind-lan-777", "rewind-lan-01",
                     "rewind-linux-x86_64.tar.gz", "rewind-lan-1.next", "my-private-player"]:
            (self.dist / name).write_bytes(b"skip")
        with (self.dist / "rewind-lan-6").open("wb") as oversized:
            oversized.truncate(32*1024*1024+1)
        self.assertEqual(byte_usage(self.root), {
            "basis": "logical_bytes", "status": "available",
            "binary_count": 1, "binary_bytes": 10, "archive_count": 1, "archive_bytes": 12,
            "total_count": 2, "total_bytes": 22, "excluded": 5,
        })
        self.assertEqual(canary.read_bytes(), b"do not open"*100)

    def test_never_follow_dist_as_symlink(self):
        self.dist.rmdir()
        (self.root / "private").mkdir()
        (self.root / "private" / "rewind-lan-1").write_bytes(b"skip")
        self.dist.symlink_to(self.root / "private", target_is_directory=True)
        self.assertEqual(byte_usage(self.root)["status"], "unavailable")
        self.assertEqual(byte_usage(self.root)["total_bytes"], 0)

    def test_project_only_whitelisted_fields_and_fixed_metadata(self):
        private = "alice@example.invalid /home/alice/walk.rpl left,jump,right"
        build = "rewind-lan-17"
        typed = {"build":build, "status":"consistent", "evidence":"unrecognized source "+private,
                 "detail":private, "account":private, "inputs":private, "title":private,
                 "source_tree":"5"*40, "binary_sha256":"a"*64, "archive_sha256":private,
                 "binary_bytes":12, "archive_bytes":87}
        cat = SimpleNamespace(row=lambda picked: typed if picked == build else None)
        report = edition_report(build, cat)
        self.assertEqual(report["status"], "consistent")
        self.assertEqual(report["binary_sha256"], "a"*64)
        self.assertIsNone(report["archive_sha256"])
        self.assertIsNone(report["source_tree"])
        self.assertNotIn(private, json.dumps(report, ensure_ascii=False))
        typed.update(status="verified", evidence="release-pin", archive_sha256="2"*64)
        self.assertEqual(edition_report(build,cat)["source_tree"], "5"*40)
        typed["status"] = private
        typed["binary_bytes"] = -19
        report=edition_report(build,cat)
        self.assertEqual(report["status"],"unknown")
        self.assertIsNone(report["binary_bytes"])
        self.assertNotIn(private, json.dumps(report, ensure_ascii=False))

    def test_cli_is_deterministic_and_never_echoes_unaccepted_args(self):
        out1,err1 = StringIO(),StringIO()
        out2,err2 = StringIO(),StringIO()
        for out,err in ((out1,err1),(out2,err2)):
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                self.assertEqual(run(["notes","--json"],root=self.root),0)
        self.assertEqual(out1.getvalue(),out2.getvalue())
        self.assertFalse(err1.getvalue() or err2.getvalue())
        out,err = StringIO(),StringIO()
        blocked = "/home/alice/private-key"
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            self.assertNotEqual(run(["report",blocked],root=self.root),0)
        self.assertNotIn(blocked, out.getvalue()+err.getvalue())


    @unittest.skipUnless(LIVE,"live independently sealed artifacts not requested")
    def test_installed_old_new_and_private_fixtures_read_only(self):
        from rewind_versions import Catalogue

        quiet_home = self.root/"throwaway-player"
        quiet_home.mkdir()
        private = quiet_home/"should-never-be-read"
        token = b"alice@example.invalid left+jump /secret/player"
        private.write_bytes(token)
        trees = {
            "rewind-lan-1":"95596ea5d3f92722b969ff47293ecfbba7412d6c",
            "rewind-lan-17":"9dfb3586cc0e7b79a9a7cb9e1a95c7d6d9d1c9eb",
        }
        leaves = []
        for build in trees:
            for name in (build, f"{build}-linux-x86_64.tar.gz"):
                path = ROOT/"dist"/name
                self.assertTrue(path.is_file() and not path.is_symlink())
                copy = self.dist/name
                shutil.copyfile(path,copy)
                copy.chmod(path.stat().st_mode & 0o777)
                leaves.append(copy)

        # A standard unsigned current-version package may be internally
        # consistent, but must not leak/trust arbitrary descriptive fields
        # or let a self-declared source tree masquerade as attestation.
        recent = "rewind-lan-18"
        exe = self.dist/recent
        shutil.copyfile(leaves[-2],exe)
        exe.chmod(0o755)
        archive = self.dist/f"{recent}-linux-x86_64.tar.gz"
        members = {
            "VERSION":(recent+"\n").encode(),
            "BUILD_SOURCE_TREE":b"d"*40+b"\n",
            "ghost_ledger":exe.read_bytes(),
        }
        members["SHA256SUMS"] = b"".join(
            hashlib.sha256(data).hexdigest().encode()+b"  ./"+key.encode()+b"\n"
            for key,data in members.items()
        )
        with tarfile.open(archive,"w:gz",format=tarfile.USTAR_FORMAT) as bundle:
            for key,data in members.items():
                header = tarfile.TarInfo("./"+key)
                header.mode,header.size = (0o755 if key=="ghost_ledger" else 0o644),len(data)
                bundle.addfile(header,BytesIO(data))
        leaves.extend((exe,archive))

        def checksum(p):
            with p.open("rb") as f:
                return hashlib.file_digest(f,"sha256").hexdigest()

        states = {p.name:(checksum(p),p.stat().st_mtime_ns) for p in [*leaves,private]}
        env = {k:str(quiet_home) for k in ("HOME","XDG_DATA_HOME","XDG_CONFIG_HOME","REWIND_SAVE_DIR")}
        with patch.dict(os.environ,env):
            for index,build in enumerate((*trees,recent)):
                outfile = StringIO()
                with contextlib.redirect_stdout(outfile):
                    self.assertEqual(run(["report",build,"--json"],root=self.root),0)
                wire = outfile.getvalue()
                row = json.loads(wire)
                self.assertEqual(row["binary_sha256"],states[leaves[2*index].name][0])
                self.assertEqual(row["archive_sha256"],states[leaves[2*index+1].name][0])
                self.assertEqual(row["source_tree"],trees.get(build))
                self.assertEqual(row["status"],"verified" if build in trees else "consistent")
                self.assertNotIn(str(self.root),wire)
                self.assertNotIn(token.decode(),wire)
        self.assertEqual({p.name:(checksum(p),p.stat().st_mtime_ns) for p in [*leaves,private]},states)
        self.assertEqual(list(quiet_home.iterdir()),[private])

        # Corrupt only the disposable copied archive; the exact numbered
        # filename must not upgrade the invalid pair to a verified release.
        modified = leaves[3]
        with modified.open("r+b") as f:
            f.seek(-1,os.SEEK_END)
            byte=f.read(1)
            f.seek(-1,os.SEEK_END)
            f.write(bytes([byte[0]^0xff]))
        after=(checksum(modified),modified.stat().st_mtime_ns)
        row=edition_report("rewind-lan-17",Catalogue(root=self.root))
        self.assertNotIn(row["status"],("verified","consistent"))
        self.assertIsNone(row["source_tree"])
        self.assertEqual((checksum(modified),modified.stat().st_mtime_ns),after)


if __name__ == "__main__":
    unittest.main(argv=[arg for arg in sys.argv if arg!="--installed"])
