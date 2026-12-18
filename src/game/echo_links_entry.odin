package game

import rl "vendor:raylib"

echo_links_shortcut :: proc() -> bool {
    return rl.IsKeyPressed(.F10) && (rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL)) &&
        (rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT))
}

// Recognition is content-addressed, never inferred from a display title.
ECHO_LINKS_KEY :: Pack_Digest{
    0x75,0xbe,0x26,0xff,0xc1,0x56,0x86,0x2d,0x21,0x11,0xef,0x08,0x37,0xb1,0xd2,0x4f,
    0xaa,0x10,0x18,0xef,0x00,0xf1,0x8e,0x8f,0xf3,0x17,0x13,0x3d,0x87,0x24,0x94,0x71,
}
echo_links_recognize :: proc(layout:^Pack_Layout) -> bool {
    return layout.count==PACK_ROOMS && pack_format(layout)==PACK_OPTICAL_VERSION && layout.identity==ECHO_LINKS_KEY
}

verify_echo_links_suite :: proc() {
    manifest:Pack_Layout
    echo_links_pack(&manifest)
    assert(echo_links_recognize(&manifest))
    roundtrip,encoded:=pack_encode(&manifest)
    assert(encoded)
    defer delete(roundtrip)
    // Transport checksums cannot give the V9 content an older scope.
    roundtrip[3],roundtrip[4]='1',PACK_VERSION
    resealed:=pack_envelope_digest(roundtrip)
    copy(roundtrip[40:PACK_HEADER],resealed[:])
    assert(!pack_decode(roundtrip,&manifest))
    lien_khu_pack(&manifest)
    assert(!echo_links_recognize(&manifest))
    verify_echo_links_core()
    verify_echo_links_boundaries()
    verify_echo_overlap()
    verify_echo_links_rooms()
    verify_echo_links_visual()
    verify_echo_links_recorder()
}
