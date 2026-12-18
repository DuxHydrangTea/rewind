#!/usr/bin/env python3
"""Offline release catalogue and explicitly verified named-profile launcher."""
import argparse
import contextlib
import fcntl
import hmac
import json
import os
from pathlib import Path
import re
import sys

sys.dont_write_bytecode = True

from rewind_profile_fs import Refusal, absolute, absolute_dir, directory, fingerprint, lstat
from rewind_profiles import BUILD, GAME_DIR, build_tag, default_vault
from rewind_release_pins import RELEASE_PINS
from rewind_version_files import (
    ARCHIVE_CAP, BINARY_CAP, DATA_LIMIT, Bad, build_markers, bundle_stream,
    content, leaf, leaf_bytes, manifest, regular_elf, unchanged,
)

SUFFIX = "-linux-x86_64.tar.gz"
LIST_LIMIT = 64
DIR_LIMIT = 4096
SCAN_BYTES = 512 * 1024**2
HEX64 = re.compile(r"[0-9a-f]{64}",re.ASCII)


def row_new(build, mode):
    return {
        "build":build,"round":int(build.rsplit("-",1)[1]),"mode":mode,
        "status":"unknown","detail":"no-release-evidence","evidence":"none",
        "binary_sha256":None,"archive_sha256":None,"source_tree":None,
        "binary_bytes":None,"archive_bytes":None,
    }


@contextlib.contextmanager
def optional_dir(parent, name):
    with contextlib.ExitStack() as stack:
        try:
            fd=stack.enter_context(directory(parent,name))
        except FileNotFoundError:
            fd=None
        yield fd


def exists(parent, name):
    try:
        lstat(parent,name)
    except FileNotFoundError:
        return False
    return True


