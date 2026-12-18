package story

// Canonical dialogue only. The five Campaign layouts, real gates, and
// trigger state belong to game; these lines never affect a physics step.
Speaker :: enum {Linh, Mai, Kha}
Beat :: enum {
    Prologue,
    Contact_1, Clear_1,
    Contact_2, Clear_2,
    Contact_3, Clear_3,
    Contact_4, Clear_4,
    Contact_5, Finale,
    Extra_2, Extra_4,
}

Line :: struct {
    speaker: Speaker,
    vi, en: string,
}

Title :: proc(vi:bool) -> string {
    return "Năm giây còn lại" if vi else "The Last Five Seconds"
}

CHAPTERS :: [5][2]string{
    {"Trở lại trạm", "Back to the Station"},
    {"Bến vắng", "An Empty Dock"},
    {"Chữ ký phong tỏa", "The Lockdown Signature"},
    {"Người đứng lại", "The One Who Stayed"},
    {"Cổng dịch vụ", "The Service Gate"},
}

Chapter :: proc(stage:int,vi:bool) -> string {
    if stage<0 || stage>=len(CHAPTERS) { return "" }
    titles:=CHAPTERS
    return titles[stage][0 if vi else 1]
}

// Read-only to callers. Each subtitle is a complete playable beat in both
// languages; none of the optional beats is needed for the main revelation.
@(private)
prologue := [?]Line{
    {.Mai,"Linh, trạm gọi. Cô nghe rõ không?","Linh, this is the station. Can you hear me?"},
    {.Linh,"Nghe. Tôi quay lại tìm anh Kha. Bộ đàm dự phòng của anh ấy vẫn ở chỗ tôi.","I hear you. I came back for Kha. I've still got his spare radio."},
    {.Linh,"Lúc mất sóng, anh ấy vẫn đang gọi tên từng người.","He was still calling names when the signal cut out."},
    {.Mai,"Tôi còn nghe được máy bảo trì. Cứ để kênh này mở.","I've still got a signal from Maintenance. Keep this channel open."},
}
@(private)
contact_1 := [?]Line{
    {.Mai,"Mé sàn trước mặt cô gãy từ đêm phong tỏa.","That ledge broke the night of the lockdown."},
    {.Linh,"Nếu tôi mất hút vài giây, chị cứ nói tiếp.","If I drop out for a few seconds, keep talking."},
    {.Mai,"Tôi không ngắt máy đâu.","I won't cut the line."},
}
@(private)
clear_1 := [?]Line{
    {.Linh,"Nếu tôi lùi năm giây, chị có quên những gì vừa thấy không?","If I go back five seconds, do you forget what you saw?"},
    {.Mai,"Chỉ cô lùi. Trạm không lùi; bóng cô để lại vẫn ở đó.","Only you go back. The station doesn't, and neither do the solid echoes you leave."},
    {.Kha,"Tôi cũng không quên. Linh, cô còn giữ máy của tôi đấy chứ?","I remember too. Linh, you still have my radio, right?"},
    {.Linh,"Còn. Anh nghe được là tốt rồi.","I do. It's good to hear you."},
}
@(private)
contact_2 := [?]Line{
    {.Kha,"Chốt cầu còn dùng được. Đêm đó chúng tôi mở bằng tay, chẳng chờ được phòng điều khiển.","The bridge latch still works. That night we opened it by hand. No time to wait for Control."},
    {.Mai,"Theo báo cáo, lúc khóa trạm thì bến đã trống.","The report says the dock was empty when the station locked down."},
    {.Kha,"Tôi đứng ngay ở bến. Ai báo trống?","I was standing on that dock. Who called it empty?"},
}
@(private)
clear_2 := [?]Line{
    {.Linh,"Chị Mai, dòng đó trong báo cáo lấy từ đâu?","Mai, where did that line in the report come from?"},
    {.Mai,"Bảng báo không còn tín hiệu. Tôi đã lấy đó làm bằng chứng.","The board showed no signals. I took that as proof."},
    {.Kha,"Máy đếm tín hiệu. Tôi đếm người.","The board counted signals. I counted people."},
}
@(private)
contact_3 := [?]Line{
    {.Mai,"Đêm đó kim áp vượt vạch đỏ. Ống góp bắt đầu rung.","That night the pressure went into the red. The main pipe started shaking."},
    {.Kha,"Lúc đèn đỏ bật, tôi còn đứng với đội sơ tán.","I was still with the evacuation crew when the alarm lights came on."},
    {.Linh,"Chị biết họ còn ở trong không?","Did you know they were still inside?"},
    {.Mai,"Tôi đã không hỏi lại.","I didn't check."},
}
@(private)
clear_3 := [?]Line{
    {.Mai,"Bàn đạp nhận tải thì cửa mở. Còn lệnh khóa đêm đó do tôi ký, để chặn áp trước khi ống vỡ.","Weight opened that door. The lockdown was different. I signed it to cut off the pressure before the pipe burst."},
    {.Linh,"Vậy sao báo cáo ghi trạm tự khóa?","Then why does the report say it was automatic?"},
    {.Mai,"Tôi để nguyên. Tôi sợ họ hỏi ai còn ở trong.","I left that line in. I was afraid they'd ask who was still inside."},
    {.Kha,"Tôi còn ở trong. Lần này cứ để nguyên câu đó.","I was still inside. Leave that line in this time."},
}
@(private)
contact_4 := [?]Line{
    {.Kha,"Đêm đó đội sơ tán xuống bến thấp. Tôi đứng lại cho đến khi người cuối lên bè.","That night the evacuation crew took the lower dock. I stayed until the last person got on the ferry."},
    {.Linh,"Anh làm sao biết họ cập bờ?","How did you know they made it across?"},
    {.Kha,"Họ gọi sang báo đủ người. Họ đếm người trên bè, đâu có đếm tôi.","They radioed from the far side. Everybody aboard was safe. I wasn't aboard."},
}
@(private)
clear_4 := [?]Line{
    {.Mai,"Tôi mở lại báo cáo rồi. Anh Kha, tôi đang ghi lời anh.","I've reopened the report. Kha, I'm taking down your account."},
    {.Kha,"Ghi cả chỗ tôi đứng. Tôi sẽ chờ Linh ở tay quay, phía bên kia tia quét cuối.","Write down where I stood. I'll wait for Linh at the handwheel, past the last laser."},
    {.Linh,"Anh cứ giữ máy mở. Tôi tới ngay.","Keep the radio on. I'm coming."},
}
@(private)
contact_5 := [?]Line{
    {.Linh,"Anh Kha! Tôi qua được tia quét rồi. Cổng còn mở được không?","Kha! I made it past the laser. Can we still get this gate open?"},
    {.Kha,"Tôi đã tháo thanh giằng. Tôi giữ tay quay, cô mở chốt còn lại.","I've freed the brace. I'll hold the handwheel while you release the latch."},
    {.Mai,"Tôi thấy hai tín hiệu ở cổng. Lần này tôi đợi cả hai người qua.","I've got two signals at the gate. This time I'll wait for both of you to cross."},
}
@(private)
finale := [?]Line{
    {.Mai,"Bổ sung báo cáo: Tôi ký lệnh phong tỏa để chặn áp. Đội sơ tán vẫn còn trong trạm khi cửa khóa.","Correction to the log: I signed the lockdown to cut off the pressure. The evacuation crew was still inside."},
    {.Kha,"Ghi tôi làm chứng. Rồi cho tôi đứng ngoài này một lát đã.","Put me down as a witness. Then let me stand out here a minute."},
    {.Linh,"Anh cầm lại máy đi. Hết ca rồi.","Take your radio back. Shift's over."},
    {.Mai,"Linh? Hai người nghe rõ không?","Linh? Can you both hear me?"},
    {.Linh,"Chúng tôi nghe rõ.","We hear you."},
}

