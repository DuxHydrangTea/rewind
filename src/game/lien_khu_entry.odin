package game

import rl "vendor:raylib"

lien_khu_shortcut :: proc() -> bool {
    return rl.IsKeyPressed(.F9) && (rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL))
}

pack_binding :: proc(s:^Pack_Session) -> bool {
    if s.echo_links { return echo_links_shortcut() }
    return lien_khu_shortcut() if s.district else pack_shortcut()
}

// Display identity is derived from the sealed ordered layout, never a
// spoofable cover title. Imported exact copies keep the same rules/progress.
LIEN_KHU_KEY :: Pack_Digest{
    0x36,0xd9,0x96,0xff,0xf3,0x53,0xc9,0x80,0x20,0x7d,0xe3,0xd7,0xcf,0x77,0xe4,0x36,
    0xde,0xf5,0x34,0x67,0x2b,0x29,0x8a,0x3c,0xca,0x16,0x24,0x52,0x36,0x70,0x56,0x0d,
}
lien_khu_recognize :: proc(layout:^Pack_Layout) -> bool {
    return layout.count==LIEN_KHU_ROOMS && layout.identity==LIEN_KHU_KEY
}

verify_lien_khu_suite :: proc() {
    layout:Pack_Layout
    lien_khu_pack(&layout)
    assert(lien_khu_recognize(&layout))
    old:Pack_Layout
    sample_pack(&old)
    assert(!lien_khu_recognize(&old))
    verify_mixed_core()
    verify_lien_khu_rooms()
    verify_lien_khu_recorder()
    verify_lien_khu_visual()
}
