package game

// Every room uses the same Workshop V8 cells, validators and runtime as
// exported player rooms. There is no per-room collision override or grant.
LIEN_KHU_ROOMS :: 7
LIEN_KHU_EN :: [LIEN_KHU_ROOMS]string{
    "Wind to Wire", "Stream Landing", "Belt at the Beat", "Flooded Brake",
    "Timed Release", "Two Shores", "The Relief Route",
}
LIEN_KHU_VI :: [LIEN_KHU_ROOMS]string{
    "Gió đón cáp", "Đáp dòng", "Băng tải theo nhịp", "Van tới phanh",
    "Buông đúng pha", "Hai đường qua bờ", "Đường nối cứu hộ",
}

lien_khu_pack :: proc(l:^Pack_Layout) {
    l^={}
    l.count=LIEN_KHU_ROOMS
    assert(pack_name_set(&l.name,&l.name_len,"Liên Khu"))
    names:=LIEN_KHU_EN
    notes:=[LIEN_KHU_ROOMS]string{
        "Ride the updraft to reach the grip before pressing E.\nLấy đà trong luồng gió lên, rồi bám cáp bằng E.",
        "Let go above the channel. Let the current do some work, then swim to shore.\nBuông trên kênh, xuôi dòng rồi bơi lên bờ.",
        "The belt moves your solid echo. Use it as a step to the gate and cross when it opens.\nBăng tải chở bóng làm bậc; chờ cổng mở nhịp.",
        "Ride to the valve bank. Raise the water, swim up, then leave an echo on the brake while the gate is open.\nĐi cáp đến van, nâng nước và đặt bóng lên phanh khi cổng mở.",
        "The cable won't wait for the floor. Time your departure so the lit platform catches your release.\nChọn lúc bám và buông để đáp lên sàn đang hiện.",
        "Either follow the flooded route or stay dry on the high cable. Both banks reach the same exit.\nXuôi dòng dưới nước hoặc giữ khô trên đường cáp.",
        "Use wind, the switch and the timed deck. Miss the upper branch? The lower dock has a rescue control.\nDùng gió, cần gạt và sàn theo pha. Rẽ nhầm thì dùng cần cứu ở bến dưới.",
    }
    for &r,i in l.rooms[:l.count] {
        assert(pack_name_set(&r.name,&r.name_len,names[i]))
        r.meta=editor_default_metadata()
        assert(editor_notes_set(&r.meta.notes,notes[i]))
        lien_khu_board(&r.board,i)
    }
    assert(pack_seal(l))
}

lien_cell :: proc(x,y:int)->int { return y*ED_COLS+x }
lien_node :: proc(x,y:int)->u8 { return u8(lien_cell(x,y)+1) }
lien_rail :: proc(r:^Editor_Room,i,ax,ay,bx,by,span:int,branch:=0,cx:=0,cy:=0) {
    r.cable_rails[i]={lien_node(ax,ay),lien_node(bx,by),lien_node(cx,cy) if branch>0 else 0,u8(branch),u16(span)}
}

lien_khu_board :: proc(r:^Editor_Room,i:int) {
    assert(i>=0 && i<LIEN_KHU_ROOMS)
    switch i {
    case 0:
        r^=sample_board(1,8,18,7)
        sample_row(r,9,0,8,.Solid)
        sample_row(r,8,14,19,.Solid)
        for y in 4..=8 { sample_row(r,y,4,8,.Wind,6) }
        lien_rail(r,0,8,5,15,7,180)
    case 1:
        r^=sample_board(1,8,18,7)
        sample_row(r,9,0,3,.Solid)
        sample_row(r,10,9,13,.Solid)
        for y in 8..=9 { sample_row(r,y,14,19,.Solid) }
        assert(editor_tide_paint(r,0,lien_cell(9,7),lien_cell(13,9),0x29))
        lien_rail(r,0,3,8,10,6,154)
    case 2:
        r^=sample_board(1,8,18,6)
        sample_row(r,9,0,5,.Solid)
        sample_row(r,9,6,13,.Belt,1)
        for y in 7..=8 { sample_row(r,y,14,19,.Solid) }
        assert(editor_beat_put(r,.Shutter,lien_cell(15,6),0,false,360,0))
        assert(editor_beat_put(r,.Shutter,lien_cell(15,5),0,false,360,0))
    case 3:
        r^=sample_board(1,8,19,6)
        r.checkpoint=lien_cell(14,6)
        sample_row(r,9,0,3,.Solid)
        sample_row(r,9,6,7,.Solid)
        sample_row(r,10,8,13,.Solid)
        for y in 7..=9 { sample_row(r,y,14,19,.Solid) }
        assert(editor_tide_paint(r,0,lien_cell(8,6),lien_cell(13,9),0x19))
        assert(editor_tide_valve(r,0,lien_cell(7,8),2))
        assert(editor_beat_put(r,.Shutter,lien_cell(17,6),0,false,360,0))
        assert(editor_beat_put(r,.Brake,lien_cell(15,6),0,false,360,0))
        lien_rail(r,0,2,8,6,7,124)
    case 4:
        r^=sample_board(1,8,18,7)
        sample_row(r,9,0,4,.Solid)
        sample_row(r,8,12,19,.Solid)
        lien_rail(r,0,3,8,8,6,152)
        assert(editor_beat_put(r,.Phase,lien_cell(9,7),0,false,480,0))
    case 5:
        r^=sample_board(1,6,18,7)
        sample_row(r,7,0,4,.Solid)
        sample_row(r,10,5,14,.Solid)
        for y in 8..=9 { sample_row(r,y,15,19,.Solid) }
        assert(editor_tide_paint(r,0,lien_cell(5,7),lien_cell(14,9),0x29))
        lien_rail(r,0,3,6,17,6,200)
    case 6:
        r^=sample_board(1,8,18,6)
        sample_row(r,9,0,4,.Solid)
        sample_row(r,9,10,13,.Solid)
        sample_row(r,7,14,19,.Solid)
        for y in 4..=8 { sample_row(r,y,2,5,.Wind,6) }
        assert(editor_beat_put(r,.Phase,lien_cell(11,6),0,false,1200,0))
        lien_rail(r,0,5,5,11,8,152,1,10,5)
        lien_rail(r,1,11,8,13,8,172,2,16,3)
        r.cable_switch[0]=lien_node(2,8)
        r.cable_switch[1]=lien_node(10,8)
    }
    r.mix=true
}
