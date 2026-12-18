package game

import "core:fmt"
import "core:hash"
import "core:os"
import "core:sys/linux"

story_receipt_test_rehash :: proc(b:^[STORY_RECEIPT_BYTES]u8) {
	story_receipt_put64(b[16:],hash.fnv64a(b[:16]))
}

story_receipt_test_codec :: proc() {
	for i in 1..=ROOM_COUNT {
		b:=story_receipt_encode(i,false)
		s,opt:=story_receipt_decode(b[:],i)
		assert(s==.Ready && !opt && b[4]==1 && b[5]==u8(i) && b[6]==0 && b[7]==0)
		s,_=story_receipt_decode(b[:23],i)
		assert(s==.Corrupt)
		s,_=story_receipt_decode(b[:],i%ROOM_COUNT+1)
		assert(s==.Corrupt)
	}
	b:=story_receipt_encode(2,true)
	s,opt:=story_receipt_decode(b[:],2)
	assert(s==.Ready && opt)
	b[6]=9
	story_receipt_test_rehash(&b)
	s,_=story_receipt_decode(b[:],2)
	assert(s==.Corrupt)
	b=story_receipt_encode(3,false)
	b[6]=1
	story_receipt_test_rehash(&b)
	s,_=story_receipt_decode(b[:],3)
	assert(s==.Corrupt) // rehashing an unearned optional field cannot make it a valid flag
	b=story_receipt_encode(4,true)
	b[4]=3
	story_receipt_test_rehash(&b)
	s,_=story_receipt_decode(b[:],4)
	assert(s==.Mismatch)
	b=story_receipt_encode(4,true)
	b[10]~=0x20
	s,_=story_receipt_decode(b[:],4)
	assert(s==.Corrupt)
}

story_receipt_test_get :: proc(root:string,chapter:int) -> []u8 {
	path:=fmt.tprintf("%s/story-boundaries/chapter-%02d.receipt",root,chapter)
	b,e:=os.read_entire_file(path,context.allocator)
	assert(e==nil)
	return b
}

story_receipt_test_preserved :: proc(root:string,chapter:int,expect:[]u8) {
	got:=story_receipt_test_get(root,chapter)
	defer delete(got)
	assert(string(got)==string(expect))
}

story_receipt_test_raw :: proc(dir:linux.Fd,leaf:cstring,wire:[]u8) -> bool {
	fd,e:=linux.openat(dir,leaf,{.WRONLY,.CREAT,.EXCL,.NOFOLLOW,.CLOEXEC},STORY_RECEIPT_OWNER_FILE)
	if e!=.NONE { return false }
	n,w:=linux.write(fd,wire)
	c:=linux.close(fd)
	return n==len(wire) && w==.NONE && c==.NONE
}

story_receipt_test_refuse :: proc() -> bool { return false }
story_receipt_race_fd:linux.Fd
story_receipt_test_race :: proc() -> bool {
	b:=story_receipt_encode(4,false)
	assert(story_receipt_test_raw(story_receipt_race_fd,"chapter-04.receipt",b[:]))
	return true
}

