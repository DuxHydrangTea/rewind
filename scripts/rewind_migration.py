"""Read-only campaign migration plans; publish into a new managed profile only."""
import hashlib
import hmac
import os
import re
import subprocess

from rewind_profile_fs import (
    Refusal, absolute, absolute_dir, directory, fingerprint, json_bytes, lstat, make_tree, matches, path_parent,
    read_small, require_new, stage_for, write_new,
)
from rewind_profiles import (GAME_DIR, binary_for, bind_profile, build_tag, new_profile, procfd,
                             profile_lock, profile_meta, shelf)

CAP = 144_080
MODES = ("standard", "assist", "hard")
REVISIONS = {"latest": "latest.suspend", "previous": "previous.suspend", "auto": "auto.suspend"}
MODERN_LEGACY_NAMES = {
    (0x3b584e60640f7b57, 0xe9aabff8d9170378): "rewind-lan-10",
    (0x5a225038711e05c6, 0xe9ae29f8d919ed6d): "rewind-lan-11",
}
REASONS = {
    b"Malformed": "The selected suspend is malformed, truncated, oversized, or failed integrity checks.",
    b"Unsupported_Build": "The suspend is not an exact supported LAN10 or LAN11 Campaign file.",
    b"Wrong_Mode": "The suspend was created for a different difficulty.",
    b"Layout_Mismatch": "The room's layout no longer matches the selected suspend.",
    b"Invalid_Input": "The suspend contains an unsupported command.",
    b"Run_Already_Ended": "The inputs already ended the run; this is not a playable unfinished checkpoint.",
    b"State_Mismatch": "Replaying the inputs did not reproduce the saved pose, world, echoes and history.",
    b"Unavailable": "The native converter could not complete.",
}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def word(data, a, b):
    return int.from_bytes(data[a:b], "little")


def packed_meta(data):
    if len(data) <= 80 or len(data) > CAP or data[:5] != b"RSC1\x01" or not 0 <= data[5] < 5 or not 0 <= data[6] < 3:
        raise Refusal("The native converter returned unrecognized data.")
    if word(data, 8, 12) != len(data)-80:
        raise Refusal("The native converter returned a mismatched input count.")
    return {"room": data[5]+1, "mode": MODES[data[6]], "active_ticks": word(data, 8, 12),
            "lives": word(data, 40, 44), "echoes_spawned": word(data, 44, 48),
            "checkpoint": word(data, 48, 52), "state": f"{word(data, 32, 40):016x}"}


def convert(binary, target_build, mode, data):
    # Probe/copy use only the descriptor-pinned local numbered executable.
    # The child gets bytes on stdin and no profile handles or save location.
    env = {k: v for k, v in os.environ.items() if not k.startswith("REWIND_")}
    env["REWIND_SAVE_DIR"] = ""
    exe = [procfd(binary)]
    probe = subprocess.run(exe+["--version"], env=env, pass_fds=(binary,),
                           capture_output=True, timeout=5, check=False)
    if probe.returncode != 0 or probe.stdout.split() != [b"Rewind", target_build.encode("ascii")]:
        raise Refusal("The selected converter does not match this release.")
    checked = subprocess.run(exe+["--migrate-suspend-stdin", mode], input=data, env=env,
                             pass_fds=(binary,), capture_output=True, timeout=15, check=False)
    version = MODERN_LEGACY_NAMES.get((word(data, 16, 24), word(data, 24, 32)))
    if checked.returncode != 0:
        code = checked.stderr.strip()
        message = REASONS.get(code, "The native converter refused this suspend.")
        if version is not None and code in {b"Wrong_Mode", b"Layout_Mismatch", b"Invalid_Input",
                                           b"Run_Already_Ended", b"State_Mismatch"}:
            message += f" The file was identified as {version}; preserve it and use that archived build if needed."
        raise Refusal(message)
    info = packed_meta(checked.stdout)
    if not version or info["mode"] != mode or info != packed_meta(data) or checked.stdout[80:] != data[80:]:
        raise Refusal("The native converter unexpectedly changed the recorded state or input.")
    return checked.stdout, version, info


