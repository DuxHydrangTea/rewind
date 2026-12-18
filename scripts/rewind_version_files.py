"""Bounded, read-only Linux ELF and flat ustar verification (no extraction)."""
import contextlib
import gzip
import hashlib
import os
import re
import stat
import struct
import zlib

from rewind_profile_fs import RO, fingerprint, lstat

BINARY_CAP = 32 * 1024**2
ARCHIVE_CAP = 32 * 1024**2
UNPACKED_CAP = 48 * 1024**2
MANIFEST_CAP = 256 * 1024
MEMBER_CAP = 1024
BLOCK = 512
CHUNK = 128 * 1024
DATA_LIMIT = {"VERSION": 96, "BUILD_SOURCE_TREE": 64, "SHA256SUMS": MANIFEST_CAP}
PATH_PART = re.compile(r"[a-zA-Z0-9_.-]{1,180}", re.ASCII)
HEX = re.compile(rb"[0-9a-f]{64}")


class Bad(RuntimeError):
    def __init__(self, code, detail):
        self.code, self.detail = code, detail
        super().__init__(detail)


@contextlib.contextmanager
def leaf(parent, name, maximum):
    s = lstat(parent, name)
    if (not stat.S_ISREG(s.st_mode) or s.st_nlink != 1 or s.st_uid not in (0, os.geteuid())
        or not 0 < s.st_size <= maximum):
        raise Bad("invalid", "unsafe-file-type-owner-link-or-size")
    try:
        fd = os.open(name, RO | getattr(os, "O_NOATIME", 0), dir_fd=parent)
    except PermissionError:
        fd = os.open(name, RO, dir_fd=parent)
    try:
        unchanged(parent, name, fd, s)
        yield fd, s
        unchanged(parent, name, fd, s)
    finally:
        os.close(fd)


def unchanged(parent, name, fd, initial):
    expect = fingerprint(initial)
    if fingerprint(os.fstat(fd)) != expect or fingerprint(lstat(parent, name)) != expect:
        raise Bad("invalid", "file-changed-during-check")


def content(fd, count, *, copy_to=None):
    sha = hashlib.sha256()
    offset = 0
    while offset < count:
        b = os.pread(fd, min(CHUNK, count-offset), offset)
        if not b:
            raise Bad("invalid", "early-file-end")
        sha.update(b)
        offset += len(b)
        if copy_to is not None:
            block = memoryview(b)
            while block:
                n = os.write(copy_to, block)
                block = block[n:]
    if os.pread(fd, 1, count):
        raise Bad("invalid", "unexpected-file-tail")
    return sha.hexdigest()


def elf_check(prefix, size):
    if len(prefix)<64 or prefix[:4]!=b"\x7fELF":
        raise Bad("invalid", "not-an-elf-file")
    if (prefix[4:7]!=b"\x02\x01\x01" or prefix[7] not in (0,3) or
        prefix[18:20]!=b"\x3e\x00"):
        raise Bad("unsupported", "not-linux-x86-64-elf")
    e_type,_,abi,entry,phoff,_,_,ehsize,phe,phn,*_=struct.unpack_from("<HHIQQQIHHHHHH",prefix,16)
    if (e_type not in (2,3) or abi!=1 or ehsize!=64 or phe!=56 or not 1<=phn<=128
        or not 64<=phoff or phoff+56*phn>min(len(prefix),size)):
        raise Bad("invalid", "malformed-elf-program-headers")
    executes=False
    for i in range(phn):
        typ,flags,off,vaddr,_,filesz,memsz,_=struct.unpack_from("<IIQQQQQQ",prefix,phoff+i*56)
        if typ==1:
            if filesz>memsz or off+filesz>size:
                raise Bad("invalid", "bad-elf-load-range")
            executes |= bool(flags&1 and filesz and vaddr<=entry<vaddr+filesz)
    if not executes:
        raise Bad("invalid", "elf-has-no-executable-entry")


def regular_elf(fd, info):
    if info.st_mode & 0o7022 or not info.st_mode & 0o100:
        raise Bad("invalid","unsafe-executable-mode")
    elf_check(os.pread(fd, 16*1024, 0), info.st_size)


def leaf_bytes(parent, name, maximum):
    with leaf(parent, name, maximum) as (fd, info):
        data = os.pread(fd, info.st_size+1, 0)
        if len(data)!=info.st_size:
            raise Bad("invalid", "file-changed-during-read")
        return data


def safe_name(wire):
    try:
        name=wire.decode("ascii")
    except UnicodeError:
        raise Bad("invalid","archive-name-not-ascii") from None
    if name.startswith("./"):
        name=name[2:]
    parts=name.split("/")
    if len(name)>512 or not 1<=len(parts)<=16 or any(not PATH_PART.fullmatch(p) or p in (".","..") for p in parts):
        raise Bad("invalid","unsafe-archive-path")
    return name


def c_string(data):
    value,sep,pad=data.partition(b"\0")
    if sep and any(pad):
        raise Bad("invalid","noncanonical-tar-string")
    return value


def octal(data):
    wire=data.rstrip(b"\0 ").lstrip(b" ")
    if not wire or len(wire)>12 or any(c<48 or c>55 for c in wire):
        raise Bad("invalid","noncanonical-tar-number")
    return int(wire,8)


