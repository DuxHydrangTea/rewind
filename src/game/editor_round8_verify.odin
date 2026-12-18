package game

import "core:fmt"
import "core:os"

editor_verify_round8 :: proc() {
	prior:=editor_verifying
	editor_verifying=true
	defer editor_verifying=prior
	l:Pack_Layout
	assert(pack_name_set(&l.name,&l.name_len,"Chùm Phòng"))
	l.count=2
	for i in 0..<l.count {
		r:=&l.rooms[i]
		assert(pack_name_set(&r.name,&r.name_len,fmt.tprintf("Phòng %d",i+1)))
		r.board=editor_default()
		r.board.exit-=i+1
		r.meta=editor_default_metadata()
	}
	assert(pack_seal(&l))
	replay:Editor_Pack_Proofs
	for i in 0..<l.count {
		r:=&l.rooms[i]
		g:=new(Game)
		defer free(g)
		g.practice,g.editor_room=true,1
		assert(editor_room_load(g,&r.board))
		p:=&replay[i]
		p.checksum=editor_checksum(&r.board)
		for g.mode==.Play && p.len<1000 {
			p.tape[p.len]=editor_encode({axis=1})
			p.len+=1
			step(g,{axis=1})
		}
		assert(g.finished_run && p.len>0)
	}
	check:=new(Editor_Pack_Check)
	defer free(check)
	l.rooms[0].board.exit-=4
	assert(pack_seal(&l))
	assert(editor_pack_check_begin(check,&l,&replay,false))
	for check.running { editor_pack_check_step(check) }
	assert(check.ok && check.omitted==1 && replay[0].len==0 && replay[1].len>0)
	assert(editor_notes_set(&l.rooms[0].meta.notes,"Ghi chú riêng không chia sẻ."))
	packet:=editor_pack_export_bytes(&l,&replay)
	defer delete(packet)
	assert(packet!=nil && len(packet)<=ED_PACK_FILE_CAP)
	next:Pack_Layout
	pending:Editor_Pack_Proofs
	assert(editor_pack_unpack(packet,&next,&pending) && next.count==2)
	assert(next.rooms[0].meta.notes.len==0 && next.rooms[1].meta.notes.len==0)
	assert(pending[0].len==0 && pending[1]==replay[1])
	assert(editor_pack_check_begin(check,&next,&pending,true))
	for check.running { editor_pack_check_step(check) }
	assert(check.ok && check.omitted==0)
	assert(editor_pack_open_layout(packet,&next))
	packet[len(packet)-1]~=1
	assert(!editor_pack_unpack(packet,&next,&pending))
	packet[len(packet)-1]~=1

	// A bad room reference stays invalid even with a recomputed digest.
	at:=4
	base_len,has_len:=editor_pack_take(packet,&at,4)
	assert(has_len)
	at+=int(base_len)+1
	previous:=packet[at]
	packet[at]=u8(l.count)
	digest:=editor_digest(packet[:len(packet)-32])
	copy(packet[len(packet)-32:],digest[:])
	assert(!editor_pack_unpack(packet,&next,&pending))
	packet[at]=previous
	digest=editor_digest(packet[:len(packet)-32])
	copy(packet[len(packet)-32:],digest[:])
	assert(editor_pack_open_layout(packet,&next))
	empty:Editor_Pack_Proofs
	plain:=editor_pack_export_bytes(&l,&empty)
	defer delete(plain)
	assert(plain!=nil && string(plain[:4])=="RPK1" && editor_pack_open_layout(plain,&next))
	duplicate:=l
	duplicate.rooms[1].board=duplicate.rooms[0].board
	assert(editor_pack_export_bytes(&duplicate,&empty)==nil)
	assert(editor_pack_path("/tmp","../escaped")=="")
	if dir,set:=os.lookup_env("REWIND_EDITOR_VERIFY_DIR",context.allocator); set && dir!="" {
		defer delete(dir)
		shared,local:=editor_pack_dir(dir,true),editor_pack_dir(dir,false)
		defer delete(shared)
		defer delete(local)
		assert(editor_pack_save(shared,"Editor pack test",&l,&replay))
		assert(!editor_pack_save(shared,"Editor pack test",&l,&empty))
		assert(!editor_pack_save(shared,"../escaped",&l,&empty))
		assert(editor_pack_read(shared,"Editor pack test",&next,&pending) && pending[1]==replay[1])
		assert(editor_pack_list(local).count==0)
		assert(editor_pack_save(local,"Editor pack copy",&next,&pending))
		assert(editor_pack_list(shared).count==1 && editor_pack_list(local).count==1)
		for folder,index in ([2]string{shared,local}) {
			path:=editor_pack_path(folder,"Editor pack test" if index==0 else "Editor pack copy")
			defer delete(path)
			assert(os.remove(path)==nil)
		}
	}
	fmt.println("PASS L8 #18–24: selected UTF-8 pack, no-clobber/isolated copy, bounded bad reference, private notes, scoped revalidated proofs")
}
