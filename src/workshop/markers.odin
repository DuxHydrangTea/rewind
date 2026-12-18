package workshop

Marker_Report :: struct {problem:string,marked:[CELL_COUNT]bool,gate_allowed:bool}
Mark :: proc(report:^Marker_Report, indices:..int) {
	for i in indices { if Valid_Cell(i) { report.marked[i]=true } }
}

Check_Markers :: proc(r:^Room,height,margin:int) -> (report:Marker_Report) {
	if !Valid_Cell(r.spawn) || !Valid_Cell(r.exit) ||
		(r.checkpoint!=-1 && !Valid_Cell(r.checkpoint)) {
		report.problem="Place one spawn and one exit."
		return
	}
	has_gate:=r.gate_cell!=-1 || r.switch_cell!=-1
	if has_gate && (!Valid_Cell(r.gate_cell) || !Valid_Cell(r.switch_cell)) {
		report.problem="Place a switch and its gate as a pair."
		Mark(&report,r.switch_cell,r.gate_cell)
		return
	}
	markers:=[5]int{r.spawn,r.exit,r.checkpoint,r.switch_cell,r.gate_cell}
	for marker,j in markers {
		if marker<0 { continue }
		for prev in markers[:j] {
			if prev==marker { report.problem="Keep the markers on separate cells."; Mark(&report,marker); return }
		}
		if r.cells[marker]!=.Empty {
			report.problem="A marker overlaps terrain or a device."
			Mark(&report,marker)
			return
		}
	}
	if has_gate {
		if r.gate_cell<COLS || (r.gate_cell/COLS+1)*WORLD_CELL>=height-margin {
			report.problem="Gate must fit two cells above the void."
			Mark(&report,r.gate_cell)
			return
		}
		report.gate_allowed=true
	}
	for marker,j in ([2]int{r.spawn,r.checkpoint}) {
		if marker<0 { continue }
		below:=marker+COLS
		if !Valid_Cell(below) || r.cells[below]!=.Solid {
			dynamic_floor:=Valid_Cell(below) && (r.cells[below]==.Crumble || r.cells[below]==.Belt || r.cells[below]==.Ferry || r.cells[below]==.Ferry_Left)
			if dynamic_floor { report.problem="A restart must stand on permanent ground, not a device." }
			else { report.problem="Spawn needs a solid cell beneath it." if j==0 else "Checkpoint needs a solid cell below." }
			Mark(&report,marker,below)
			return
		}
	}
	return
}
