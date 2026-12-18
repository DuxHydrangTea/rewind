package game

import "core:fmt"
import "core:hash"
import "core:os"
import rp "../replay"

FERRY_CLEAR_MAGIC :: u32(0x31434652) // RFC1
FERRY_CLEAR_BYTES :: 24

ferry_clear_bytes :: proc(id:int,mode:Ferry_Play_Mode,key:u64) -> (out:[FERRY_CLEAR_BYTES]byte) {
    rt_u32(out[:],0,FERRY_CLEAR_MAGIC)
    rt_u32(out[:],4,u32(id)|u32(mode)<<16)
    rt_u64(out[:],8,key)
    rt_u64(out[:],16,hash.fnv64a(out[:16]))
    return
}

ferry_progress_path :: proc(root:string,key:u64,mode:Ferry_Play_Mode) -> string {
    if root=="" || !editor_catalog_dir_ok(root) { return "" }
    top:=pk_child(root,"ga-doi-ben")
    defer delete(top)
    layout:=pk_child(top,fmt.tprintf("progress-v1-%016x",key))
    defer delete(layout)
    return pk_child(layout,"solo" if mode==.Solo else "duo")
}

ferry_clear_leaf :: proc(dir:string,id:int) -> string {
    return fmt.tprintf("%s/room-%d.clear",dir,id)
}

ferry_clear_read :: proc(dir:string,id:int,mode:Ferry_Play_Mode,key:u64) -> bool {
    if dir=="" || id<FERRY_FIRST || id>=FERRY_FIRST+FERRY_COUNT { return false }
    f,n,err:=rp.open_bounded(ferry_clear_leaf(dir,id),FERRY_CLEAR_BYTES-1,FERRY_CLEAR_BYTES)
    if err!="" || n!=FERRY_CLEAR_BYTES { return false }
    defer os.close(f)
    b:[FERRY_CLEAR_BYTES]byte
    return rp.read_exact(f,b[:]) && b==ferry_clear_bytes(id,mode,key)
}

ferry_clear_commit :: proc(root:string,id:int,mode:Ferry_Play_Mode,key:u64) -> bool {
    if id<FERRY_FIRST || id>=FERRY_FIRST+FERRY_COUNT { return false }
    dir:=ferry_progress_path(root,key,mode)
    defer delete(dir)
    if dir=="" { return false }
    if ferry_clear_read(dir,id,mode,key) { return true }
    leaf:=ferry_clear_leaf(dir,id)
    if ss_leaf_state(leaf)!=.None { return false }
    if e:=os.mkdir_all(dir,SS_PRIVATE_DIR); e!=nil && e!=.Exist { return false }
    stage:=ss_stage(dir,".clear-*")
    if stage=="" { return false }
    defer delete(stage)
    candidate:=fmt.tprintf("%s/mark",stage)
    defer { _ = os.remove(candidate); _ = os.remove(stage) }
    value:=ferry_clear_bytes(id,mode,key)
    if !ss_stage_file(stage,"mark",value[:]) { return false }
    if e:=os.link(candidate,leaf); e!=nil { return ferry_clear_read(dir,id,mode,key) }
    _ = os.remove(candidate)
    _ = os.remove(stage)
    ss_sync_dir(dir)
    return true
}

ferry_progress_key :: proc() -> u64 {
    // Exact ordered geometry/docks rather than file text, translated title,
    // bindings or a player's results.
    return rf_order_hash()
}

ferry_visit_restore :: proc(s:^Ferry_Session) {
    root:=rec_directory()
    defer delete(root)
    if root=="" { return }
    s.layout_key=ferry_progress_key()
    for mode in Ferry_Play_Mode {
        dir:=ferry_progress_path(root,s.layout_key,mode)
        defer delete(dir)
        s.unlocked[mode]=1
        for i in 0..<FERRY_COUNT {
            if !ferry_clear_read(dir,FERRY_FIRST+i,mode,s.layout_key) { break }
            s.cleared[mode][i]=true
            s.unlocked[mode]=min(FERRY_COUNT,i+2)
        }
    }
}

ferry_accept_portal :: proc(g:^Game,selection:^int) {
    if !ferry_owned(g) || g.ferry_practice || g.mode!=.Review || !g.finished_run ||
       g.ferry_id<FERRY_FIRST || g.ferry_id>=FERRY_FIRST+FERRY_COUNT { return }
    s:=&ferry_session
    mode:=g.ferry_mode
    n:=g.ferry_id-FERRY_FIRST
    if n>=s.unlocked[mode] { return }
    pos:=g.level.portal
    if !overlap(g.hero.body,{pos.x-26,pos.y-40,52,90}) { return }
    s.cleared[mode][n]=true
    s.unlocked[mode]=min(FERRY_COUNT,max(s.unlocked[mode],n+2))
    selection^=s.unlocked[mode]
    root:=rec_directory()
    defer delete(root)
    if root!="" && s.layout_key!=0 { _ = ferry_clear_commit(root,g.ferry_id,mode,s.layout_key) }
}