def manifest(data):
    if not data or not data.endswith(b"\n"):
        raise Bad("invalid","invalid-checksum-manifest")
    result={}
    for row in data.splitlines():
        if len(result)>=MEMBER_CAP or len(row)<67 or not HEX.fullmatch(row[:64]) or row[64:66] not in (b"  ",b" *"):
            raise Bad("invalid","invalid-checksum-manifest")
        name=safe_name(row[66:])
        if name=="SHA256SUMS" or name in result:
            raise Bad("invalid","duplicate-manifest-path")
        result[name]=row[:64].decode("ascii")
    return result


def build_markers(markers, build):
    ver, tree=markers["VERSION"],markers["BUILD_SOURCE_TREE"]
    if ver!=(build+"\n").encode("ascii"):
        raise Bad("mismatch","embedded-version-does-not-match-name")
    if not re.fullmatch(rb"[a-f0-9]{40}\n",tree):
        raise Bad("invalid","invalid-source-tree-marker")
    return tree[:-1].decode("ascii")


def bundle_stream(fd, build, *, permit_historical_mode=False):
    """Read a bounded gzip/ustar file descriptor. Reject metadata extensions,
    links, traversal, duplicates and padding/ownership surprises before trust."""
    os.lseek(fd,0,os.SEEK_SET)
    total=0
    hashes,markers={},{}
    directories=set()
    prefix=None
    binary_count,binary_mode=0,0
    with os.fdopen(os.dup(fd),"rb") as raw, gzip.GzipFile(fileobj=raw) as z:
        def read(n, exact=True):
            nonlocal total
            if total+n>UNPACKED_CAP:
                raise Bad("invalid","archive-expansion-cap")
            blob=z.read(n)
            total+=len(blob)
            if exact and len(blob)!=n:
                raise Bad("invalid","truncated-tar-body")
            return blob

        try:
            while True:
                head=read(BLOCK)
                if head==b"\0"*BLOCK:
                    if read(BLOCK)!=b"\0"*BLOCK or any(read(10241,False)) or read(1,False):
                        raise Bad("invalid","invalid-tar-trailer")
                    break
                kind=head[156]
                historical_dir=permit_historical_mode and kind==ord("5")
                if (head[257:265] not in (b"ustar\x0000",b"ustar  \x00") or
                    (kind not in (0,ord("0")) and not historical_dir) or any(head[157:257]) or
                    sum(head[:148])+8*32+sum(head[156:])!=octal(head[148:156])):
                    raise Bad("invalid","unsupported-or-damaged-tar-member")
                p=c_string(head[345:500]) if head[257:265]==b"ustar\x0000" else b""
                n=c_string(head[:100])
                wire=p+b"/"+n if p else n
                mode,count=octal(head[100:108]),octal(head[124:136])
                if historical_dir:
                    # Only already pinned legacy archives used explicit directories.
                    # Root "./" is valid once, no directory can hide payload or collide.
                    name="" if wire==b"./" else safe_name(wire.removesuffix(b"/"))
                    if count!=0 or mode&0o7000 or name in directories or name in hashes or len(directories)>=MEMBER_CAP:
                        raise Bad("invalid","unsafe-or-duplicate-legacy-directory")
                    directories.add(name)
                    continue
                name=safe_name(wire)
                if name in hashes or name in directories or len(hashes)>=MEMBER_CAP:
                    raise Bad("invalid","duplicate-or-too-many-members")
                if mode&0o7000 or count>DATA_LIMIT.get(name,BINARY_CAP):
                    raise Bad("invalid","archive-member-mode-or-size")
                if name=="ghost_ledger":
                    binary_count,binary_mode=count,mode
                sha=hashlib.sha256()
                front=b""
                left=count
                while left:
                    data=read(min(left,CHUNK))
                    sha.update(data)
                    if name in DATA_LIMIT:
                        front+=data
                    elif name=="ghost_ledger" and not front:
                        front=data[:16*1024]
                    left-=len(data)
                hashes[name]=sha.hexdigest()
                if name in DATA_LIMIT:
                    markers[name]=front
                if name=="ghost_ledger":
                    prefix=front
                if any(read((-count)%BLOCK)):
                    raise Bad("invalid","nonzero-member-padding")
        except (EOFError, gzip.BadGzipFile, zlib.error, OSError):
            raise Bad("invalid","invalid-gzip-or-tar") from None
    # No regular leaf may also be an ancestor, even though this reader
    # doesn't extract. It would make the manifest ambiguous to other tools.
    for name in hashes.keys() | directories:
        parts=name.split("/")
        if any("/".join(parts[:i]) in hashes for i in range(1,len(parts))):
            raise Bad("invalid","regular-archive-member-is-an-ancestor")
    if not set(DATA_LIMIT)<=set(markers) or prefix is None:
        raise Bad("unknown","incomplete-manifest-or-binary")
    declared=manifest(markers["SHA256SUMS"])
    hashes.pop("SHA256SUMS")
    if hashes!=declared:
        raise Bad("mismatch","archive-manifest-checksum-or-membership")
    tree=build_markers(markers, build)
    if (not binary_mode & 0o100 or binary_mode & 0o002 or
        binary_mode & 0o020 and not permit_historical_mode):
        raise Bad("invalid","unsafe-archived-executable-mode")
    elf_check(prefix,binary_count)
    return {"binary_sha256":hashes["ghost_ledger"],"source_tree":tree}
