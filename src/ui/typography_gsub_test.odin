package ui

import "core:testing"

gs16 :: proc(b: []byte, off,value: int) { b[off]=u8(value>>8); b[off+1]=u8(value) }

gs_fixture :: proc() -> [80]byte {
    b:[80]byte
    gs16(b[:],0,1); gs16(b[:],4,10); gs16(b[:],6,30); gs16(b[:],8,44)
    gs16(b[:],10,1); copy(b[12:16],[]byte{'l','a','t','n'}); gs16(b[:],16,8)
    gs16(b[:],18,4); gs16(b[:],24,65535); gs16(b[:],26,1)
    gs16(b[:],30,1); copy(b[32:36],[]byte{'l','i','g','a'}); gs16(b[:],36,8)
    gs16(b[:],40,1)
    gs16(b[:],44,1); gs16(b[:],46,4)
    gs16(b[:],48,4); gs16(b[:],52,1); gs16(b[:],54,8)
    gs16(b[:],56,1); gs16(b[:],58,18); gs16(b[:],60,1); gs16(b[:],62,8)
    gs16(b[:],64,1); gs16(b[:],66,4)
    gs16(b[:],68,12); gs16(b[:],70,2); gs16(b[:],72,11)
    gs16(b[:],74,1); gs16(b[:],76,1); gs16(b[:],78,10)
    return b
}

@(test)
test_gsub_ligature_settings_script_spacing_and_truncation :: proc(t: ^testing.T) {
    b:=gs_fixture()
    on,_:=parse_font_settings(`"liga" on`,false)
    off,_:=parse_font_settings(`"liga" off`,false)
    glyphs:=make([dynamic]int,context.temp_allocator)
    append(&glyphs,10,11,13)
    ot_substitute(b[:],&glyphs,on,0)
    testing.expect(t,len(glyphs)==2 && glyphs[0]==12 && glyphs[1]==13)
    for scenario in 0..<3 {
        clear(&glyphs); append(&glyphs,10,11)
        if scenario==2 do copy(b[12:16],[]byte{'a','r','a','b'})
        ot_substitute(b[:],&glyphs,scenario==0 ? off : on,scenario==1 ? f32(1) : f32(0))
        testing.expect(t,len(glyphs)==2 && glyphs[0]==10,"disabled, spaced or unrelated script must not substitute")
    }
    b=gs_fixture()
    for n in 0..<len(b) {
        clear(&glyphs); append(&glyphs,10,11)
        ot_substitute(b[:n],&glyphs,on,0)
        testing.expect(t,len(glyphs)==2 && glyphs[0]==10,"truncated table must be ignored")
    }
}

@(test)
test_gsub_single_and_alternate :: proc(t: ^testing.T) {
    b:[24]byte
    gs16(b[:],0,2); gs16(b[:],2,12); gs16(b[:],4,2)
    gs16(b[:],6,17); gs16(b[:],8,18)
    gs16(b[:],12,1); gs16(b[:],14,2); gs16(b[:],16,10); gs16(b[:],18,11)
    glyphs:=make([dynamic]int,context.temp_allocator); append(&glyphs,11)
    testing.expect(t,ot_gsub_apply(b[:],0,1,1,&glyphs,0) && glyphs[0]==18)
    b={}
    gs16(b[:],0,1); gs16(b[:],2,16); gs16(b[:],4,1); gs16(b[:],6,8)
    gs16(b[:],8,2); gs16(b[:],10,20); gs16(b[:],12,21)
    gs16(b[:],16,1); gs16(b[:],18,1); gs16(b[:],20,10)
    glyphs[0]=10
    testing.expect(t,ot_gsub_apply(b[:],0,3,2,&glyphs,0) && glyphs[0]==21,"alternate value selects the requested glyph")
}