def migrate_campaign(vault, source_name, new_name, mode, *, revision="latest",
                     include_best=False, commit=None, json_output=False, on_staged=None):
    if source_name == new_name:
        raise Refusal("Choose a different, unused profile name.")
    if mode not in MODES or revision not in REVISIONS:
        raise Refusal("Choose exactly one Campaign difficulty and revision.")
    if commit is not None and not re.fullmatch(r"[0-9a-f]{64}", commit):
        raise Refusal("Confirmation is not the plan token; run the read-only preview again.")
    incoming = f"campaign-suspend/{mode}/{REVISIONS[revision]}"
    outgoing = f"campaign-suspend/{mode}/latest.suspend"
    # Only destination selection follows the exact installed package.
    # The supported predecessor pairs above are intentionally unchanged.
    with absolute_dir(absolute(str(GAME_DIR))) as package:
        target_build = build_tag(read_small(package, "VERSION", 128).decode("ascii").strip())

    with (shelf(vault, "profiles") as profiles,
          directory(profiles, source_name, private=True) as source_profile,
          profile_lock(source_profile),
          directory(source_profile, "save", private=True) as source,
          binary_for(target_build) as binary):
        source_meta = profile_meta(source_profile)
        require_new(profiles, new_name)
        checked_files = {}
        device = os.fstat(source).st_dev

        def stamp(rel):
            with path_parent(source, rel) as (parent, leaf):
                return fingerprint(lstat(parent, leaf))

        def reader(rel, limit):
            before = stamp(rel)
            if before[0] != device:
                raise Refusal("A mounted filesystem is outside this profile copy.")
            data = read_small(source, rel, limit, expected=before)
            if rel in checked_files and checked_files[rel] != (before, sha(data)):
                raise Refusal("A selected source file changed during verification.")
            checked_files[rel] = (before, sha(data))
            return data

        def list_dir(rel):
            if rel not in {"replays", "timelines"}:
                raise Refusal("Unrecognized Campaign proof directory.")
            try:
                with directory(source, rel) as root, os.scandir(root) as entries:
                    names = []
                    for entry in entries:
                        if len(names) >= 256:
                            raise Refusal("Too many entries in a Campaign proof directory.")
                        names.append(entry.name)
                    return sorted(names)
            except FileNotFoundError:
                return []

        try:
            original = reader(incoming, CAP)
        except FileNotFoundError:
            raise Refusal("This exact Campaign revision does not exist; the preview never falls back.") from None
        converted, old_version, meta = convert(binary, target_build, mode, original)
        stage = meta["room"]-1
        records = {}
        report = [{"family": "campaign-best", "action": "skip", "reason": "NOT_SELECTED"}]
        if include_best:
            from rewind_migration_records import best_payloads
            records, report = best_payloads(mode, stage, True, binary, reader, list_dir)
        allowed = {f"record-v3-{i*3+MODES.index(mode)}.bin" for i in range(stage+1)}
        required = {f"record-v3-{i*3+MODES.index(mode)}.bin" for i in range(stage)}
        if not isinstance(records, dict) or not set(records) <= allowed or any(
            not isinstance(data, bytes) or not 0 < len(data) <= 32768 for data in records.values()
        ):
            raise Refusal("The reconstructed Campaign bests are out of scope.")
        if required - records.keys():
            missing = ", ".join(str(i+1) for i in range(stage)
                                if f"record-v3-{i*3+MODES.index(mode)}.bin" not in records)
            raise Refusal(
                f"Room {meta['room']} requires independently verified earlier clears in {mode}; missing {missing}. "
                f"Use --include-best with exact prerequisite proof replays or continue in {old_version}."
            )
        payloads = {outgoing: converted, **records}
        # The public report carries no paths, input, user identity or raw files.
        preview = {"source_build": old_version, "destination_build": target_build,
                   "source_revision": revision, "verified_state": meta,
                   "include_best": include_best, "records": report,
                   "campaign_save_files": len(payloads)}
        identity = {"profile_source": source_name, "profile_destination": new_name,
                    "vault_device_inode": list(fingerprint(os.fstat(profiles))[:2]),
                    "source_profile": source_meta,
                    "source_entries": [(rel, list(info), digest) for rel, (info, digest) in sorted(checked_files.items())],
                    "outputs": [(rel, sha(data)) for rel, data in sorted(payloads.items())],
                    "preview": preview}
        token = sha(json_bytes(identity))
        if commit is not None:
            if not hmac.compare_digest(token, commit):
                raise Refusal("The plan token no longer matches this selection. Preview again; no file was replaced.")
            with stage_for(profiles, new_name) as target:
                new_profile(target, "recovery")
                bind_profile(target, profile_meta(target), target_build)
                with directory(target, "save", private=True) as save:
                    parts = {outgoing.rsplit("/", 1)[0], "campaign-suspend"}
                    make_tree(save, parts)
                    for rel, data in payloads.items():
                        with path_parent(save, rel) as (parent, leaf):
                            write_new(parent, leaf, data)
                            os.fsync(parent)
                # Parent and file identity are still checked under the source
                # profile lease just before the atomic no-clobber publication.
                matches(profiles, source_name, source_profile)
                matches(source_profile, "save", source)
                if profile_meta(source_profile) != source_meta or any(stamp(rel) != i for rel, (i, _) in checked_files.items()):
                    raise Refusal("A selected source file changed before publication.")
                os.fsync(target)
                if on_staged is not None:
                    on_staged()
        result = {**preview, "action": "created_new_copy" if commit else "preview_no_writes", "plan_token": token}
        if json_output:
            print(json_bytes(result).decode("utf-8").rstrip())
        else:
            print("Created new profile; did not launch it." if commit else "Preview only; no files changed and no game launched.")
            print(f"{old_version} → {target_build} / {mode} / source {revision}")
            print(f"Room {meta['room']} / {meta['lives']} lives / {meta['active_ticks']} active ticks / verified {meta['state']}.")
            for row in report:
                room = f" room {row['room']}" if "room" in row else ""
                print(f"Campaign best{room}: {row['action']} ({row['reason']}).")
            if commit is None:
                print("PLAN_TOKEN", token)
        return result
