#!/usr/bin/env python3
"""Explicit, local-only named profiles and immutable snapshots for Rewind (Linux)."""
import argparse
import contextlib
import fcntl
import hashlib
import os
from pathlib import Path
import re
import stat
import subprocess
import sys

sys.dont_write_bytecode = True

from rewind_profile_fs import (
    MAX_COUNT, MAX_ITEM, MAX_MANIFEST, MAX_TOTAL, ORDER, RO, Refusal,
    absolute, absolute_dir, bounded_json, directory, fingerprint, json_bytes,
    lstat, make_tree, matches, read_small, regular, relative,
    require_new, scan_tree, stage_for, transfer, write_new,
)

GAME_DIR = Path(__file__).absolute().parent.parent
SLUG = re.compile(r"[a-z0-9][a-z0-9-]{0,47}")
BUILD = re.compile(r"rewind-lan-[1-9][0-9]{0,3}")
GROUPS = {"replays", "archives", "stats", "settings"}
PROFILE_KIND = {"named", "snapshot", "recovery"}
FORMAT = "rewind-profile-snapshot"
XDG = {"XDG_CONFIG_HOME": "config", "XDG_DATA_HOME": "data",
       "XDG_CACHE_HOME": "cache", "XDG_STATE_HOME": "state"}


def slug(value):
    if type(value) is not str or not SLUG.fullmatch(value):
        raise Refusal("Profile and snapshot names must be 1–48 lowercase ASCII letters, digits or hyphens, starting with a letter or digit.")
    return value


def build_tag(value):
    if type(value) is not str or not BUILD.fullmatch(value):
        raise Refusal("Select a numbered build, for example rewind-lan-6.")
    return value


def optional_build(value):
    return build_tag(value) if value is not None else None


def base_directory(variable, fallback):
    return absolute(os.environ.get(variable) or str(Path.home() / fallback))


def default_vault():
    return base_directory("XDG_DATA_HOME", ".local/share") / "rewind-ghost-ledger"


def direct_save():
    override = os.environ.get("REWIND_SAVE_DIR")
    if override is not None:
        if not override:
            raise Refusal("The direct game is configured without saving.")
        return absolute(override)
    return base_directory("XDG_CONFIG_HOME", ".config") / "rewind-ghost-ledger"


@contextlib.contextmanager
def shelf(vault, kind, create=False):
    with (absolute_dir(vault, create=create, private=True) as base,
          directory(base, kind, create=create, private=True) as section):
        yield section


def profile_meta(root):
    data = bounded_json(read_small(root, "profile.json", 4096))
    if (type(data) is not dict or set(data) != {"version", "kind", "build"}
        or type(data["version"]) is not int or data["version"] != 1
        or type(data["kind"]) is not str or data["kind"] not in PROFILE_KIND):
        raise Refusal("Invalid managed profile metadata.")
    optional_build(data["build"])
    return data


def new_profile(root, kind):
    write_new(root, "profile.json", json_bytes({"version": 1, "kind": kind, "build": None}))
    write_new(root, "lock", b"")
    with directory(root, "xdg", create=True, private=True) as custom:
        for section in XDG.values():
            with directory(custom, section, create=True, private=True):
                pass
    with (directory(root, "save", create=True, private=True),
          directory(root, "exports", create=True, private=True)):
        pass


@contextlib.contextmanager
def profile_lock(root):
    # Existing zero-byte lock. Open only after lstat so a FIFO can't block.
    initial = lstat(root, "lock")
    if (not stat.S_ISREG(initial.st_mode) or initial.st_nlink != 1
        or initial.st_uid != os.geteuid() or initial.st_size != 0 or initial.st_mode & 0o077):
        raise Refusal("Invalid profile lock file.")
    lock = os.open("lock", RO, dir_fd=root)
    try:
        if fingerprint(os.fstat(lock)) != fingerprint(initial):
            raise Refusal("Profile lock changed during opening.")
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise Refusal("This profile is in use. Quit its game before continuing.") from None
        matches(root, "lock", lock)
        yield lock
        matches(root, "lock", lock)
        # Do not call LOCK_UN; an inherited lock must remain held if the launcher dies.
    finally:
        os.close(lock)


