"""Linux descriptor-relative filesystem primitives for the opt-in profile tool."""
import contextlib
import ctypes
import errno
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import stat

DIR = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC
RO = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC
CREATE = os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_WRONLY | os.O_CLOEXEC
MAX_ITEM = 64 * 1024**2
MAX_TOTAL = 512 * 1024**2
MAX_COUNT = 4096
MAX_MANIFEST = 2 * 1024**2
MAX_DEPTH = 24
ORDER = re.compile(r"[0-9a-f]{64}")


class Refusal(RuntimeError):
    """A validation error; no staged directory was published."""


def relative(value):
    if type(value) is not str:
        raise Refusal("Snapshot path is not a string.")
    try:
        wire = value.encode("utf-8", errors="strict")
    except UnicodeError:
        raise Refusal("Paths must be valid UTF-8.") from None
    limbs = value.split("/")
    if (not wire or len(wire) > 1024 or len(limbs) > MAX_DEPTH
            or any(part in ("", ".", "..") for part in limbs)
            or any(len(part.encode("utf-8")) > 255 for part in limbs)
            or any(ord(c) < 32 or c in "\\\x7f" for c in value)):
        raise Refusal("Unsafe or overlong profile-relative path.")
    return limbs


def absolute(value):
    if not value.startswith("/") or value.startswith("//") or value == "/":
        raise Refusal("Select an absolute path other than filesystem root.")
    return Path("/" + "/".join(relative(value[1:])))


def same(left, right):
    return (left.st_dev, left.st_ino) == (right.st_dev, right.st_ino)


def fingerprint(s):
    return (s.st_dev, s.st_ino, s.st_mode, s.st_nlink, s.st_size, s.st_mtime_ns, s.st_ctime_ns)


def lstat(parent, name):
    return os.stat(name, dir_fd=parent, follow_symlinks=False)


def matches(parent, name, fd):
    if not same(lstat(parent, name), os.fstat(fd)):
        raise Refusal("Directory or file changed while it was being used.")


def private_dir(fd):
    s = os.fstat(fd)
    if s.st_uid != os.geteuid() or s.st_mode & 0o077:
        raise Refusal("Managed directories must be owned by you and private (mode 0700).")


@contextlib.contextmanager
def directory(parent, name, *, create=False, private=False):
    if create:
        try:
            os.mkdir(name, mode=0o700, dir_fd=parent)
            os.fsync(parent)
        except FileExistsError:
            pass
    fd = os.open(name, DIR, dir_fd=parent)
    try:
        matches(parent, name, fd)
        if private:
            private_dir(fd)
        yield fd
        matches(parent, name, fd)
    finally:
        os.close(fd)


@contextlib.contextmanager
def absolute_dir(path, *, create=False, private=False):
    with contextlib.ExitStack() as stack:
        root = os.open("/", DIR)
        stack.callback(os.close, root)
        for part in path.parts[1:]:
            root = stack.enter_context(directory(root, part, create=create))
        if private:
            private_dir(root)
        yield root


@contextlib.contextmanager
def path_parent(root, relpath):
    parts = relative(relpath)
    with contextlib.ExitStack() as stack:
        for part in parts[:-1]:
            root = stack.enter_context(directory(root, part))
        yield root, parts[-1]


def valid_regular(info, maximum):
    if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
        raise Refusal("Only regular files without links may be used.")
    if not 0 <= info.st_size <= maximum:
        raise Refusal("A file exceeds the permitted size.")


@contextlib.contextmanager
def regular(parent, name, maximum):
    initial = lstat(parent, name)
    valid_regular(initial, maximum)
    fd = os.open(name, RO, dir_fd=parent)
    try:
        info = os.fstat(fd)
        valid_regular(info, maximum)
        if fingerprint(initial) != fingerprint(info):
            raise Refusal("A file changed before it could be read.")
        yield fd, info
        if (fingerprint(os.fstat(fd)) != fingerprint(info)
                or fingerprint(lstat(parent, name)) != fingerprint(info)):
            raise Refusal("A file changed while being read.")
    finally:
        os.close(fd)


def read_small(root, relpath, maximum, expected=None):
    with path_parent(root, relpath) as (parent, name), regular(parent, name, maximum) as (fd, info):
        if expected is not None and fingerprint(info) != expected:
            raise Refusal("A profile file changed after inspection.")
        with os.fdopen(os.dup(fd), "rb") as file:
            payload = file.read(maximum + 1)
        if len(payload) != info.st_size:
            raise Refusal("File length changed while being read.")
        return payload


def bounded_json(raw):
    def object_pairs(pairs):
        obj = dict(pairs)
        if len(obj) != len(pairs):
            raise Refusal("JSON contains duplicate field names.")
        return obj

    def reject_constants(_):
        raise Refusal("JSON contains an invalid numeric value.")

    try:
        return json.loads(raw.decode("utf-8", errors="strict"),
                          object_pairs_hook=object_pairs, parse_constant=reject_constants)
    except (UnicodeError, ValueError, RecursionError):
        raise Refusal("Invalid UTF-8 or JSON document.") from None


