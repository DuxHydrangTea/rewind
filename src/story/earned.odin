package story

// A closed projection of the committed receipt prefix supplied by game.
// Opening a dialogue in the live room isn't a receipt. Optional scenes
// are listed in authored chapter order, not claimed as a play-time log.
Scene_Kind :: enum {Prologue, Contact, Exit, Optional, Finale}
Earned_Scene :: struct {beat:Beat,kind:Scene_Kind}

Earned_Scenes :: proc(chapter,cleared:int, optional:[5]bool) -> (entries:[4]Earned_Scene, count:int) {
	if cleared<1 || cleared>len(CHAPTERS) || chapter<1 || chapter>cleared { return }
	for opened,i in optional {
		if opened && (i>=cleared || (i!=1 && i!=3)) { return }
	}

	contacts:=[5]Beat{.Contact_1,.Contact_2,.Contact_3,.Contact_4,.Contact_5}
	exits:=[5]Beat{.Clear_1,.Clear_2,.Clear_3,.Clear_4,.Finale}
	if chapter==1 {
		entries[count]={.Prologue,.Prologue}
		count+=1
	} else if optional[chapter-1] {
		entries[count]={.Extra_2 if chapter==2 else .Extra_4,.Optional}
		count+=1
	}
	entries[count]={contacts[chapter-1],.Contact}
	entries[count+1]={exits[chapter-1],.Finale if chapter==len(CHAPTERS) else .Exit}
	count+=2
	return
}

// A value copy; the viewer never gets write access to the canonical slice.
// Both locales and the original speaker come from the same authored line.
Earned_Line :: proc(chapter,cleared:int, optional:[5]bool,index,page:int) -> (line:Line,total:int,ok:bool) {
	entries,count:=Earned_Scenes(chapter,cleared,optional)
	if index<0 || index>=count { return }
	lines:=Lines(entries[index].beat)
	if page<0 || page>=len(lines) { return }
	return lines[page],len(lines),true
}