def bind_profile(root, meta, build):
    prior = meta["build"]
    if prior is not None and prior != build:
        raise Refusal(f"Profile is bound to {prior}. Snapshot and restore to a new profile to try {build}.")
    if prior is None:
        import secrets
        temporary = ".profile-" + secrets.token_hex(12)
        write_new(root, temporary, json_bytes({**meta, "build": build}))
        try:
            os.replace(temporary, "profile.json", src_dir_fd=root, dst_dir_fd=root)
            os.fsync(root)
        finally:
            try:
                os.unlink(temporary, dir_fd=root)
            except FileNotFoundError:
                pass


@contextlib.contextmanager
def binary_for(build):
    """Resolve only shipped numbered paths, or this archive's exact own version."""
    with absolute_dir(absolute(str(GAME_DIR))) as root:
        with contextlib.ExitStack() as stack:
            packaged = False
            try:
                dist = stack.enter_context(directory(root, "dist"))
                binary, info = stack.enter_context(regular(dist, build, MAX_ITEM))
            except FileNotFoundError:
                version = read_small(root, "VERSION", 128).decode("ascii").strip()
                if version != build:
                    raise Refusal(f"This location does not ship {build}.")
                tree = read_small(root, "BUILD_SOURCE_TREE", 128).decode("ascii").strip()
                if not re.fullmatch(r"[0-9a-f]{40}", tree):
                    raise Refusal("Invalid packaged source-tree marker.")
                binary, info = stack.enter_context(regular(root, "ghost_ledger", MAX_ITEM))
                packaged = True
            if info.st_uid != os.geteuid() and info.st_uid != 0:
                raise Refusal("The build must be owned by you or root.")
            if info.st_mode & 0o022 or not info.st_mode & 0o111:
                raise Refusal("The build must be executable and not writable by other users.")
            if packaged:
                manifest = read_small(root, "SHA256SUMS", MAX_MANIFEST).decode("utf-8").splitlines()
                match = [line[:64] for line in manifest if re.fullmatch(r"[0-9a-f]{64} [ *]\./ghost_ledger", line)]
                with os.fdopen(os.dup(binary), "rb") as file:
                    sha = hashlib.file_digest(file, "sha256").hexdigest()
                if match != [sha]:
                    raise Refusal("Packaged executable does not match its checksum.")
            yield binary


def procfd(n):
    return f"/proc/self/fd/{n}"


def launch_environment(verified=False):
    env = os.environ.copy()
    if verified:
        env = {k:v for k,v in env.items() if not k.startswith(("LD_","REWIND_"))}
        if "REWIND_VERSION_CATALOGUE" in os.environ:
            env["REWIND_VERSION_CATALOGUE"] = os.environ["REWIND_VERSION_CATALOGUE"]
    env.pop("REWIND_EDITOR_VERIFY_DIR",None)
    return env


def probe_version(executable,build,env):
    # Version probing cannot access any of the selected profile descriptors.
    try:
        found = subprocess.run([procfd(executable),"--version"],pass_fds=(executable,),
                               env={**env,"REWIND_SAVE_DIR":""},capture_output=True,timeout=5,check=False)
    except subprocess.TimeoutExpired:
        raise Refusal("The selected executable did not answer its version check.") from None
    if found.returncode or found.stdout.split()!=[b"Rewind",build.encode("ascii")]:
        raise Refusal("The selected executable reports a different build.")