class Catalogue:
    def __init__(self, root=GAME_DIR, *, pins=None):
        self.root=absolute(str(Path(root).absolute()))
        self._pins=RELEASE_PINS if pins is None else pins

    def rows(self):
        with absolute_dir(self.root) as root, optional_dir(root,"dist") as dist:
            names=set()
            if dist is not None:
                with os.scandir(dist) as listing:
                    for i,item in enumerate(listing):
                        if i>=DIR_LIMIT:
                            raise Refusal("Too many dist entries; catalogue scan refused.")
                        k=item.name.removesuffix(SUFFIX)
                        if BUILD.fullmatch(k):
                            names.add(k)
                        if len(names)>LIST_LIMIT:
                            raise Refusal("Too many numbered releases; catalogue scan refused.")
            if not names:
                k=self._package_build(root)
                names={k} if k else set()
            rows=[]
            used=0
            for k in sorted(names,key=lambda s:int(s.rsplit("-",1)[1])):
                with self._inspect(root,dist,k) as (row,_,_):
                    used+=(row["archive_bytes"] or 0)+(row["binary_bytes"] or 0)
                    if used>SCAN_BYTES:
                        raise Refusal("The total catalogue scan exceeds its size limit.")
                    rows.append(row)
            return tuple(rows)

    def row(self, build):
        build=build_tag(build)
        with (absolute_dir(self.root) as root, optional_dir(root,"dist") as dist,
              self._inspect(root,dist,build) as (row,_,_)):
            return row

    @staticmethod
    def _package_build(root):
        if not exists(root,"BUILD_SOURCE_TREE") or not exists(root,"VERSION"):
            return None
        try:
            val=leaf_bytes(root,"VERSION",DATA_LIMIT["VERSION"]).decode("ascii")
            return val[:-1] if val.endswith("\n") and BUILD.fullmatch(val[:-1]) else None
        except (OSError,UnicodeError,Bad):
            return None

    @contextlib.contextmanager
    def _inspect(self,root,dist,build):
        pin=self._pins.get(build)
        local=dist is not None and (exists(dist,build) or exists(dist,build+SUFFIX))
        package=not local and self._package_build(root)==build
        mode="package" if package else "dist"
        row=row_new(build,mode)
        binary,archive,witness=None,None,()
        fbin,farc=None,None
        parent,name=(root,"ghost_ledger") if package else (dist,build)
        with contextlib.ExitStack() as stack:
            try:
                if parent is not None and exists(parent,name):
                    binary=stack.enter_context(leaf(parent,name,BINARY_CAP))
                    fbin,bi=binary
                    row["binary_bytes"]=bi.st_size
                    regular_elf(fbin,bi)
                    row["binary_sha256"]=content(fbin,bi.st_size)
                if not package:
                    if dist is not None and exists(dist,build+SUFFIX):
                        archive=stack.enter_context(leaf(dist,build+SUFFIX,ARCHIVE_CAP))
                        farc,ai=archive
                        row["archive_bytes"]=ai.st_size
                        row["archive_sha256"]=content(farc,ai.st_size)
                    if binary is None:
                        raise Bad("missing-binary","numbered-executable-not-present")
                    if archive is None:
                        raise Bad("missing-archive","numbered-archive-not-present")
                    if pin and (row["binary_sha256"],row["archive_sha256"])!=pin[:2]:
                        raise Bad("mismatch","does-not-match-pinned-release-digests")
                    meta=bundle_stream(farc,build,permit_historical_mode=bool(pin and row["round"]<=12))
                    unchanged(dist,build+SUFFIX,farc,ai)
                    if meta["binary_sha256"]!=row["binary_sha256"]:
                        raise Bad("mismatch","archive-elf-and-numbered-elf-differ")
                    row["source_tree"]=meta["source_tree"]
                    witness=(fingerprint(bi),fingerprint(ai))
                else:
                    if binary is None:
                        raise Bad("missing-binary","packaged-executable-not-present")
                    try:
                        markers={key:leaf_bytes(root,key,max_n) for key,max_n in DATA_LIMIT.items()}
                    except FileNotFoundError:
                        raise Bad("unknown","incomplete-package-markers") from None
                    tree=build_markers(markers,build)
                    sums=manifest(markers["SHA256SUMS"])
                    import hashlib
                    expected={k:hashlib.sha256(markers[k]).hexdigest() for k in ("VERSION","BUILD_SOURCE_TREE")}
                    expected["ghost_ledger"]=row["binary_sha256"]
                    if any(sums.get(k)!=v for k,v in expected.items()):
                        raise Bad("mismatch","packaged-elf-or-markers-do-not-match")
                    row["source_tree"]=tree
                    witness=(fingerprint(bi),)
                if pin:
                    if (row["binary_sha256"],row["source_tree"])!=(pin[0],pin[2]):
                        raise Bad("mismatch","pinned-release-elf-or-tree-does-not-match")
                    row.update(status="verified",evidence="release-pin",detail="pinned-package" if package else "pinned-pair")
                else:
                    row.update(status="consistent",evidence="manifest-only",detail="package-elf-and-markers-only" if package else "checksums-match-not-authentication")
                unchanged(parent,name,fbin,bi)
            except Bad as err:
                row.update(status=err.code,detail=err.detail,source_tree=None,evidence="none")
            except (OSError,Refusal):
                row.update(status="invalid",detail="unreadable-or-unsafe-release",source_tree=None,evidence="none")
            # Failed acquisition returns observation only; never pass the fd.
            ok=row["status"] in ("verified","consistent")
            yield row,(parent,name,fbin,bi) if ok else None,witness

    @staticmethod
    def _authorize(row, expect):
        if expect is not None and not HEX64.fullmatch(expect):
            raise Refusal("Expected binary SHA-256 must be 64 lowercase hexadecimal digits.")
        if row["status"]=="verified":
            if expect is not None and not hmac.compare_digest(row["binary_sha256"],expect):
                raise Refusal("The supplied SHA-256 does not match the pinned binary.")
        elif row["status"]=="consistent" and expect is not None:
            if not hmac.compare_digest(row["binary_sha256"],expect):
                raise Refusal("The supplied SHA-256 does not match the selected binary.")
            row.update(status="verified",evidence="supplied-binary",detail="supplied-elf-pin-only")
        elif row["status"]=="consistent":
            raise Refusal("Checksums are internally consistent, not independently verified. Supply a previously trusted --expect-binary SHA-256 to launch.")
        else:
            raise Refusal(f"Cannot use {row['build']}: {row['status']} ({row['detail']}).")

    @contextlib.contextmanager
    def checked(self,build, expect_binary=None):
        build=build_tag(build)
        with (absolute_dir(self.root) as root, optional_dir(root,"dist") as dist,
              self._inspect(root,dist,build) as (row, opened, witness)):
            self._authorize(row, expect_binary)
            yield row, opened, witness
            if opened is not None:
                unchanged(*opened)

    @contextlib.contextmanager
    def sealed_selection(self,build,expect_binary=None):
        if not hasattr(os,"memfd_create") or not hasattr(fcntl,"F_ADD_SEALS"):
            raise Refusal("Verified launch needs Linux sealed file descriptors.")
        sealed=None
        try:
            with self.checked(build,expect_binary) as (row,opened,witness):
                parent,name,fd,st=opened
                sealed=os.memfd_create("rewind-numbered-release",os.MFD_CLOEXEC|os.MFD_ALLOW_SEALING)
                if content(fd,st.st_size,copy_to=sealed)!=row["binary_sha256"]:
                    raise Refusal("The executable changed while preparing the launch.")
                unchanged(parent,name,fd,st)
                os.fchmod(sealed,0o500)
                fcntl.fcntl(sealed,fcntl.F_ADD_SEALS,fcntl.F_SEAL_WRITE|fcntl.F_SEAL_GROW|
                            fcntl.F_SEAL_SHRINK|fcntl.F_SEAL_SEAL)
                os.lseek(sealed,0,os.SEEK_SET)
            yield sealed,row,witness
        finally:
            if sealed is not None:
                os.close(sealed)

    @contextlib.contextmanager
    def verified_build(self,build,expect_binary=None):
        """A private immutable descriptor of the accepted bytes, not a live filename."""
        with self.sealed_selection(build,expect_binary) as (sealed,row,_):
            yield sealed,row

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--root",type=Path,default=GAME_DIR,help="repository or already extracted package")
    p.add_argument("--vault",type=Path,help="private named-profile vault (launch commands only)")
    sub=p.add_subparsers(dest="action",required=True)
    listing=sub.add_parser("list",help="read-only; never run a build")
    display=listing.add_mutually_exclusive_group()
    display.add_argument("--json",action="store_true")
    display.add_argument("--ui",action="store_true",help="bounded observation sheet for the in-game catalogue")
    for action in ("preview","launch"):
        c=sub.add_parser(action)
        c.add_argument("build")
        c.add_argument("--profile",required=True)
        c.add_argument("--new",action="store_true",help="explicitly create a new isolated profile on confirmed launch")
        c.add_argument("--expect-binary",help="independently trusted binary SHA-256 for an unpinned release")
        if action=="preview":
            c.add_argument("--json",action="store_true",help="preview is always JSON for exact token copying")
        if action=="launch":
            c.add_argument("--confirm",required=True,help="exact token from the same unchanged preview")
    args=p.parse_args()
    try:
        cat=Catalogue(args.root)
        if args.action=="list":
            rows=cat.rows()
            if args.ui:
                print("REWIND_VERSIONS\t1")
                for row in rows:
                    print(f"{row['round']}\t{row['status']}\t{row['mode']}")
            elif args.json:
                print(json.dumps({"schema":1,"rows":rows},sort_keys=True))
            else:
                for row in rows:
                    print(f"{row['build']}\t{row['status']}\t{row['detail']}")
                print("Catalogue only. Checksums are not publisher signatures. See preview before launch.")
            return 0
        from rewind_version_launch import preview,launch_confirmed
        vault=default_vault() if args.vault is None else absolute(str(args.vault))
        if args.action=="preview":
            print(json.dumps(preview(cat,vault,args.profile,args.build,args.new,args.expect_binary),sort_keys=True))
            return 0
        return launch_confirmed(cat,vault,args.profile,args.build,args.new,args.expect_binary,args.confirm)
    except (Refusal,Bad,OSError,ValueError) as exc:
        # Nothing came from a filename or stdout of a probed build.
        if not isinstance(exc,(Refusal,Bad)):
            exc="Could not safely read this release or profile path."
        print("Refused:",exc,file=sys.stderr)
        return 2


if __name__=="__main__":
    sys.exit(main())
