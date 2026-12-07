package ui

import "core:testing"
import "core:strings"
import im "../../vendor/imgui"
import html "../html"
import dom "../dom"
import css "../css"

settings_child :: proc(sheet: string) -> Computed {
    doc:=html.parse(`<div class="g"><span class="i"></span></div>`)
    defer dom.free_tree(doc)
    rules,_:=css.parse(sheet)
    defer css.free_rules(&rules)
    styles,_:=compute_styles(doc,&rules,800,600)
    defer free_styles(styles)
    for node,c in styles do if node.attrs["class"]=="i" do return c
    return {}
}

@(test)
test_font_settings_grammar_and_cascade :: proc(t: ^testing.T) {
    for value in ([]string{`"kern" off, "liga" on`, `'ss01' 2`, `normal`}) {
        _,ok:=parse_font_settings(value,false); testing.expect(t,ok)
    }
    for value in ([]string{`"wght"`, `"abc" 1`, `"abcde" 1`, `"wght" nan`, `"wght" 1px`, `"wght" 1,`, `"wght" 1,,"wdth" 2`}) {
        _,ok:=parse_font_settings(value,true); testing.expectf(t,!ok,"invalid variation: %s",value)
    }
    for value in ([]string{`"kern" -1`, `"liga" 1.5`, `"liga" bogus`}) {
        _,ok:=parse_font_settings(value,false); testing.expectf(t,!ok,"invalid feature: %s",value)
    }
    a,ok:=parse_font_settings(`"wdth" 90, "wght" 400, "wght" 650`,true)
    b,_:=parse_font_settings(`'wght' 650, 'wdth' 90`,true)
    testing.expect(t,ok && a==b && a.n==2,"canonical identity and last tag wins")
    caps,_:=parse_font_settings(`"WGHT" 650`,true)
    testing.expect(t,caps.entries[0].tag!=a.entries[1].tag,"OpenType tags are case sensitive")
    c:=settings_child(`.g{font-feature-settings:"kern" off;font-variation-settings:"wght" 650;hyphens:none}`)
    testing.expect(t,c.font_features.n==1 && c.font_variations.n==1 && c.hyphens==.None)
    testing.expect_value(t,font_effective_kerning(c.font_kerning,c.font_features),Font_Kerning.None)
    reset:=settings_child(`.g{font-feature-settings:"kern" off;font-variation-settings:"wght" 650;hyphens:none}.i{font:20px serif}`)
    testing.expect(t,reset.font_features.n==0 && reset.font_variations.n==0 && reset.hyphens==.None,"font shorthand resets settings, not hyphens")
    testing.expect(t,css_supports_decl("font-feature-settings",`"kern" off`))
    testing.expect(t,css_supports_decl("font-variation-settings",`"wght" 650`))
    testing.expect(t,css_supports_decl("hyphens","manual"))
    // A font-face weight range is a descriptor, never an element property.
    faces:=css.parse_faces_only(`@font-face{font-family:Variable;src:url(test.woff2);font-weight:100 900;font-weight:bogus}`)
    defer css.free_faces(&faces)
    testing.expect(t,len(faces)==1 && faces[0].weight==100 && faces[0].weight_max==900,"property validation must not discard a descriptor range or its valid fallback")
    testing.expect(t,!css_supports_decl("font-weight","100 900"))
}

@(test)
test_font_features_real_glyphs_measurement_and_cache :: proc(t: ^testing.T) {
    data:=#load("../../vendor/imgui/imgui/misc/fonts/Roboto-Medium.ttf")
    cfg:=im.FontConfig{FontData=raw_data(data),FontDataSize=i32(len(data))}
    font:=im.Font{FontSize=32,Sources=&cfg,SourcesCount=1}
    defer shaped_text_clear()
    on,_:=parse_font_settings(`"liga" on`,false)
    off,_:=parse_font_settings(`"liga" off`,false)
    a:=feature_text(&font,32,"office",on,0,.None)
    if !testing.expect(t,a!=nil) do return
    advance:=a.advance
    ink:=false
    for p in a.pixels do if p>>24>0 do ink=true
    testing.expect(t,ink,"substituted glyph run has rasterized ink")
    b:=feature_text(&font,32,"office",off,0,.None)
    if !testing.expect(t,b!=nil) do return
    testing.expect(t,abs(advance-b.advance)>0.05,"fixture ligatures must change the advance")
    probe:=Inline_Item{kind=.Word,font=&font,fsize=32,em=1,text="office",font_features=on,font_kerning=.None}
    testing.expect(t,abs(word_width(&probe)-advance)<0.001,"layout uses the exact painted run")
    spaced:=feature_text(&font,32,"office",on,1,.None)
    testing.expect(t,spaced!=nil && spaced.advance>advance+5,"spacing disables optional ligatures and preserves spacing")
    testing.expect(t,len(g_shaped_text)==3,"cache identity includes settings and spacing")
    _=feature_text(&font,32,"office",on,0,.None)
    testing.expect_value(t,len(g_shaped_text),3)
}

@(test)
test_hyphens_wrapping_intrinsic_and_reflow :: proc(t: ^testing.T) {
    advances:[128]f32
    for &a in advances do a=10
    font:=im.Font{FontSize=20,IndexAdvanceX={Size=128,Capacity=128,Data=&advances[0]}}
    defer text_metrics_clear()
    for mode in ([]Hyphens{.Manual,.None,.Auto}) {
        b:=new(Box); b.is_inline=true; b.hyphens=mode
        append(&b.inlines,Inline_Item{kind=.Word,text=strings.clone("ab\u00adcd"),font=&font,fsize=20,em=1,lh=1,hyphens=mode})
        defer free_layout(b)
        b.width_mc=true; layout_box(b,0,0,100)
        testing.expect(t,b.w==40)
        b.width_mc=true; b.width_minc=true; layout_box(b,0,0,100)
        testing.expect(t,b.w==(mode==.None ? f32(40) : f32(30)))
        b.width_minc=false; b.width_mc=false
        layout_box(b,0,0,30)
        if mode==.None { testing.expect(t,len(b.inlines)==1 && b.inlines[0].w==40) }
        else {
            testing.expect(t,len(b.inlines)==2 && b.inlines[0].hyphenated && b.inlines[1].y>b.inlines[0].y)
            testing.expect(t,hyphen_display(b.inlines[0].text,true)=="ab-")
        }
        layout_box(b,0,0,100)
        testing.expect(t,len(b.inlines)==1 && !b.inlines[0].hyphenated && b.inlines[0].text=="ab\u00adcd" && b.inlines[0].w==40,"wide reflow restores source without retaining generated hyphens")
    }
}

@(test)
test_font_settings_layout_propagation :: proc(t: ^testing.T) {
    doc:=html.parse(`<div style='font-feature-settings:"kern" off; font-variation-settings:"wght" 650;hyphens:none'>AB<span>CD</span></div>`)
    defer dom.free_tree(doc)
    rules,_:=css.parse("")
    defer css.free_rules(&rules)
    styles,_:=compute_styles(doc,&rules,800,600)
    defer free_styles(styles)
    root:=build_layout(doc,styles,"")
    defer free_layout(root)
    check_font_style(root,t)
}

check_font_style :: proc(b: ^Box,t: ^testing.T) {
    for it in b.inlines {
        if it.kind==.Word && len(it.text)>0 {
            testing.expect(t,it.font_kerning==.None && it.font_features.n==1 && it.hyphens==.None,"inline inherits effective font settings")
        }
    }
    for c in b.children do check_font_style(c,t)
}