verify_story_receipts :: proc() {
	story_receipt_test_codec()
	base,e:=os.mkdir_temp("","rewind-story-receipts-*",context.allocator)
	assert(e==nil && base!="")
	defer { os.remove_all(base); delete(base) }
	original,set:=os.lookup_env("REWIND_SAVE_DIR",context.allocator)
	defer delete(original)
	defer {
		if set { assert(os.set_env("REWIND_SAVE_DIR",original)==nil) }
		else { assert(os.unset_env("REWIND_SAVE_DIR")) }
	}

	assert(os.set_env("REWIND_SAVE_DIR","")==nil)
	assert(story_receipts_read().status==.Disabled && !story_receipt_publish(1,false))
	assert(os.set_env("REWIND_SAVE_DIR",base)==nil)
	root,e_root:=story_receipt_profile(base,false)
	assert(e_root==.NONE)
	defer linux.close(root)
	assert(story_receipt_test_raw(root,"record-v3-0.bin",transmute([]u8)string("legacy record fixture")))
	assert(linux.mkdirat(root,"campaign-suspend",STORY_RECEIPT_OWNER_DIR)==.NONE)
	legacy,e_legacy:=linux.openat(root,"campaign-suspend",STORY_RECEIPT_DIR_FLAGS)
	assert(e_legacy==.NONE)
	defer linux.close(legacy)
	assert(story_receipt_test_raw(legacy,"latest.suspend",transmute([]u8)string("legacy suspend fixture")))

	assert(story_receipts_read().status==.Empty && !story_receipt_publish(2,true) &&
	       !story_receipt_publish(1,true) && !story_receipt_publish(0,false) && !story_receipt_publish(6,false))
	dir,err:=story_receipt_namespace(root,false)
	assert(err==.ENOENT) // read-only and rejected writes never even create the directory
	assert(story_receipt_publish(1,false) && story_receipt_publish(2,true))
	assert(story_receipt_publish(1,false) && !story_receipt_publish(2,false))
	p:=story_receipts_read()
	assert(p.status==.Ready && p.cleared==2 && !p.optional[0] && p.optional[1])
	first,second:=story_receipt_test_get(base,1),story_receipt_test_get(base,2)
	defer { delete(first); delete(second) }
	assert(len(first)==STORY_RECEIPT_BYTES && len(second)==STORY_RECEIPT_BYTES)

	dir,err=story_receipt_namespace(root,false)
	assert(err==.NONE)
	defer linux.close(dir)
	assert(!story_receipt_commit(root,dir,3,false,story_receipt_test_refuse))
	p=story_receipts_read()
	assert(p.status==.Ready && p.cleared==2)
	story_receipt_test_preserved(base,1,first)
	story_receipt_test_preserved(base,2,second)
	assert(story_receipt_publish(3,false))
	story_receipt_race_fd=dir
	assert(!story_receipt_commit(root,dir,4,true,story_receipt_test_race))
	story_receipt_race_fd=-1
	p=story_receipts_read()
	assert(p.status==.Ready && p.cleared==4 && p.optional[1] && !p.optional[3])
	old4:=story_receipt_encode(4,false)
	story_receipt_test_preserved(base,4,old4[:])

	b:=story_receipt_encode(5,false)
	story_receipt_put64(b[8:16],STORY_RECEIPT_EDITION+1)
	story_receipt_test_rehash(&b)
	assert(story_receipt_test_raw(dir,"chapter-05.receipt",b[:]))
	p=story_receipts_read()
	assert(p.status==.Mismatch && p.cleared==4 && p.optional[1] && !story_receipt_publish(5,false))
	story_receipt_test_preserved(base,5,b[:])
	assert(linux.unlinkat(dir,"chapter-05.receipt",{})==.NONE)
	assert(story_receipt_test_raw(dir,"chapter-05.receipt",b[:17]))
	p=story_receipts_read()
	assert(p.status==.Corrupt && p.cleared==4 && !story_receipt_publish(5,false))
	story_receipt_test_preserved(base,5,b[:17])
	assert(linux.unlinkat(dir,"chapter-05.receipt",{})==.NONE)

	// FIFO, link and hardlink are checked before any payload access. This
	// fixture would hang without bounded, type-first opening on the FIFO.
	assert(linux.mknodat(dir,"chapter-05.receipt",{.IFIFO,.IRUSR,.IWUSR},0)==.NONE)
	p=story_receipts_read()
	assert(p.status==.Unavailable && p.cleared==4 && !story_receipt_publish(5,false))
	assert(linux.unlinkat(dir,"chapter-05.receipt",{})==.NONE)
	actual5:=story_receipt_encode(5,false)
	assert(story_receipt_test_raw(root,"untouched-receipt",actual5[:]))
	assert(linux.symlinkat("../untouched-receipt",dir,"chapter-05.receipt")==.NONE)
	assert(story_receipts_read().status==.Unavailable && !story_receipt_publish(5,false))
	assert(linux.unlinkat(dir,"chapter-05.receipt",{})==.NONE)
	assert(linux.linkat(root,"untouched-receipt",dir,"chapter-05.receipt",{})==.NONE)
	assert(story_receipts_read().status==.Unavailable && !story_receipt_publish(5,false))
	assert(linux.unlinkat(dir,"chapter-05.receipt",{})==.NONE)

	// The application's helper locks/selects profiles through this exact fd
	// form; a different filesystem alias is not an allowed replacement.
	assert(os.set_env("REWIND_SAVE_DIR",fmt.tprintf("/proc/self/fd/%d",root))==nil)
	assert(story_receipt_publish(5,false) && story_receipts_read().cleared==5)
	story_receipt_test_preserved(base,5,actual5[:])

	other:=fmt.tprintf("%s/alternate",base)
	assert(os.mkdir(other)==nil && os.set_env("REWIND_SAVE_DIR",other)==nil)
	assert(story_receipts_read().status==.Empty && story_receipt_publish(1,false))
	assert(story_receipts_read().cleared==1)
	alt,e_alt:=story_receipt_profile(other,false)
	assert(e_alt==.NONE)
	defer linux.close(alt)
	alt_dir,e_alt_dir:=story_receipt_namespace(alt,false)
	assert(e_alt_dir==.NONE)
	defer linux.close(alt_dir)
	future:=story_receipt_encode(3,false)
	assert(story_receipt_test_raw(alt_dir,"chapter-03.receipt",future[:]))
	p=story_receipts_read()
	assert(p.status==.Corrupt && p.cleared==1 && !story_receipt_publish(2,false))
	story_receipt_test_preserved(other,3,future[:])

	bad:=fmt.tprintf("%s/aliased",base)
	assert(os.mkdir(bad)==nil)
	bad_dir,e_bad:=story_receipt_profile(bad,false)
	assert(e_bad==.NONE)
	defer linux.close(bad_dir)
	assert(linux.symlinkat("../story-boundaries",bad_dir,STORY_RECEIPT_DIR)==.NONE)
	assert(os.set_env("REWIND_SAVE_DIR",bad)==nil)
	assert(story_receipts_read().status==.Unavailable && !story_receipt_publish(1,false))
	assert(linux.symlinkat("alternate",root,"profile-alias")==.NONE)
	assert(os.set_env("REWIND_SAVE_DIR",fmt.tprintf("%s/profile-alias",base))==nil)
	assert(story_receipts_read().status==.Unavailable && !story_receipt_publish(1,false))

	assert(os.set_env("REWIND_SAVE_DIR",base)==nil && story_receipts_read().cleared==5)
	story_receipt_test_preserved(base,1,first)
	story_receipt_test_preserved(base,2,second)
	unrelated,ru:=os.read_entire_file(fmt.tprintf("%s/untouched-receipt",base),context.allocator)
	defer delete(unrelated)
	assert(ru==nil && string(unrelated)==string(actual5[:]))
	record,rr:=os.read_entire_file(fmt.tprintf("%s/record-v3-0.bin",base),context.allocator)
	defer delete(record)
	assert(rr==nil && string(record)=="legacy record fixture")
	suspend,rs:=os.read_entire_file(fmt.tprintf("%s/campaign-suspend/latest.suspend",base),context.allocator)
	defer delete(suspend)
	assert(rs==nil && string(suspend)=="legacy suspend fixture")
	fmt.println("PASS Story receipts: fixed wire and prefix, failure/race preserve bytes, no links/FIFO, profile fd and independent profile, no legacy changes")
}
