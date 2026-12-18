package game

// Authored solely from Workshop cells and portable V6 device metadata.
// The pack has no pre-claimed completions; all proof is derived from inputs.
SAMPLE_PACK_ROOMS :: 5

sample_pack :: proc(layout:^Pack_Layout) {
    layout^={}
    layout.count=SAMPLE_PACK_ROOMS
    assert(pack_name_set(&layout.name,&layout.name_len,"Test Benches"))
    names:=[SAMPLE_PACK_ROOMS]string{"The First Echo","Crossing Signal","Wind Split",
        "Valve Relay","Foundry Circuit"}
    notes:=[SAMPLE_PACK_ROOMS]string{
        "One fall leaves a solid foothold. Let the thorns create it, then jump on the echo.\nBóng Đầu Tiên: chạm gai, rồi dùng bóng làm bậc.",
        "Wait for the ferry before stepping off. Ride until the far bank is close.\nTín Hiệu Qua Phà: đợi phà, đi cùng phà, rồi nhảy sang bờ.",
        "The updraft reaches the high deck. The low route has two short thorn jumps.\nNgã Rẽ Gió: chọn luồng gió lên hoặc hai cú nhảy thấp.",
        "Raise the water at the valve, follow the current, and swim onto the high bank.\nVan Tiếp Lực: mở van, theo dòng nước, lên bờ cao.",
        "Flood the channel. On the dry bank, mark the conveyor with one echo and climb it.\nMạch Xưởng Máy: mở van, đi qua nước, để bóng lên băng tải. Thử thêm mục tiêu một bóng và tối đa ba cú nhảy.",
    }
    for &room,i in layout.rooms[:layout.count] {
        assert(pack_name_set(&room.name,&room.name_len,names[i]))
        room.meta=editor_default_metadata()
        assert(editor_notes_set(&room.meta.notes,notes[i]))
        switch i {
        case 0: sample_room_echo(&room.board)
        case 1: sample_room_ferry(&room.board)
        case 2: sample_room_wind(&room.board)
        case 3: sample_room_valve(&room.board)
        case 4:
            sample_room_foundry(&room.board)
            room.meta.rules={1,3,-1,false}
        }
    }
    assert(pack_seal(layout))
}

sample_board :: proc(sx,sy,ex,ey:int)->Editor_Room {
    return {spawn=sy*ED_COLS+sx,exit=ey*ED_COLS+ex,checkpoint=-1,switch_cell=-1,gate_cell=-1}
}

sample_row :: proc(r:^Editor_Room,y,lo,hi:int,cell:Editor_Cell,setting:u8=0) {
    for x in lo..=hi {
        a:=y*ED_COLS+x
        r.cells[a],r.device_tune[a]=cell,setting
    }
}

sample_room_echo :: proc(r:^Editor_Room) {
    r^=sample_board(1,8,18,6)
    sample_row(r,9,0,19,.Solid)
    sample_row(r,8,7,7,.Thorns)
    sample_row(r,8,8,19,.Solid)
    sample_row(r,7,8,19,.Solid)
}

sample_room_ferry :: proc(r:^Editor_Room) {
    r^=sample_board(1,8,18,8)
    r.checkpoint=8*ED_COLS+13
    sample_row(r,9,0,3,.Solid)
    sample_row(r,9,5,5,.Ferry)
    sample_row(r,9,10,19,.Solid)
}

sample_room_wind :: proc(r:^Editor_Room) {
    r^=sample_board(1,8,18,8)
    sample_row(r,9,0,19,.Solid)
    for row in 5..=8 { sample_row(r,row,4,7,.Wind,6) } // strong up
    sample_row(r,6,8,10,.Solid)
    sample_row(r,8,12,12,.Thorns)
    sample_row(r,8,14,14,.Thorns)
}

sample_room_valve :: proc(r:^Editor_Room) {
    r^=sample_board(1,8,18,6)
    sample_row(r,9,0,3,.Solid)
    sample_row(r,10,4,13,.Solid)
    for row in 7..=10 { sample_row(r,row,14,19,.Solid) }
    assert(editor_tide_paint(r,1,6*ED_COLS+4,9*ED_COLS+13,0x15))
    assert(editor_tide_valve(r,1,8*ED_COLS+3,2))
}

sample_room_foundry :: proc(r:^Editor_Room) {
    r^=sample_board(1,8,18,5)
    r.checkpoint=7*ED_COLS+11
    sample_row(r,9,0,4,.Solid)
    sample_row(r,10,5,9,.Solid)
    sample_row(r,8,10,12,.Solid)
    sample_row(r,8,13,16,.Belt,1)
    for row in 6..=8 { sample_row(r,row,17,19,.Solid) }
    sample_row(r,9,10,19,.Solid)
    assert(editor_tide_paint(r,3,6*ED_COLS+5,9*ED_COLS+9,0x15))
    assert(editor_tide_valve(r,3,8*ED_COLS+3,2))
}
