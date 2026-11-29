package ui

import "core:testing"
import "core:math"
import css "../css"
import dom "../dom"
import html "../html"

@(test)
cascade_components_rollback_crosses_shorthands :: proc(t: ^testing.T) {
    cases := []struct { sheet, inline: string, want: [4]f32 }{
        {`@layer a,b; @layer a{.x{margin:1px 2px 3px 4px}} @layer b{.x{margin:9px;margin-left:revert-layer}}`, "", {9,9,9,4}},
        {`@layer a,b; @layer a{.x{margin-left:3px}} @layer b{.x{margin-left:99px;margin:revert-layer}}`, "", {0,0,0,3}},
        {`@layer a,b; @layer a{.x{margin-left:3px}} @layer b{.x{margin-left:99px;all:revert-layer}}`, "", {0,0,0,3}},
        {`@layer a,b; @layer a{.x{margin-left:4px}} @layer b{.x{margin-inline-start:9px;margin-left:revert-layer}}`, "", {0,0,0,4}},
        {`@layer a,b; @layer b{.x{margin:5px!important}} @layer a{.x{margin:99px!important;margin-left:revert-layer!important}}`, "", {99,99,99,5}},
        {`.x{margin:7px}`, `margin:99px;margin-left:revert-layer`, {99,99,99,7}},
        {`.x{direction:var(--missing, rtl);margin-inline-start:17px}`, "", {0,17,0,0}},
        {`html{writing-mode:vertical-rl}.x{all:var(--missing, initial);margin-inline-start:17px}`, "", {0,0,0,17}},
    }
    for c in cases {
        actual := declaration_order_compute(c.sheet, c.inline)
        testing.expectf(t, actual.margin == c.want, "%s / %s => %v, want %v", c.sheet, c.inline, actual.margin, c.want)
    }
}

@(test)
cascade_components_omitted_values_reset :: proc(t: ^testing.T) {
    c := declaration_order_compute(`.x{border-left-color:red;border-left-width:17px;border:solid;
        flex-direction:column;flex-wrap:wrap;flex-flow:row;
        column-width:40px;columns:2;outline-color:red;outline:solid}`)
    testing.expect_value(t, c.border_w[3], f32(3))
    testing.expect_value(t, c.border_c[3], c.color)
    testing.expect(t, c.flex_dir == .Row && !c.flex_wrap)
    testing.expect_value(t, c.col_width, f32(0))
    testing.expect_value(t, c.outline_c, c.color)
    upper:=declaration_order_compute(`.x{font:ITALIC BOLD 18px/2 MONOSPACE;flex-flow:COLUMN WRAP}`)
    testing.expectf(t,upper.italic && fw_css(upper.weight)==700 && upper.font_size==18 && upper.font_family==.Mono,
        "uppercase font: italic=%v weight=%d size=%v family=%v",upper.italic,fw_css(upper.weight),upper.font_size,upper.font_family)
    testing.expect(t,upper.flex_dir==.Column && upper.flex_wrap)
}

@(test)
cascade_components_css_wide_against_parent_and_ua :: proc(t: ^testing.T) {
    root := html.parse(`<html><body><main style="width:180px;color:red;font-weight:500;line-height:2;padding:11px"><h2 id="heading"></h2><button></button><span></span><div></div><pre></pre></main></body></html>`)
    defer dom.free_tree(root)
    rules, keys := css.parse(`h2{font-weight:unset;color:initial;font-size:revert} button{background-color:initial;padding:unset;border:initial}
        span{display:initial;width:inherit;padding:inherit} div{font:16px monospace} pre{font-family:revert}`)
    defer css.free_rules(&rules); defer css.free_keyframes(&keys)
    styles, _ := compute_styles(root, &rules)
    defer free_styles(styles)
    h := styles[dom.find_first(root, "h2")]
    b := styles[dom.find_first(root, "button")]
    s := styles[dom.find_first(root, "span")]
    d := styles[dom.find_first(root, "div")]
    testing.expect_value(t, h.weight, Font_Weight(500))
    testing.expect(t,!h.has_font_size && !styles[dom.find_first(root,"pre")].has_font_family)
    testing.expect(t, h.color != 0xff0000)
    testing.expect(t, !b.has_bg && b.padding == ([4]f32{}))
    testing.expect(t, b.border_style_none == ([4]bool{true,true,true,true}))
    testing.expect(t, s.has_width && s.width == 180 && s.padding == ([4]f32{11,11,11,11}))
    testing.expect(t, s.display_inline)
    testing.expect_value(t, d.line_height, f32(1.3))
}

