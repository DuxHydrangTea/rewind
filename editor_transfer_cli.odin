package main

import "core:encoding/hex"
import "core:fmt"
import "core:os"

Editor_Transfer_Stats :: struct {copied,duplicates,renamed,skipped,unsupported,failed:int}

editor_transfer_apply :: proc(source,target:string,o:^Editor_Transfer_Options,token:Editor_Portable_Digest,stats:^Editor_Transfer_Stats) -> bool {
	stats^={}
	plan:Editor_Transfer_Plan
	if !editor_transfer_prepare(source,target,o,&plan) || plan.token!=token { return false }
	src:=editor_transfer_root(source)
	dst:=editor_transfer_root(target)
	defer delete(src)
	defer delete(dst)
	if src=="" || dst=="" || editor_transfer_same_root(src,dst) { return false }
	from:=editor_transfer_source_folder(src,o.from_share,o.drafts)
	to:=editor_transfer_target_folder(dst,o.drafts)
	defer delete(from)
	defer delete(to)
	if !editor_catalog_dir_ok(from) || !editor_catalog_dir_ok(to) { return false }
	for &e in plan.entries[:plan.count] {
		switch e.action {
		case .Duplicate: stats.duplicates+=1; continue
		case .Rejected,.Full:
			if e.reason==.Unsupported { stats.unsupported+=1 }
			else { stats.skipped+=1 }
			continue
		case .Copy:
		}
		path:=editor_transfer_source_file(src,from,&e)
		defer delete(path)
		source_entry:=editor_transfer_load(path,o.drafts,o.include_replay,false)
		if source_entry.reason!=.None || source_entry.receipt!=e.receipt || source_entry.claim!=e.claim || source_entry.raw!=e.raw ||
		   editor_portable_identity(&source_entry.room,&source_entry.meta,&source_entry.proof)!=e.identity {
			stats.failed+=1
			continue
		}
		name:=editor_name_text(&e.target)
		ok:=false
		if o.drafts {
			ok=editor_draft_write(dst,name,&source_entry.room,&source_entry.meta)==.Saved
		} else {
			proof:=&source_entry.proof
			ok=editor_named_save(to,name,&source_entry.room,proof.tape[:proof.len],true,&source_entry.meta,proof.goal_checksum)
		}
		if !ok {
			// Race or storage failure. Never choose a different name,
			// overwrite an existing item, or remove a source on retry.
			stats.failed+=1
			continue
		}
		if e.renamed { stats.renamed+=1 }
		stats.copied+=1
	}
	return stats.failed==0
}

editor_transfer_receipt_label :: proc(s:Editor_Transfer_Proof) -> string {
	switch s {
	case .None: return "no attached replay"
	case .Omitted: return "not validated here; attached replay omitted (default)"
	case .Portal: return "freshly verified portal finish only using destination build"
	case .Goal: return "freshly verified portal and authored challenge using destination build"
	case .Unverified: return "stale, malformed or unverified replay omitted"
	}
	return ""
}

editor_transfer_claim_label :: proc(s:Editor_Transfer_Claim) -> string {
	switch s {
	case .None: return "none"
	case .Portal: return "portal assertion"
	case .Goal: return "authored challenge assertion"
	case .Malformed: return "malformed assertion"
	}
	return ""
}
editor_transfer_skip_label :: proc(s:Editor_Transfer_Skip) -> string {
	switch s {
	case .None: return "target full or no safe unused name"
	case .Missing: return "not found in selected category"
	case .Unsupported: return "unrecognized source format or version"
	case .File_Type: return "unsafe source type; regular files only"
	case .Too_Large: return "source exceeds the byte limit"
	case .Invalid: return "invalid document or scope"
	}
	return ""
}
editor_transfer_stats :: proc(p:^Editor_Transfer_Plan) -> (out:Editor_Transfer_Stats) {
	for &e in p.entries[:p.count] {
		switch e.action {
		case .Copy: out.copied+=1; if e.renamed { out.renamed+=1 }
		case .Duplicate: out.duplicates+=1
		case .Rejected,.Full:
			if e.reason==.Unsupported { out.unsupported+=1 }
			else { out.skipped+=1 }
		}
	}
	return
}
editor_transfer_totals :: proc(s:Editor_Transfer_Stats,preview:bool) {
	fmt.printf("%s: %d new, %d exact duplicates, %d name conflicts renamed, %d skipped, %d unsupported, %d failed. Source unchanged.\n",
		"Workshop plan" if preview else "Workshop copies",s.copied,s.duplicates,s.renamed,s.skipped,s.unsupported,s.failed)
}

