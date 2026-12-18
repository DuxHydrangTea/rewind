package game

import "../story"
import rl "vendor:raylib"

Story_Journal_Action :: enum {None,Chapter,Scene,Previous,Next,Read,Back,Continue,Rehearse}
Story_Journal :: struct {
	owner:uintptr,
	reading,focus_scene:bool,
	chapter,scene,page:int,
	receipts:Story_Receipts,
}
Story_Journal_View :: struct {
	open,reading,focus_scene,can_continue,can_read,can_rehearse,line_ok:bool,
	ledger:Story_Receipts,
	chapter,next_chapter,scene,page,scene_count,total:int,
	scenes:[4]story.Earned_Scene,
	line:story.Line,
}

story_journal:Story_Journal

story_journal_is_open :: proc(g:^Game) -> bool {
	return g!=nil && story_journal.owner==uintptr(g) && g.mode==.Menu && !story_live(g)
}

story_journal_model :: proc(j:^Story_Journal) -> Story_Journal_View {
	if j==nil || j.chapter<1 || j.chapter>ROOM_COUNT ||
	   j.receipts.cleared<0 || j.receipts.cleared>ROOM_COUNT { return {} }
	v:=Story_Journal_View{open=true,ledger=j.receipts,chapter=j.chapter,
	                      can_continue=j.receipts.cleared<ROOM_COUNT}
	if v.can_continue { v.next_chapter=j.receipts.cleared+1 }
	v.scenes,v.scene_count=story.Earned_Scenes(j.chapter,j.receipts.cleared,j.receipts.optional)
	v.can_read=v.scene_count!=0
	v.can_rehearse=v.can_read && j.chapter<=j.receipts.cleared
	if !v.can_read { return v }
	v.scene=clamp(j.scene,0,v.scene_count-1)
	v.focus_scene=j.focus_scene
	if j.reading {
		line,total,ok:=story.Earned_Line(j.chapter,j.receipts.cleared,j.receipts.optional,v.scene,j.page)
		if ok {
			v.reading,v.line_ok,v.line,v.total,v.page=true,true,line,total,j.page
		}
	}
	return v
}

story_journal_view :: proc(g:^Game) -> Story_Journal_View {
	if !story_journal_is_open(g) { return {} }
	return story_journal_model(&story_journal)
}

story_journal_open :: proc(g:^Game) -> bool {
	if g==nil || g.mode!=.Menu || story_live(g) { return false }
	book:=story_receipts_read()
	story_journal={owner=uintptr(g),chapter=clamp(book.cleared+1,1,ROOM_COUNT),receipts=book}
	return true
}

story_journal_close :: proc(g:^Game) {
	if story_journal_is_open(g) { story_journal={} }
}

story_journal_shortcut :: proc() -> bool {
	return rl.IsKeyPressed(.F3) &&
	       (rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL)) &&
	       (rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT))
}

story_journal_continue :: proc(g:^Game) -> bool {
	if g==nil || g.mode!=.Menu || story_live(g) ||
	   (story_journal_is_open(g) && story_journal.reading) { return false }
	// Re-check a selected profile at the point of the actual start. A
	// previously drawn sheet never authorizes a changed/missing receipt.
	book:=story_receipts_read()
	if book.cleared>=ROOM_COUNT {
		if !story_journal_is_open(g) { return story_journal_open(g) }
		story_journal.receipts=book
		return false
	}
	story_journal_close(g)
	story_launch(g,clamp(book.cleared,0,ROOM_COUNT-1),book.status!=.Disabled,false)
	return true
}

story_journal_rehearse :: proc(g:^Game,chapter:int) -> bool {
	if !story_journal_is_open(g) || story_journal.reading || chapter<1 || chapter>ROOM_COUNT { return false }
	book:=story_receipts_read()
	if chapter>book.cleared {
		story_journal.receipts=book
		return false
	}
	story_journal_close(g)
	story_launch(g,chapter-1,false,true)
	return true
}

story_journal_dispatch :: proc(g:^Game,action:Story_Journal_Action,index:=0) {
	v:=story_journal_view(g)
	if !v.open { return }
	j:=&story_journal
	switch action {
	case .None: return
	case .Back:
		if v.reading { j.reading=false }
		else { story_journal_close(g) }
	case .Continue:
		if !v.reading && v.can_continue { story_journal_continue(g) }
	case .Rehearse:
		if !v.reading && v.can_rehearse { story_journal_rehearse(g,v.chapter) }
	case .Chapter:
		if !v.reading && index>=1 && index<=ROOM_COUNT {
			j.chapter,j.scene,j.page,j.focus_scene=index,0,0,false
		}
	case .Scene:
		if v.can_read && index>=0 && index<v.scene_count {
			j.scene,j.page,j.focus_scene=index,0,true
		}
	case .Read:
		if !v.reading && v.can_read { j.reading,j.focus_scene=true,true; j.page=0 }
	case .Previous:
		if v.reading && v.page>0 { j.page-=1 }
	case .Next:
		if v.reading && v.page+1<v.total { j.page+=1 }
	}
}

story_journal_input :: proc(g:^Game,b:UI_Buttons,c:Controls) {
	v:=story_journal_view(g)
	if !v.open { return }
	if b.back || story_journal_shortcut() {
		story_journal_dispatch(g,.Back)
		return
	}
	if a,i:=story_journal_mouse(v); a!=.None {
		story_journal_dispatch(g,a,i)
		return
	}
	if !v.reading {
		if b.practice { story_journal_dispatch(g,.Rehearse); return }
		if c.action { story_journal_dispatch(g,.Continue); return }
		if b.confirm { story_journal_dispatch(g,.Read); return }
		if b.left { story_journal.focus_scene=false }
		if b.right && v.can_read { story_journal.focus_scene=true }
	} else {
		if b.left { story_journal_dispatch(g,.Previous) }
		if b.right || b.confirm { story_journal_dispatch(g,.Next) }
	}
	d:=int(b.down)-int(b.up)
	if d==0 { return }
	if v.reading || story_journal.focus_scene {
		story_journal_dispatch(g,.Scene,clamp(v.scene+d,0,max(0,v.scene_count-1)))
	} else {
		story_journal_dispatch(g,.Chapter,clamp(v.chapter+d,1,ROOM_COUNT))
	}
}