@(test)
cascade_components_family_rollbacks :: proc(t: ^testing.T) {
    c := declaration_order_compute(`@layer a,b;
        @layer a{.x{font:italic 500 18px/2 monospace;background:blue;border:4px solid blue;
            flex:2 3 40px;grid-template-columns:11px 22px;border-image:linear-gradient(red,blue) 11}}
        @layer b{.x{font:20px serif;font-size:revert-layer;background:red;background-color:revert-layer;
            border:9px solid red;border-left-color:revert-layer;flex:5 6 70px;flex-basis:revert-layer;
            grid:30px / 40px;grid-template-columns:revert-layer;
            border-image:linear-gradient(red,blue) 22 / 3 / 2 repeat;border-image-slice:revert-layer}}`)
    testing.expect_value(t,c.font_size,f32(18))
    testing.expect(t,!c.italic && fw_css(c.weight)==400 && c.font_family==.Serif)
    testing.expect_value(t,c.line_height,f32(1.3))
    testing.expect_value(t,c.bg,u32(0x0000ff))
    testing.expect(t,c.border_w[3]==9 && c.border_c[3]==0x0000ff && c.border_c[0]==0xff0000)
    testing.expect(t,c.flex_grow==5 && c.flex_shrink==6 && c.flex_basis==40)
    testing.expect(t,c.grid_track_n==2 && c.grid_tracks[0].value==11 && c.grid_tracks[1].value==22)
    testing.expect(t,c.grid_row_track_n==1 && c.grid_row_tracks[0].value==30)
    testing.expect_value(t,c.bimg.slice[0],f32(11))
}

@(test)
cascade_components_inherit_preserves_percentages_motion_and_grid :: proc(t: ^testing.T) {
    root:=html.parse(`<html><body><main><div></div></main></body></html>`)
    defer dom.free_tree(root)
    rules,keys:=css.parse(`main{width:50%;padding:10%;font-size:10px;grid-column:2 / span 3;
        animation-duration:3s;transition-property:opacity;transition-duration:2s}
        div{width:inherit;padding:inherit;font-size:20px;grid-column:inherit;
        animation:Fade 1s LiNeAr ReVeRsE FoRwArDs PaUsEd;animation-duration:inherit;transition:inherit}
        @keyframes Fade{from{opacity:0}to{opacity:1}}`)
    defer css.free_rules(&rules); defer css.free_keyframes(&keys)
    styles,_:=compute_styles(root,&rules,800,600,keys[:])
    defer free_styles(styles)
    parent:=styles[dom.find_first(root,"main")]
    child:=styles[dom.find_first(root,"div")]
    testing.expect(t,child.has_width && child.width_pct && child.width==0.5)
    testing.expect(t,child.padding_pct[0] && abs(child.padding_frac[0]-0.1)<0.0001)
    testing.expect(t,!parent.anim.active && child.anim.active && child.anim.dur==3)
    testing.expect(t,child.anim.name=="Fade" && child.anim.reverse && child.anim.fill_after && child.anim.paused)
    testing.expect_value(t,child.trans[.Opacity].dur,f32(2))
    testing.expect(t,child.grid_col_start==2 && child.grid_col_span==3)
    testing.expect_value(t,child.grid_lines[3],"span 3")
}

@(test)
cascade_components_inherit_transform_parts :: proc(t: ^testing.T) {
    root:=html.parse(`<html><body><main><div></div><span></span><i></i></main></body></html>`)
    defer dom.free_tree(root)
    rules,keys:=css.parse(`main{translate:10px;transform:translateX(20px)}
        div{rotate:90deg;transform:inherit} span{translate:inherit;transform:none}
        i{translate:5px;transform:initial}`)
    defer css.free_rules(&rules); defer css.free_keyframes(&keys)
    styles,_:=compute_styles(root,&rules)
    defer free_styles(styles)
    a:=x_resolve(styles[dom.find_first(root,"div")].xform,100,100)
    b:=x_resolve(styles[dom.find_first(root,"span")].xform,100,100)
    c:=x_resolve(styles[dom.find_first(root,"i")].xform,100,100)
    testing.expect(t,abs(a[0,3])<0.001 && abs(a[1,3]-20)<0.001)
    testing.expect(t,abs(b[0,3]-10)<0.001 && abs(b[1,3])<0.001)
    testing.expect(t,abs(c[0,3]-5)<0.001 && abs(c[1,3])<0.001)
    testing.expect(t,abs(a[0,0]-math.cos(f32(math.PI/2)))<0.001)
}