editor_transfer_print :: proc(source,target:string,o:^Editor_Transfer_Options,p:^Editor_Transfer_Plan) {
	fmt.println("WORKSHOP / DRY RUN / no files modified")
	fmt.printf("FROM: %q\nTO:   %q\n",source,target)
	scope:="workshop-drafts" if o.drafts else "workshop-share" if o.from_share else "workshop-rooms"
	fmt.println("Scope:",scope,"->","workshop-drafts" if o.drafts else "workshop-rooms",
		"+ explicitly selected legacy file" if o.legacy else "",
		"(selected names only)" if o.count>0 else "(up to 24 eligible named entries in the bounded shelf scan)")
	fmt.println("Replay:", "not allowed for local drafts" if o.drafts else
		"explicitly opted in; exact gameplay check using destination build" if o.include_replay else "excluded by default")
	if p.count==0 { fmt.println("No eligible files in this scope.") }
	for &e in p.entries[:p.count] {
		name:=editor_name_text(&e.source)
		dest:=editor_name_text(&e.target)
		switch e.action {
		case .Copy:
			fmt.printf("  COPY %q -> %q%s\n",name,dest," [name conflict, renamed]" if e.renamed else "")
		case .Duplicate:
			fmt.printf("  SKIP %q: exact document already present/planned as %q\n",name,dest)
		case .Rejected:
			if e.reason==.Unsupported && e.draft_version>0 {
				fmt.printf("  SKIP %q: unsupported draft envelope v%d\n",name,e.draft_version)
			} else if e.reason==.Unsupported && e.source_version>0 {
				fmt.printf("  SKIP %q: unsupported room schema v%d\n",name,e.source_version)
			} else { fmt.printf("  SKIP %q: %s\n",name,editor_transfer_skip_label(e.reason)) }
			continue
		case .Full:
			fmt.printf("  SKIP %q: target full or no safe unused name\n",name)
		}
		if e.draft_version>0 {
			fmt.printf("       draft v%d, embedded room schema v%d; no replay or unlocks\n",e.draft_version,e.source_version)
		} else {
			fmt.printf("       room schema v%d; source receipt: %s; target: %s\n",e.source_version,
				editor_transfer_claim_label(e.claim),editor_transfer_receipt_label(e.receipt))
		}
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
	editor_transfer_totals(editor_transfer_stats(p),true)
	token:=hex.encode(p.token[:])
	defer delete(token)
	fmt.printf("To copy this exact plan, stop any open game sessions and repeat with --commit %s\n",string(token))
}

editor_transfer_usage :: proc() {
	fmt.println("rewind --workshop-transfer --from /abs/source-save --to /abs/target-save")
	fmt.println("  Published rooms (default): [--rooms] [--room NAME]... [--legacy | --from-share] [--include-replay]")
	fmt.println("  Local drafts only:          --drafts [--draft NAME]...")
	fmt.println("  After review, repeat with [--commit PLAN_TOKEN]. No histories, unlocks or profile records are copied.")
	fmt.println("Both roots must be existing, distinct directories. Use private profiles; do not run while either game is open.")
	fmt.println("Dry-run preview by default; creates only new Workshop JSON in target. Never modifies source.")
}
editor_transfer_entry :: proc(args:[]string) {
	o:Editor_Transfer_Options
	source,target,approval:string
	rooms_explicit,drafts_explicit:bool
	for i:=2; i<len(args); i+=1 {
		flag:=args[i]
		switch flag {
		case "--help","-h": editor_transfer_usage(); return
		case "--rooms": rooms_explicit=true
		case "--drafts": drafts_explicit=true
		case "--legacy": o.legacy=true
		case "--from-share": o.from_share=true
		case "--include-replay": o.include_replay=true
		case "--from","--to","--room","--draft","--commit":
			if i+1>=len(args) { editor_transfer_usage(); os.exit(2) }
			i+=1
			v:=args[i]
			switch flag {
			case "--from": if source!="" { os.exit(2) }; source=v
			case "--to": if target!="" { os.exit(2) }; target=v
			case "--commit": if approval!="" || len(v)!=64 { editor_transfer_usage(); os.exit(2) }; approval=v
			case "--room","--draft":
				if flag=="--room" { rooms_explicit=true }
				else { drafts_explicit=true }
				if o.count>=ED_ROOMS_CAP || !editor_name_valid(v) { editor_transfer_usage(); os.exit(2) }
				for j in 0..<o.count { if v==editor_name_text(&o.names[j]) { fmt.println("Repeating a Workshop name is not allowed."); os.exit(2) } }
				editor_name_set(&o.names[o.count],v)
				o.count+=1
			}
		case: editor_transfer_usage(); os.exit(2)
		}
	}
	o.drafts=drafts_explicit
	if (rooms_explicit && o.drafts) || (o.drafts && (o.from_share || o.legacy || o.include_replay)) {
		fmt.println("Choose either published rooms or local drafts. Drafts never carry replay or room options.")
		os.exit(2)
	}
	plan:Editor_Transfer_Plan
	if !editor_transfer_prepare(source,target,&o,&plan) {
		fmt.println("Workshop preview blocked: choose different real profile directories and valid names/categories.")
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
	editor_transfer_totals(result,false)
	if !ok { os.exit(1) }
}
