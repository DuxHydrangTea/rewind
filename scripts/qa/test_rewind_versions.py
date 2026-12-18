#!/usr/bin/env python3
"""Bounded offline catalogue and profile-launch tests, with private fixtures."""
import hashlib
import io
import json
import os
from pathlib import Path
import sys
import struct
import tarfile
import tempfile
import unittest

sys.dont_write_bytecode = True
TOP = Path(__file__).absolute().parents[2]
sys.path.insert(0, str(TOP / "scripts"))


def reader():
    try:
        import rewind_versions
    except ModuleNotFoundError as exc:
        if exc.name != "rewind_versions":
            raise
        raise AssertionError("offline version catalogue is not available") from exc
    return rewind_versions


def digest(data):
    return hashlib.sha256(data).hexdigest()


# Minimal structurally valid Linux ELF header for a read-only, non-executing
# catalogue test. Real launch verification separately uses the game itself.
ELF = (b"\x7fELF\x02\x01\x01\0"+b"\0"*8
       +struct.pack("<HHIQQQIHHHHHH",3,62,1,120,64,0,0,64,56,1,0,0,0)
       +struct.pack("<IIQQQQQQ",1,5,0,0,0,121,121,4096)+b"\xc3")
TREE = "7"*40


def pair(root, build, body=ELF, extra=None, pin=True):
    dist = root / "dist"
    dist.mkdir(exist_ok=True)
    binary = dist / build
    binary.write_bytes(body)
    binary.chmod(0o755)
    archive = dist / (build+"-linux-x86_64.tar.gz")
    members = {"VERSION": (build+"\n").encode(), "BUILD_SOURCE_TREE": (TREE+"\n").encode(),
               "ghost_ledger": body}
    checksums = "".join(f"{digest(data)}  ./{name}\n" for name,data in sorted(members.items()))
    members["SHA256SUMS"] = checksums.encode()
    with tarfile.open(archive,"w:gz",format=tarfile.USTAR_FORMAT) as ts:
        for name,data in members.items():
            t = tarfile.TarInfo("./"+name)
            t.size,t.mode = len(data),0o755 if name=="ghost_ledger" else 0o644
            ts.addfile(t,io.BytesIO(data))
        if extra:
            extra(ts)
    return binary,archive,(digest(body),digest(archive.read_bytes()),TREE) if pin else None


class VersionsTests(unittest.TestCase):
    def test_sorted_read_only_pair_and_unpinned(self):
        catalog = reader()
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            a,aa,pa=pair(root,"rewind-lan-2")
            b,ba,_=pair(root,"rewind-lan-12",pin=False)
            (a.parent/"ghost_ledger").write_bytes(b"not a numbered build")
            (a.parent/"rewind-lan-02").write_bytes(b"not canonical")
            before={p.name:(p.stat().st_mtime_ns,digest(p.read_bytes())) for p in a.parent.iterdir()}
            rows=catalog.Catalogue(root=root,pins={"rewind-lan-2":pa}).rows()
            self.assertEqual([(v["round"],v["status"]) for v in rows],
                             [(2,"verified"),(12,"consistent")])
            self.assertEqual(before,{p.name:(p.stat().st_mtime_ns,digest(p.read_bytes())) for p in a.parent.iterdir()})

    def test_traversal_duplicate_and_symbolic_link_never_verify(self):
        catalog = reader()
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            def duplicate(ts):
                ts.addfile(tarfile.TarInfo("VERSION"))
            def traversal(ts):
                ts.addfile(tarfile.TarInfo("./../escape"))
            def link(ts):
                t=tarfile.TarInfo("./linked")
                t.type,t.linkname=tarfile.SYMTYPE,"ghost_ledger"
                ts.addfile(t)
            for n,extra in enumerate((duplicate,traversal,link),1):
                build=f"rewind-lan-{n}"
                _,_,pin=pair(root,build,extra=extra)
                self.assertEqual(catalog.Catalogue(root=root,pins={build:pin}).row(build)["status"],"invalid")

    def test_missing_mode_arch_and_hardlink_are_distinct(self):
        catalog=reader()
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            a,archive,pin=pair(root,"rewind-lan-10")
            read=catalog.Catalogue(root=root,pins={a.name:pin})
            archive.unlink()
            self.assertEqual(read.row(a.name)["status"],"missing-archive")
            archive.write_bytes(b"not an archive")
            a.unlink()
            self.assertEqual(read.row("rewind-lan-10")["status"],"missing-binary")
            other=ELF[:18]+b"\xb7\x00"+ELF[20:]
            a.write_bytes(other)
            a.chmod(0o755)
            self.assertEqual(read.row(a.name)["status"],"unsupported")
            a.write_bytes(ELF)
            os.link(a,a.with_name("not-numbered"))
            self.assertEqual(read.row(a.name)["status"],"invalid")

    def test_consistency_does_not_authorize_and_pin_cannot_be_overridden(self):
        catalog=reader()
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            binary,archive,pin=pair(root,"rewind-lan-18")
            reader_=catalog.Catalogue(root=root,pins={})
            self.assertEqual(reader_.row(binary.name)["status"],"consistent")
            with self.assertRaises(catalog.Refusal):
                with reader_.verified_build(binary.name):
                    self.fail("a matching internal manifest alone authorized execution")
            if hasattr(os,"memfd_create"):
                import fcntl
                with reader_.verified_build(binary.name,pin[0]) as (fd,row):
                    self.assertEqual(row["evidence"],"supplied-binary")
                    self.assertTrue(fcntl.fcntl(fd,fcntl.F_GET_SEALS)&fcntl.F_SEAL_WRITE)
                    self.assertEqual(os.read(fd,len(ELF)),ELF)
                    with self.assertRaises(PermissionError):
                        os.pwrite(fd,b"X",0)
            wrong=("0"*64,pin[1],pin[2])
            with self.assertRaises(catalog.Refusal):
                with catalog.Catalogue(root=root,pins={binary.name:wrong}).verified_build(binary.name,pin[0]):
                    self.fail("a supplied digest overrode the original release pin")


if __name__ == "__main__":
    unittest.main()
