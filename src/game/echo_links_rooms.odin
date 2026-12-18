package game

// Portable Workshop V9 geometry: no hard-coded runtime behavior for any room.
ECHO_LINKS_ROOMS :: 7
ECHO_LINKS_EN :: [ECHO_LINKS_ROOMS]string{
    "Light on the Line", "A Current Remembers", "In Time with Light", "The Rising Trace",
    "Borrowed Footing", "Two Entrances", "The Right Frequency",
}
ECHO_LINKS_VI :: [ECHO_LINKS_ROOMS]string{
    "Vệt sáng trên cáp", "Dòng nước ghi nhớ", "Bắt nhịp ánh sáng", "Vệt bay lên",
    "Bậc của bóng", "Hai lối vào", "Đúng tần số",
}

echo_links_pack :: proc(l:^Pack_Layout) {
    l^={}
    l.count=ECHO_LINKS_ROOMS
    assert(pack_name_set(&l.name,&l.name_len,"Vệt & Máy"))
    notes:=[ECHO_LINKS_ROOMS]string{
        "Let the recorded track open the light gate before taking the cable across the gap.\nPhát dấu vọng để mở cổng sáng, rồi bám cáp qua vực.",
        "The valve fills the channel. Record a path across its current; play it back from the dry bank.\nMở van cho kênh đầy, ghi đoạn xuôi dòng rồi phát lại từ bờ khô.",
        "The light gate has its own deadline. Watch the independent Rhythm shutter before starting the recording playback.\nCổng sáng có hạn riêng. Quan sát cửa Nhịp trước khi phát dấu vọng.",
        "The overhead sensor needs a jump in the updraft; record it on the way to the marked landing.\nNhảy trong luồng gió lên để ghi được dấu vọng qua cảm biến trên cao.",
        "Use the retained solid echo as a springboard to the grip. Its separate moving track handles the gate.\nĐứng trên bóng rắn để bật tới tay cáp; dấu vọng chạy riêng sẽ mở cổng.",
        "Choose the flooded channel or the dry cable after the light gate. Either entrance reaches the same far bank.\nSau cổng sáng, chọn lối dưới nước hoặc đường cáp khô. Cả hai cùng tới bờ bên kia.",
        "A track can pass over the wrong sensor without opening its gate. Return to the marked area to record the other channel.\nDấu vọng có thể đi qua cảm biến khác kênh mà không mở cổng. Quay lại vùng ghi để lấy đúng kênh.",
    }
    names:=ECHO_LINKS_EN
    for &room,i in l.rooms[:l.count] {
        assert(pack_name_set(&room.name,&room.name_len,names[i]))
        room.meta=editor_default_metadata()
        assert(editor_notes_set(&room.meta.notes,notes[i]))
        echo_links_board(&room.board,i)
    }
    assert(pack_seal(l))
}

echo_links_channel :: proc(r:^Editor_Room,index:int, a,b,console,sensor,gate:[2]int,ticks:=0,record:=240) {
    assert(editor_trace_zone_put(r,index,lien_cell(a[0],a[1]),lien_cell(b[0],b[1]),record))
    c:=&r.trace_channels[index]
    c.button=lien_node(console[0],console[1])
    c.sensor=lien_node(sensor[0],sensor[1])
    c.gate=lien_node(gate[0],gate[1])
    c.gate_ticks=u16(ticks)
}

echo_links_board :: proc(r:^Editor_Room,i:int) {
    assert(i>=0 && i<ECHO_LINKS_ROOMS)
    switch i {
    case 0:
        r^=sample_board(1,8,18,8)
        sample_row(r,9,0,12,.Solid)
        sample_row(r,9,16,19,.Solid)
        sample_row(r,8,6,6,.Thorns)
        sample_row(r,6,10,10,.Solid)
        echo_links_channel(r,0,{5,8},{6,8},{3,8},{4,8},{10,8})
        lien_rail(r,0,12,8,17,8,140)
    case 1:
        r^=sample_board(1,8,18,8)
        sample_row(r,9,0,3,.Solid)
        sample_row(r,10,4,10,.Solid)
        sample_row(r,9,11,19,.Solid)
        sample_row(r,9,8,8,.Thorns)
        sample_row(r,6,14,14,.Solid)
        assert(editor_tide_paint(r,0,lien_cell(4,7),lien_cell(10,9),0x19))
        assert(editor_tide_valve(r,0,lien_cell(3,8),2))
        echo_links_channel(r,0,{8,8},{8,9},{2,8},{7,9},{14,8})
    case 2:
        r^=sample_board(1,8,18,8)
        sample_row(r,9,0,19,.Solid)
        sample_row(r,8,5,5,.Thorns)
        sample_row(r,6,9,12,.Solid)
        echo_links_channel(r,0,{4,8},{5,8},{2,8},{3,8},{9,8},325)
        assert(editor_beat_put(r,.Shutter,lien_cell(12,7),0,false,360,0))
        assert(editor_beat_put(r,.Shutter,lien_cell(12,8),0,false,360,0))
    case 3:
        r^=sample_board(1,8,18,8)
        sample_row(r,9,0,19,.Solid)
        sample_row(r,8,8,8,.Thorns)
        for y in 4..=8 { sample_row(r,y,3,5,.Wind,6) }
        sample_row(r,6,12,12,.Solid)
        echo_links_channel(r,0,{7,8},{8,8},{2,8},{4,5},{12,8})
    case 4:
        r^=sample_board(1,8,18,6)
        sample_row(r,9,0,3,.Solid)
        sample_row(r,8,4,4,.Solid)
        sample_row(r,7,5,5,.Solid)
        sample_row(r,7,6,7,.Belt,1)
        sample_row(r,7,16,19,.Solid)
        echo_links_channel(r,0,{6,6},{7,6},{2,8},{4,7},{12,5})
        lien_rail(r,0,10,4,17,6,200)
    case 5:
        r^=sample_board(1,8,18,9)
        sample_row(r,9,0,8,.Solid)
        sample_row(r,8,4,4,.Thorns)
        sample_row(r,6,7,7,.Solid)
        sample_row(r,10,9,19,.Solid)
        assert(editor_tide_paint(r,0,lien_cell(9,9),lien_cell(15,9),0x29))
        echo_links_channel(r,0,{3,8},{4,8},{2,8},{3,8},{7,8})
        lien_rail(r,0,8,8,17,8,200)
    case 6:
        r^=sample_board(6,8,18,8)
        sample_row(r,9,0,14,.Solid)
        sample_row(r,8,3,3,.Thorns)
        sample_row(r,8,9,9,.Thorns)
        sample_row(r,6,11,13,.Solid)
        sample_row(r,9,17,19,.Solid)
        echo_links_channel(r,0,{3,8},{4,8},{5,8},{4,8},{11,8})
        echo_links_channel(r,1,{8,8},{9,8},{7,8},{8,8},{13,8})
        lien_rail(r,0,14,8,18,8,135)
        r.exit=lien_cell(19,8)
    }
    r.mix=true
}