@(test)
cascade_components_named_lines_and_transparent_border :: proc(t: ^testing.T) {
    root:=html.parse(`<html><body><main><div></div></main></body></html>`)
    defer dom.free_tree(root)
    rules,keys:=css.parse(`main{display:grid;grid-template-columns:[side-start] 20px [side-end content-start] 60px [content-end]}
        div{grid-column:content;border:4px solid transparent}`)
    defer css.free_rules(&rules); defer css.free_keyframes(&keys)
    styles,_:=compute_styles(root,&rules)
    defer free_styles(styles)
    c:=styles[dom.find_first(root,"div")]
    testing.expect(t,c.grid_col_start==2 && c.grid_col_span==1)
    testing.expect(t,c.border_w[0]==4 && c.border_c[0]==COLOR_TRANSPARENT)
}

@(test)
cascade_components_initial_inline_has_no_border_advance :: proc(t: ^testing.T) {
    root:=html.parse(`<html><body><p><span>green</span></p></body></html>`)
    defer dom.free_tree(root)
    rules,keys:=css.parse(`span{all:initial;color:green}`)
    defer css.free_rules(&rules); defer css.free_keyframes(&keys)
    styles,_:=compute_styles(root,&rules)
    defer free_styles(styles)
    layout:=build_layout(root,styles,"")
    defer free_layout(layout)
    index:=make(map[^dom.Node]^Box,context.temp_allocator)
    test_style_box_index(layout,&index)
    paragraph:=index[dom.find_first(root,"p")]
    if !testing.expect(t,paragraph!=nil && len(paragraph.inlines)>0) do return
    for it in paragraph.inlines {
        testing.expect(t,it.pad_before==0 && it.pad_after==0 && it.ipt==0 && it.ipb==0)
    }
}

@(test)
cascade_components_inherit_image_longhands_and_overflow :: proc(t: ^testing.T) {
    root:=html.parse(`<html><body><main><div></div></main></body></html>`)
    defer dom.free_tree(root)
    rules,keys:=css.parse(`main{background-image:linear-gradient(red,blue),linear-gradient(blue,red);
        background-size:cover,contain;background-position:25% 75%,60% 40%;
        mask-image:url(x.svg);mask-size:contain;mask-position:25% 50%;mask-repeat:no-repeat;overflow-x:hidden}
        div{background-image:inherit;background-size:auto,cover;background-position:inherit;
        mask-image:inherit;mask-size:cover;mask-position:inherit;mask-repeat:inherit;overflow-x:inherit;overflow-y:visible}`)
    defer css.free_rules(&rules); defer css.free_keyframes(&keys)
    styles,_:=compute_styles(root,&rules)
    defer free_styles(styles)
    parent:=styles[dom.find_first(root,"main")]
    child:=styles[dom.find_first(root,"div")]
    testing.expect(t,child.grad.active && len(child.bg_extra)==1)
    if len(child.bg_extra)==1 && len(parent.bg_extra)==1 {
        testing.expect(t,child.bg_extra[0].grad.active && child.bg_extra[0].size==.Cover)
        testing.expect(t,abs(child.bg_extra[0].pos_x-0.6)<0.0001 && abs(child.bg_extra[0].pos_y-0.4)<0.0001)
        testing.expect(t,parent.bg_extra[0].size==.Contain)
    }
    testing.expect(t,child.mask_image.url=="x.svg" && child.mask_image.size==.Cover)
    testing.expect(t,child.mask_image.position==([2]f32{0.25,0.5}) && child.mask_image.no_repeat==([2]bool{true,true}))
    testing.expect(t,child.overflow_kinds==([2]Ovf_Kind{.Hidden,.Auto}) && child.scroll_container)
}
