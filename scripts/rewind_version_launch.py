"""Explicit two-step launcher. Catalogue listing never imports this module."""
import hashlib
import hmac
import json
import os
import re

from rewind_profile_fs import Refusal,directory,require_new,stage_for
from rewind_profiles import (bind_profile,build_tag,launch,launch_environment,new_profile,probe_version,
                             profile_lock,profile_meta,shelf,slug)

TOKEN=re.compile(r"[0-9a-f]{64}",re.ASCII)


def inode(fd):
    s=os.fstat(fd)
    return s.st_dev,s.st_ino,s.st_uid,s.st_mode


def proof_profile(root,save,meta):
    return inode(root),inode(save),meta


def select_profile(vault,name,build,new):
    if new:
        try:
            with shelf(vault,"profiles") as parent:
                require_new(parent,name)
                return {"intent":"new","parent":inode(parent)}
        except FileNotFoundError:
            return {"intent":"new","parent":None}
    with (shelf(vault,"profiles") as parent,directory(parent,name,private=True) as root,
          profile_lock(root),directory(root,"save",private=True) as save):
        meta=profile_meta(root)
        if meta["build"] not in (None,build):
            raise Refusal("Profile is bound to another build. Choose a new isolated name or make an explicit profile copy.")
        return {"intent":"existing","proof":proof_profile(root,save,meta)}


def plan_token(cat,vault,name,row,witness,profile):
    # This is a repeatable confirmation of exact observed choices, not a
    # signature, authentication mechanism, or permission to use other files.
    stable=[1,str(cat.root),str(vault),name,row,witness,profile]
    return hashlib.sha256(json.dumps(stable,sort_keys=True,separators=(",",":")).encode("utf-8")).hexdigest()


def preview(cat,vault,name,build,new,expect):
    name,build=slug(name),build_tag(build)
    with cat.checked(build,expect) as (row,_,witness):
        profile=select_profile(vault,name,build,new)
        return {"action":"preview_no_writes","build":build,"profile":name,
                "profile_intent":profile["intent"],"evidence":row["evidence"],
                "source_tree":row["source_tree"],"binary_sha256":row["binary_sha256"],
                "plan_token":plan_token(cat,vault,name,row,witness,profile)}


def launch_confirmed(cat,vault,name,build,new,expect,confirmation):
    name,build=slug(name),build_tag(build)
    if not TOKEN.fullmatch(confirmation):
        raise Refusal("Use the exact token from this launch preview.")
    with cat.sealed_selection(build,expect) as (executable,row,witness):
        profile=select_profile(vault,name,build,new)
        now=plan_token(cat,vault,name,row,witness,profile)
        if not hmac.compare_digest(now,confirmation):
            raise Refusal("The profile or numbered release no longer matches the preview. Run preview again.")
        if new:
            # Before creating even the private leaf, ensure this exact ELF
            # reports the version it was selected for; this cannot open saves.
            probe_version(executable,build,launch_environment(True))
            if select_profile(vault,name,build,True)!=profile:
                raise Refusal("The destination changed after preview.")
            with shelf(vault,"profiles",create=True) as parent:
                if profile["parent"] is not None and inode(parent)!=profile["parent"]:
                    raise Refusal("The destination directory changed after preview.")
                with stage_for(parent,name) as root:
                    new_profile(root,"named")
                    meta=profile_meta(root)
                    bind_profile(root,meta,build)
                    with directory(root,"save",private=True) as save:
                        expected=proof_profile(root,save,profile_meta(root))
        else:
            expected=profile["proof"]
        def guard(root,save,meta):
            if proof_profile(root,save,meta)!=expected:
                raise Refusal("The selected profile changed before opening its game.")
        return launch(vault,name,build,verified_fd=executable,profile_guard=guard)
