package game

import "core:fmt"
import "core:hash"
import "core:os"
import rp "../replay"

// Layout-scoped ordinary clear markers. No times, results, inputs or legacy
// profile data. There are only five recognized leaves and no menu-time writes.
MOMENTUM_CLEAR_MAGIC :: u32(0x31434d52) // RMC1
MOMENTUM_CLEAR_BYTES :: 24

momentum_clear_bytes :: proc(id:int,key:u64) -> (out:[MOMENTUM_CLEAR_BYTES]byte) {
    rt_u32(out[:],0,MOMENTUM_CLEAR_MAGIC)
    rt_u32(out[:],4,u32(id))
    rt_u64(out[:],8,key)
    rt_u64(out[:],16,hash.fnv64a(out[:16]))
    return
}

momentum_progress_path :: proc(root:string,key:u64) -> string {
    if root=="" || !editor_catalog_dir_ok(root) { return "" }
    top:=pk_child(root,"xuong-quan-tinh")
    defer delete(top)
    return pk_child(top,fmt.tprintf("progress-v1-%016x",key))
}

momentum_clear_leaf :: proc(dir:string,id:int) -> string {
    return fmt.tprintf("%s/room-%d.clear",dir,id)
}

momentum_clear_read :: proc(dir:string,id:int,key:u64) -> bool {
    if dir=="" || !rm_room_ok(id) { return false }
    path:=momentum_clear_leaf(dir,id)
    f,n,err:=rp.open_bounded(path,MOMENTUM_CLEAR_BYTES-1,MOMENTUM_CLEAR_BYTES)
    if err!="" || n!=MOMENTUM_CLEAR_BYTES { return false }
    defer os.close(f)
    b:[MOMENTUM_CLEAR_BYTES]byte
    if read,e:=os.read_full(f,b[:]); e!=nil || read!=len(b) { return false }
    return b==momentum_clear_bytes(id,key)
}

momentum_progress_read :: proc(root:string,key:u64) -> int {
    dir:=momentum_progress_path(root,key)
    defer delete(dir)
    if dir=="" { return 0 }
    for i in 0..<MOMENTUM_COUNT {
        if !momentum_clear_read(dir,MOMENTUM_FIRST+i,key) { return i }
    }
    return MOMENTUM_COUNT
}

// Commit is only used after the in-world portal. Publish a synced file with
// an exclusive hard-link (never write or replace anything at an existing leaf).
momentum_clear_commit :: proc(root:string,id:int,key:u64) -> bool {
    if !rm_room_ok(id) { return false }
    dir:=momentum_progress_path(root,key)
    defer delete(dir)
    if dir=="" { return false }
    if momentum_clear_read(dir,id,key) { return true }
    leaf:=momentum_clear_leaf(dir,id)
    if ss_leaf_state(leaf)!=.None { return false }
    if e:=os.mkdir_all(dir,SS_PRIVATE_DIR); e!=nil && e!=.Exist { return false }
    stage:=ss_stage(dir,".clear-*")
    if stage=="" { return false }
    defer delete(stage)
    candidate:=fmt.tprintf("%s/mark",stage)
    defer { _ = os.remove(candidate); _ = os.remove(stage) }
    value:=momentum_clear_bytes(id,key)
    if !ss_stage_file(stage,"mark",value[:]) { return false }
    if e:=os.link(candidate,leaf); e!=nil { return momentum_clear_read(dir,id,key) }
    _ = os.remove(candidate)
    _ = os.remove(stage)
    ss_sync_dir(dir)
    return true
}

momentum_visit_restore :: proc(s:^Momentum_Session) {
    root:=rec_directory()
    defer delete(root)
    if root=="" { return }
    s.layout_key=rm_order_hash()
    done:=momentum_progress_read(root,s.layout_key)
    for i in 0..<done { s.cleared[i]=true }
    s.unlocked=min(MOMENTUM_COUNT,done+1)
}

momentum_accept_portal :: proc(g:^Game,selection:^int) {
    if !momentum_owned(g) || g.momentum_practice || g.mode!=.Review || !g.finished_run ||
       !rm_room_ok(g.momentum_id) { return }
    s:=&momentum_session
    n:=g.momentum_id-MOMENTUM_FIRST
    if n>=s.unlocked { return }
    pos:=g.level.portal
    if !overlap(g.hero.body,{pos.x-26,pos.y-40,52,90}) { return }
    s.cleared[n]=true
    s.unlocked=min(MOMENTUM_COUNT,max(s.unlocked,n+2))
    selection^=s.unlocked
    root:=rec_directory()
    defer delete(root)
    if root!="" && s.layout_key!=0 { _ = momentum_clear_commit(root,g.momentum_id,s.layout_key) }
}