def launch(vault, name, build, *, verified_fd=None, profile_guard=None):
    # The catalogue can provide an already validated immutable descriptor.
    # This keeps one managed-profile isolation/lock path for both callers.
    chosen = binary_for(build) if verified_fd is None else contextlib.nullcontext(verified_fd)
    with (shelf(vault, "profiles") as rooms,
          directory(rooms, name, private=True) as root,
          profile_lock(root) as lock, directory(root, "save", private=True) as save,
          chosen as executable):
        meta = profile_meta(root)
        if profile_guard is not None:
            profile_guard(root,save,meta)
        if meta["build"] is not None and meta["build"] != build:
            bind_profile(root, meta, build)  # gives the safe, actionable refusal
        scan_tree(save)
        env = launch_environment(verified_fd is not None)
        args = [procfd(executable)]
        probe_version(executable,build,env)
        with directory(root, "xdg", private=True) as custom:
            with contextlib.ExitStack() as stack:
                copies = {key: stack.enter_context(directory(custom, child, private=True))
                          for key, child in XDG.items()}
                for key, fd in copies.items():
                    env[key] = procfd(fd)
                env.update(REWIND_SAVE_DIR=procfd(save), REWIND_PROFILE_NAME=name,
                           REWIND_PROFILE_KIND=meta["kind"], REWIND_PROFILE_BUILD=build,
                           REWIND_PROFILE_PATH=str(vault / "profiles" / name / "save"))
                bind_profile(root, meta, build)
                # Pin the profile directory, XDG dirs, binary, and lock across child exec.
                scratch = stack.enter_context(directory(root, "exports", create=True, private=True))
                status = subprocess.run(args, pass_fds=(executable, save, lock, scratch, *copies.values()),
                                        cwd=procfd(scratch), env=env, check=False)
                return status.returncode if status.returncode >= 0 else 128 - status.returncode


def read_snapshot(base):
    remaining = {"manifest.json", "save"}
    with os.scandir(base) as contents:
        for item in contents:
            if item.name not in remaining:
                raise Refusal("Snapshot has unexpected top-level entries.")
            remaining.remove(item.name)
    if remaining:
        raise Refusal("Snapshot is missing its manifest or save directory.")
    meta = bounded_json(read_small(base, "manifest.json", MAX_MANIFEST))
    if (type(meta) is not dict
        or set(meta) != {"format", "version", "source", "build", "files", "directories"}
        or meta["format"] != FORMAT or type(meta["version"]) is not int or meta["version"] != 1
        or type(meta["files"]) is not list or type(meta["directories"]) is not list
        or len(meta["files"]) + len(meta["directories"]) > MAX_COUNT):
        raise Refusal("Unrecognized or oversized snapshot manifest.")
    slug(meta["source"])
    optional_build(meta["build"])
    dirs, files = set(), {}
    total = 0
    for name in meta["directories"]:
        relative(name)
        if name in dirs:
            raise Refusal("Directory appears twice in the snapshot manifest.")
        dirs.add(name)
    for item in meta["files"]:
        if type(item) is not dict or set(item) != {"path", "size", "sha256"}:
            raise Refusal("Malformed snapshot file entry.")
        path, size, sha = item["path"], item["size"], item["sha256"]
        relative(path)
        if (path in files or path in dirs or type(size) is not int or not 0 <= size <= MAX_ITEM
            or type(sha) is not str or not ORDER.fullmatch(sha)):
            raise Refusal("Invalid, oversized or duplicate snapshot file entry.")
        files[path] = (size, sha)
        total += size
        if total > MAX_TOTAL:
            raise Refusal("Snapshot exceeds the total size limit.")
    for path in (*dirs, *files):
        if "/" in path and path.rsplit("/", 1)[0] not in dirs:
            raise Refusal("An entry parent directory is missing from the manifest.")
    return dirs, files


def snapshot(source, snapshots, label, name, build):
    dirs, files = scan_tree(source)
    with stage_for(snapshots, label) as stage:
        with directory(stage, "save", create=True, private=True) as target:
            make_tree(target, dirs)
            items = [{"path": rel, "size": files[rel][4],
                      "sha256": transfer(source, target, rel, files[rel])} for rel in sorted(files)]
        if scan_tree(source) != (dirs, files):
            raise Refusal("Profile changed during snapshot. Quit the game and retry.")
        manifest = json_bytes({"format": FORMAT, "version": 1, "source": name,
                               "build": build, "files": items, "directories": sorted(dirs)})
        if len(manifest) > MAX_MANIFEST:
            raise Refusal("Snapshot manifest exceeds the permitted size.")
        write_new(stage, "manifest.json", manifest)
    return len(files)