def json_bytes(data):
    return (json.dumps(data, ensure_ascii=False, sort_keys=True, separators=(",", ":")) + "\n").encode("utf-8")


def write_new(parent, name, payload):
    fd = os.open(name, CREATE, 0o600, dir_fd=parent)
    with os.fdopen(fd, "wb") as file:
        file.write(payload)
        file.flush()
        os.fsync(file.fileno())


def scan_tree(root):
    """Inventory and fingerprints only; never opens file contents."""
    dirs, files = {}, {}
    total = 0
    device = os.fstat(root).st_dev

    def visit(current, prefix):
        nonlocal total
        before = fingerprint(os.fstat(current))
        with os.scandir(current) as entries:
            for entry in entries:
                relpath = prefix + entry.name
                relative(relpath)
                if len(dirs) + len(files) >= MAX_COUNT:
                    raise Refusal("Too many profile files or directories.")
                info = entry.stat(follow_symlinks=False)
                if info.st_dev != device:
                    raise Refusal("A mounted filesystem inside the profile is outside this copy.")
                if stat.S_ISDIR(info.st_mode):
                    dirs[relpath] = fingerprint(info)
                    with directory(current, entry.name) as child:
                        if fingerprint(os.fstat(child)) != dirs[relpath]:
                            raise Refusal("Profile changed during inspection.")
                        visit(child, relpath + "/")
                else:
                    valid_regular(info, MAX_ITEM)
                    total += info.st_size
                    if total > MAX_TOTAL:
                        raise Refusal("Profile exceeds the total size limit.")
                    files[relpath] = fingerprint(info)
        if fingerprint(os.fstat(current)) != before:
            raise Refusal("Profile changed during inspection.")

    visit(root, "")
    return dirs, files


def make_tree(root, dirs):
    for rel in sorted(dirs, key=lambda path: (path.count("/"), path)):
        with path_parent(root, rel) as (parent, leaf):
            with directory(parent, leaf, create=True, private=True):
                pass


def transfer(source, target, rel, expected):
    """Hash a proven regular file and, if requested, stream an exact private copy."""
    with (path_parent(source, rel) as (src_parent, src_leaf),
          regular(src_parent, src_leaf, MAX_ITEM) as (fd, info),
          contextlib.ExitStack() as stack):
        if fingerprint(info) != expected:
            raise Refusal("A profile file changed during the operation.")
        src = stack.enter_context(os.fdopen(os.dup(fd), "rb"))
        dest = None
        if target is not None:
            dst_parent, dst_leaf = stack.enter_context(path_parent(target, rel))
            out = os.open(dst_leaf, CREATE, 0o600, dir_fd=dst_parent)
            dest = stack.enter_context(os.fdopen(out, "wb"))
        digest = hashlib.sha256()
        remaining = info.st_size
        while remaining:
            block = src.read(min(1024**2, remaining))
            if not block:
                raise Refusal("A profile file ended unexpectedly.")
            remaining -= len(block)
            digest.update(block)
            if dest is not None:
                dest.write(block)
        if src.read(1):
            raise Refusal("A profile file grew during the operation.")
        if dest is not None:
            dest.flush()
            os.fsync(dest.fileno())
            os.fsync(dst_parent)
        return digest.hexdigest()


def require_new(parent, name):
    try:
        lstat(parent, name)
    except FileNotFoundError:
        return
    raise Refusal("Destination already exists; no file was replaced.")


def publish(parent, stage, final):
    # renameat2 provides no-clobber commit even if final appears after preflight.
    try:
        rename = ctypes.CDLL(None, use_errno=True).renameat2
    except AttributeError:
        raise Refusal("Atomic no-replace rename is not available on this system.") from None
    rename.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint]
    rename.restype = ctypes.c_int
    if rename(parent, stage.encode(), parent, final.encode(), 1):  # RENAME_NOREPLACE
        err = ctypes.get_errno()
        if err == errno.EEXIST:
            raise Refusal("Destination already exists; no file was replaced.")
        if err in {errno.EINVAL, errno.ENOSYS, errno.EOPNOTSUPP}:
            raise Refusal("This filesystem does not support atomic no-replace rename.")
        raise OSError(err, os.strerror(err))
    os.fsync(parent)


@contextlib.contextmanager
def stage_for(parent, name):
    require_new(parent, name)
    stage = ".pending-" + secrets.token_hex(12)
    # mkdir exclusive; never reuse leftovers, even if interruption was SIGKILL.
    os.mkdir(stage, mode=0o700, dir_fd=parent)
    root = os.open(stage, DIR, dir_fd=parent)
    committed = False
    try:
        private_dir(root)
        yield root
        os.fsync(root)
        matches(parent, stage, root)
        publish(parent, stage, name)
        committed = True
    finally:
        try:
            if not committed:
                try:
                    matches(parent, stage, root)
                except (FileNotFoundError, Refusal):
                    pass
                else:
                    shutil.rmtree(stage, dir_fd=parent)
                    os.fsync(parent)
        finally:
            os.close(root)