@(private)
extra_2 := [?]Line{
    {.Kha,"Bến cúp đèn, tôi lấy búa gõ vào tay vịn. Người bên kia bèn gõ trả.","When the dock went dark, I knocked on the railing with my hammer. Someone knocked back."},
    {.Linh,"Vậy mà trong loa tôi tưởng tiếng đường ống.","Over the radio, I thought that was the pipes."},
}
@(private)
extra_4 := [?]Line{
    {.Kha,"Có cậu mang dép đi trong nhà xuống bè. Rơi mất một chiếc mà cứ đòi quay lại nhặt.","One lad showed up in house slippers. Lost one and kept trying to go back for it."},
    {.Linh,"Anh nói sao?","What did you tell him?"},
    {.Kha,"Tôi bảo hết ca tìm. Thế là cậu ấy chịu bước lên.","We'd look after the shift. That got him on board."},
}

Lines :: proc(beat:Beat) -> []Line {
    switch beat {
    case .Prologue: return prologue[:]
    case .Contact_1: return contact_1[:]
    case .Clear_1: return clear_1[:]
    case .Contact_2: return contact_2[:]
    case .Clear_2: return clear_2[:]
    case .Contact_3: return contact_3[:]
    case .Clear_3: return clear_3[:]
    case .Contact_4: return contact_4[:]
    case .Clear_4: return clear_4[:]
    case .Contact_5: return contact_5[:]
    case .Finale: return finale[:]
    case .Extra_2: return extra_2[:]
    case .Extra_4: return extra_4[:]
    }
    return nil
}