def restore(vault, label, new_name=None, only=None, preview=False):
    with (shelf(vault, "snapshots") as snapshots,
          directory(snapshots, label, private=True) as stage,
          directory(stage, "save", private=True) as source,
          contextlib.ExitStack() as outputs):
        dirs, expected = read_snapshot(stage)
        current = scan_tree(source)
        if current[0].keys() != dirs or current[1].keys() != expected.keys():
            raise Refusal("Snapshot contains missing or unlisted entries.")
        for rel, info in current[1].items():
            if info[4] != expected[rel][0]:
                raise Refusal("Snapshot contains a file with the wrong length.")
        selected = sorted(expected)
        if only:
            from rewind_profile_audit import classify_path
            selected = [rel for rel in selected if classify_path(rel) in only]
            if not selected:
                raise Refusal("No files match the selected categories.")
        if new_name is not None:
            if preview:
                try:
                    profiles = outputs.enter_context(shelf(vault, "profiles"))
                except FileNotFoundError:
                    profiles = None
                if profiles is not None:
                    require_new(profiles, new_name)
            else:
                profiles = outputs.enter_context(shelf(vault, "profiles", create=True))
        if new_name is not None and not preview:
            target = outputs.enter_context(stage_for(profiles, new_name))
            new_profile(target, "recovery" if only else "snapshot")
            output = outputs.enter_context(directory(target, "save", private=True))
            target_dirs = dirs
            if only:
                target_dirs = set()
                for rel in selected:
                    parts = relative(rel)[:-1]
                    target_dirs.update("/".join(parts[:index]) for index in range(1, len(parts) + 1))
            make_tree(output, target_dirs)
        else:
            output = None
        for rel in selected:
            if transfer(source, output, rel, current[1][rel]) != expected[rel][1]:
                raise Refusal("Snapshot checksum does not match.")
        if scan_tree(source) != current or read_snapshot(stage) != (dirs, expected):
            raise Refusal("Snapshot changed during verification.")
        if preview:
            for rel in selected:
                print(rel)
        if only:
            print(f"Excluded {len(expected)-len(selected)} unselected or out-of-scope files (contents not read).")
        return len(selected)


def categories(raw):
    choices = raw.split(",")
    if not choices or len(set(choices)) != len(choices) or not set(choices) <= GROUPS:
        raise Refusal("Categories must be a comma-separated selection of archives,replays,settings,stats.")
    return set(choices)


