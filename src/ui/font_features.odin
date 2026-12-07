package ui

import "core:c"
import "core:math"
import "core:strings"
import im "../../vendor/imgui"
import sdl "vendor:sdl2"
import tt "vendor:stb/truetype"

feature_substitution :: proc(settings: Font_Settings) -> bool {
    for i in 0..<settings.n do if settings.entries[i].tag!=0x6b65726e do return true
    return false
}

// Both measurement and paint consume the same substituted glyph run. Keep the
// DOM string intact; glyphs are rasterized by index, including unmapped alternates.
feature_text :: proc(font: ^im.Font, size: f32, text: string, features: Font_Settings, spacing: f32, kerning: Font_Kerning) -> ^Native_Text {
    if !feature_substitution(features) || text_needs_shaping(text) || font==nil || font.Sources==nil || size<=0 || size>512 || len(text)>4096 do return nil
    for &e in g_shaped_text {
        if e.font==font && e.size==size && e.text==text && e.features==features && e.spacing==spacing && e.kerning==kerning {
            e.frame=g_frame; return &e
        }
    }
    if !native_text_make_room() do return nil
    src:=font.Sources
    if src.FontData==nil || src.FontDataSize<=0 do return nil
    bytes:=(cast([^]byte)src.FontData)[:int(src.FontDataSize)]
    info:tt.fontinfo
    if !bool(tt.InitFont(&info,cast([^]u8)src.FontData,0)) do return nil
    glyphs:=make([dynamic]int,context.temp_allocator)
    for r in text {
        gid:=int(tt.FindGlyphIndex(&info,r))
        if gid==0 do return nil // preserve the existing fallback-font path
        append(&glyphs,gid)
    }
    ot_substitute(ot_layout_table(bytes,"GSUB"),&glyphs,features,spacing)
    scale:=tt.ScaleForPixelHeight(&info,size)
    gpos:=ot_layout_table(bytes,"GPOS")
    lookups:[256]int
    nk:=ot_kern_lookups(gpos,lookups[:])
    positions:=make([]f32,len(glyphs),context.temp_allocator)
    pen:f32
    minx,miny,maxx,maxy:=0,0,0,0
    ascent,descent,gap:c.int
    tt.GetFontVMetrics(&info,&ascent,&descent,&gap)
    baseline:=f32(ascent)*scale
    for gid,i in glyphs {
        if gid<0 || gid>=int(info.numGlyphs) do return nil
        if i>0 && kerning!=.None {
            advance:=0
            if len(gpos)>0 { advance,_=ot_pair_advance(gpos,lookups[:nk],glyphs[i-1],gid) }
            else { advance=int(tt.GetGlyphKernAdvance(&info,c.int(glyphs[i-1]),c.int(gid))) }
            pen+=f32(advance)*scale
        }
        positions[i]=pen
        x0,y0,x1,y1:c.int
        tt.GetGlyphBitmapBoxSubpixel(&info,c.int(gid),scale,scale,pen-math.floor(pen),baseline-math.floor(baseline),&x0,&y0,&x1,&y1)
        minx=min(minx,int(math.floor(pen))+int(x0)); maxx=max(maxx,int(math.floor(pen))+int(x1))
        miny=min(miny,int(math.floor(baseline))+int(y0)); maxy=max(maxy,int(math.floor(baseline))+int(y1))
        advance,lsb:c.int
        tt.GetGlyphHMetrics(&info,c.int(gid),&advance,&lsb)
        pen+=f32(advance)*scale+spacing
    }
    w,h:=maxx-minx+8,maxy-miny+8
    if w<=0 || h<=0 || w>8192 || h>1024 || w*h>2*1024*1024 do return nil
    total:=w*h
    for e in g_shaped_text do total+=len(e.pixels)
    if total>4*1024*1024 do return nil
    pixels:=make([]u32,w*h)
    for gid,i in glyphs {
        bw,bh,bx,by:c.int
        x:=positions[i]
        bitmap:=tt.GetGlyphBitmapSubpixel(&info,scale,scale,x-math.floor(x),baseline-math.floor(baseline),c.int(gid),&bw,&bh,&bx,&by)
        if bitmap==nil do continue
        for yy in 0..<int(bh) do for xx in 0..<int(bw) {
            dx,dy:=int(math.floor(x))+int(bx)-minx+4+xx,int(math.floor(baseline))+int(by)-miny+4+yy
            if dx<0 || dy<0 || dx>=w || dy>=h do continue
            a:=u32(bitmap[yy*int(bw)+xx]); old:=pixels[dy*w+dx]>>24
            pixels[dy*w+dx]=0xffffff|((a+old*(255-a)/255)<<24)
        }
        tt.FreeBitmap(bitmap,nil)
    }
    append(&g_shaped_text,Native_Text{font=font,size=size,text=strings.clone(text),advance=max(0,pen),
        w=w,h=h,pixels=pixels,frame=g_frame,features=features,spacing=spacing,kerning=kerning,offset_x=f32(minx),offset_y=f32(miny)})
    return &g_shaped_text[len(g_shaped_text)-1]
}

native_text_make_room :: proc() -> bool {
    if len(g_shaped_text)<256 do return true
    victim:=-1
    for e,i in g_shaped_text do if e.frame!=g_frame && (victim<0 || e.frame<g_shaped_text[victim].frame) do victim=i
    if victim<0 do return false
    e:=&g_shaped_text[victim]
    if e.texture!=nil do sdl.DestroyTexture(e.texture)
    delete(e.text); delete(e.pixels); unordered_remove(&g_shaped_text,victim)
    return true
}

draw_feature_text :: proc(dl: ^im.DrawList, font: ^im.Font, size: f32, pos: im.Vec2, color: u32, text: string, features: Font_Settings, spacing: f32, kerning: Font_Kerning) -> bool {
    if g_renderer==nil do return false
    e:=feature_text(font,size,text,features,spacing,kerning)
    if e==nil do return false
    if e.texture==nil {
        e.texture=sdl.CreateTexture(g_renderer,.RGBA32,.STATIC,c.int(e.w),c.int(e.h))
        if e.texture==nil do return false
        sdl.UpdateTexture(e.texture,nil,raw_data(e.pixels),c.int(e.w*4))
        sdl.SetTextureBlendMode(e.texture,.BLEND)
    }
    x,y:=pos.x+e.offset_x-4,pos.y+e.offset_y-4
    shaped_image_clipped(dl,im.TextureID(uintptr(e.texture)),x,y,x+f32(e.w),y+f32(e.h),color,im.DrawList_GetClipRectMin(dl),im.DrawList_GetClipRectMax(dl))
    return true
}
