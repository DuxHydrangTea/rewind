package main

import "core:encoding/hex"
import "core:fmt"
import "core:os"

Editor_Transfer_Stats :: struct {copied,duplicates,rejected,failed:int}

editor_transfer_apply :: proc(source,target:string,o:^Editor_Transfer_Options,token:Editor_Portable_Digest,stats:^Editor_Transfer_Stats) -> bool {
	stats^={}
	plan:Editor_Transfer_Plan
	if !editor_transfer_prepare(source,target,o,&plan) || plan.token!=token { return false }
	src:=editor_transfer_root(source)
	dst:=editor_transfer_root(target)
	defer delete(src)
	defer delete(dst)
	if src=="" || dst=="" || editor_transfer_same_root(src,dst) { return false }
	from:=editor_transfer_source_folder(src,o.from_share)
	to:=editor_catalog_path(dst)
	defer delete(from)
	defer delete(to)
	if !editor_catalog_dir_ok(from) || !editor_catalog_dir_ok(to) { return false }
	for &e in plan.entries[:plan.count] {
		switch e.action {
		case .Duplicate: stats.duplicates+=1; continue
		case .Rejected,.Full: stats.rejected+=1; continue
		case .Copy:
		}
		path:=editor_transfer_source_file(src,from,&e)
		defer delete(path)
		r:Editor_Room
		m:Editor_Metadata
		proof:Editor_Proof
		raw:Editor_Portable_Digest
		res,ok:=editor_transfer_read(path,o.include_replay,&r,&m,&proof,&raw)
		if !ok || res!=e.receipt || raw!=e.raw || editor_portable_identity(&r,&m,&proof)!=e.identity ||
		   !editor_named_save(to,editor_name_text(&e.target),&r,proof.tape[:proof.len],true,&m,proof.goal_checksum) {
			// Race, storage failure or plan became stale. Never choose a
			// different name, overwrite one or remove any file on retry.
			stats.failed+=1
			continue
		}
		stats.copied+=1
	}
	return stats.failed==0
}

editor_transfer_receipt_label :: proc(s:Editor_Transfer_Proof) -> string {
	switch s {
	case .None: return "no attached replay"
	case .Omitted: return "attached replay omitted (default)"
	case .Portal: return "freshly verified portal finish only"
	case .Goal: return "freshly verified portal and authored challenge"
	case .Unverified: return "stale, malformed or unverified replay omitted"
	}
	return ""
}

editor_transfer_print :: proc(source,target:string,o:^Editor_Transfer_Options,p:^Editor_Transfer_Plan) {
	fmt.println("WORKSHOP / DRY RUN / no files modified")
	fmt.printf("FROM: %q\nTO:   %q\n",source,target)
	fmt.println("Scope:", "workshop-share" if o.from_share else "workshop-rooms",
		"+ explicitly selected legacy file" if o.legacy else "",
		"(selected names only)" if o.count>0 else "(listed named rooms)")
	fmt.println("Replay:", "opted in; exact gameplay replay required" if o.include_replay else "excluded by default")
	if p.count==0 { fmt.println("No eligible room files in this scope.") }
	for &e in p.entries[:p.count] {
		name:=editor_name_text(&e.source)
		dest:=editor_name_text(&e.target)
		switch e.action {
		case .Copy:
			fmt.printf("  COPY %q -> %q\n",name,dest)
		case .Duplicate:
			fmt.printf("  SKIP %q: exact document already present/planned as %q\n",name,dest)
		case .Rejected:
			fmt.printf("  SKIP %q: missing, unsupported or invalid room data\n",name)
			continue
		case .Full:
			fmt.printf("  SKIP %q: target full or no safe unused name\n",name)
		}
		fmt.println("      ",editor_transfer_receipt_label(e.receipt))
		if e.notes { fmt.println("       author notes retained") }
		if e.same_layout && e.action!=.Duplicate { fmt.println("       matching layout, different document retained") }
		if e.tags!={} {
			fmt.print("       tags:")
			for tag in Editor_Tag {
				if tag in e.tags { label,_:=editor_tag_text(tag); fmt.print(" ",label) }
			}
			fmt.println()
		}
		geometry:=hex.encode(e.identity.layout[:])
		document:=hex.encode(e.identity.document[:])
		fmt.printf("       layout %s / document %s\n",string(geometry),string(document))
		delete(geometry)
		delete(document)
	}
	token:=hex.encode(p.token[:])
	defer delete(token)
	fmt.printf("To copy this exact plan, stop any open game sessions and repeat with --commit %s\n",string(token))
}

editor_transfer_usage :: proc() {
	fmt.println("rewind --workshop-transfer --from /abs/source-save --to /abs/target-save")
	fmt.println("       [--room NAME]... [--legacy | --from-share] [--include-replay] [--commit PLAN_TOKEN]")
	fmt.println("Both roots must be existing, distinct directories. Use private profiles; do not run while either game is open.")
	fmt.println("Dry-run preview by default; creates only new Workshop JSON in target. Never modifies source.")
}
editor_transfer_entry :: proc(args:[]string) {
	o:Editor_Transfer_Options
	source,target,approval:string
	for i:=2; i<len(args); i+=1 {
		flag:=args[i]
		switch flag {
		case "--help","-h": editor_transfer_usage(); return
		case "--legacy": o.legacy=true
		case "--from-share": o.from_share=true
		case "--include-replay": o.include_replay=true
		case "--from","--to","--room","--commit":
			if i+1>=len(args) { editor_transfer_usage(); os.exit(2) }
			i+=1
			v:=args[i]
			switch flag {
			case "--from": if source!="" { os.exit(2) }; source=v
			case "--to": if target!="" { os.exit(2) }; target=v
			case "--commit": if approval!="" || len(v)!=64 { editor_transfer_usage(); os.exit(2) }; approval=v
			case "--room":
				if o.count>=ED_ROOMS_CAP || !editor_name_valid(v) { editor_transfer_usage(); os.exit(2) }
				for j in 0..<o.count { if v==editor_name_text(&o.names[j]) { fmt.println("Repeating a room name is not allowed."); os.exit(2) } }
				editor_name_set(&o.names[o.count],v)
				o.count+=1
			}
		case: editor_transfer_usage(); os.exit(2)
		}
	}
	plan:Editor_Transfer_Plan
	if !editor_transfer_prepare(source,target,&o,&plan) {
		fmt.println("Workshop preview blocked: choose different real profile directories and existing room names.")
		os.exit(2)
	}
	if approval=="" { editor_transfer_print(source,target,&o,&plan); return }
	token:=hex.encode(plan.token[:])
	defer delete(token)
	if string(token)!=approval {
		fmt.println("Workshop plan changed or token is invalid. Run the dry-run again. No files copied.")
		os.exit(2)
	}
	result:Editor_Transfer_Stats
	ok:=editor_transfer_apply(source,target,&o,plan.token,&result)
	fmt.printf("Workshop copies: %d new, %d identical skipped, %d rejected/full, %d failed; source unchanged.\n",
		result.copied,result.duplicates,result.rejected,result.failed)
	if !ok { os.exit(1) }
}