def parse(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--vault", metavar="ABSOLUTE_DIR", help="explicit local managed vault")
    subs = parser.add_subparsers(required=True, dest="command")
    for cmd in ("create", "path", "inventory", "audit", "launch", "snapshot", "snapshot-default", "verify", "restore"):
        sub = subs.add_parser(cmd)
        if cmd in {"create", "path", "inventory", "audit", "launch", "snapshot"}:
            sub.add_argument("name")
        if cmd == "launch":
            sub.add_argument("build")
        if cmd in {"snapshot", "snapshot-default", "verify", "restore"}:
            sub.add_argument("label")
        if cmd == "restore":
            sub.add_argument("new_name")
            sub.add_argument("--only", metavar="CATEGORIES")
            sub.add_argument("--preview", action="store_true", help="check and list; write nothing")
    migration = subs.add_parser("migrate-campaign", help="preview or publish a verified LAN10/LAN11 campaign copy")
    migration.add_argument("source")
    migration.add_argument("new_name")
    migration.add_argument("mode", choices=("standard", "assist", "hard"))
    migration.add_argument("--revision", choices=("latest", "previous", "auto"), default="latest")
    migration.add_argument("--include-best", action="store_true", help="explicitly select independently proven campaign bests")
    migration.add_argument("--json", action="store_true", help="show redacted choices and fixed reason codes")
    approve = migration.add_mutually_exclusive_group()
    approve.add_argument("--preview", action="store_true", help="check the exact selection; default, no writes")
    approve.add_argument("--commit", metavar="PLAN_TOKEN", help="publish as a new named profile after preview")
    return parser.parse_args(argv)


def main(argv=None):
    args = parse(argv)
    try:
        vault = absolute(args.vault) if args.vault is not None else default_vault()
        name = slug(args.name) if hasattr(args, "name") else None
        label = slug(args.label) if hasattr(args, "label") else None
        if args.command == "create":
            with shelf(vault, "profiles", create=True) as section, stage_for(section, name) as root:
                new_profile(root, "named")
            print(f"Created profile {name}.")
        elif args.command == "path":
            with (shelf(vault, "profiles") as section, directory(section, name, private=True) as root,
                  directory(root, "save", private=True)):
                profile_meta(root)
                print(vault / "profiles" / name / "save")
        elif args.command == "launch":
            return launch(vault, name, build_tag(args.build))
        elif args.command == "snapshot-default":
            print("Close all directly launched copies of Rewind before snapshotting their save folder.", file=sys.stderr)
            with (absolute_dir(direct_save()) as src,
                  shelf(vault, "snapshots", create=True) as snapshots):
                files = snapshot(src, snapshots, label, "default", None)
            print(f"Created snapshot {label} ({files} files).")
        elif args.command == "snapshot":
            with (shelf(vault, "profiles") as section, directory(section, name, private=True) as root,
                  profile_lock(root), directory(root, "save", private=True) as src,
                  shelf(vault, "snapshots", create=True) as snapshots):
                files = snapshot(src, snapshots, label, name, profile_meta(root)["build"])
            print(f"Created snapshot {label} ({files} files).")
        elif args.command == "verify":
            print(f"Verified snapshot {label} ({restore(vault, label)} files).")
        elif args.command in {"inventory", "audit"}:
            from rewind_profile_audit import inventory_command
            with (shelf(vault, "profiles") as section, directory(section, name, private=True) as root,
                  profile_lock(root), directory(root, "save", private=True) as src):
                profile_meta(root)
                _, items = scan_tree(src)
                def reader(rel, maximum):
                    if rel not in items:
                        raise Refusal("Audit item not found.")
                    return read_small(src, rel, maximum, expected=items[rel])

                entries = [(rel, info[4]) for rel, info in sorted(items.items())]
                if args.command == "audit":
                    with absolute_dir(absolute(str(GAME_DIR))) as package:
                        current = build_tag(read_small(package,"VERSION",128).decode("ascii").strip())
                    with binary_for(current) as binary:
                        return inventory_command(vault, name, True, entries, reader, binary=binary)
                return inventory_command(vault, name, False, entries, reader)
        elif args.command == "migrate-campaign":
            from rewind_migration import migrate_campaign
            migrate_campaign(vault, slug(args.source), slug(args.new_name), args.mode,
                             revision=args.revision, include_best=args.include_best, commit=args.commit,
                             json_output=args.json)
        elif args.command == "restore":
            name = slug(args.new_name)
            only = categories(args.only) if args.only is not None else None
            files = restore(vault, label, name, only, args.preview)
            action = "Preview only" if args.preview else "Restored"
            print(f"{action}: {files} files for new profile {name}.")
        return 0
    except FileNotFoundError:
        print("Refused: a required path or numbered executable does not exist.", file=sys.stderr)
    except (Refusal, OSError, UnicodeError, subprocess.SubprocessError) as error:
        message = error.strerror if isinstance(error, OSError) else str(error)
        print(f"Refused: {message}", file=sys.stderr)
    except KeyboardInterrupt:
        print("Interrupted; no incomplete profile or snapshot was published.", file=sys.stderr)
        return 130
    return 1


if __name__ == "__main__":
    sys.exit(main())
