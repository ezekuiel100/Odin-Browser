package ui

import "core:testing"
import "core:strings"
import css "../css"
import dom "../dom"
import html "../html"

CQ_Test_Size :: struct { id: string, w, h: f32 }

cq_test_node :: proc(n: ^dom.Node, id: string) -> ^dom.Node {
    if n.attrs["id"] == id do return n
    for c in n.children do if found := cq_test_node(c, id); found != nil do return found
    return nil
}

cq_test_compute :: proc(sheet: string, sizes: []CQ_Test_Size = nil, markup := `<section id="outer"><article id="inner"><div id="target"></div></article></section>`) -> Computed {
    old_w, old_used, old_dirty := g_container_w, g_container_used, g_container_dirty
    old_h, old_h_used := g_container_h, g_container_h_used
    g_container_h = nil; g_container_h_used = nil
    g_container_w = nil; g_container_used = nil; g_container_dirty = false
    defer {
        delete(g_container_w); delete(g_container_used)
        delete(g_container_h); delete(g_container_h_used)
        g_container_h, g_container_h_used = old_h, old_h_used
        g_container_w, g_container_used, g_container_dirty = old_w, old_used, old_dirty
    }
    root := html.parse(markup)
    defer dom.free_tree(root)
    rules, keys := css.parse(sheet)
    defer css.free_rules(&rules)
    defer css.free_keyframes(&keys)
    styles, _ := compute_styles(root, &rules, 800, 600)
    free_styles(styles)
    for size in sizes do container_size_record(cq_test_node(root, size.id), size.w, size.h)
    styles, _ = compute_styles(root, &rules, 800, 600)
    defer free_styles(styles)
    return styles[cq_test_node(root, "target")]
}

@(test)
cq_requires_eligible_measured_ancestor :: proc(t: ^testing.T) {
    for base in ([]string{"", "section{container-type:inline-size}", "#target{container-type:inline-size}"}) {
        c := cq_test_compute(strings.concatenate({base, `#target{width:10px} @container (min-width:100px){#target{width:90px}}`}, context.temp_allocator))
        testing.expect_value(t, c.width, 10)
    }
    c := cq_test_compute(`section{container:actual / inline-size} #target{width:10px}
        @container missing (min-width:100px){#target{width:90px}}`, {{"outer",400,0}})
    testing.expect_value(t, c.width, 10)
}

@(test)
cq_boolean_conditions_and_unknown_features :: proc(t: ^testing.T) {
    for condition in ([]string{"not (width > 300px)", "(width < 100px) or (width = 200px)", "((width > 100px) and (width < 300px))"}) {
        c := cq_test_compute(strings.concatenate({`section{container-type:inline-size} #target{width:10px} @container `, condition, `{#target{width:90px}}`}, context.temp_allocator), {{"outer",200,0}})
        testing.expectf(t, c.width == 90, "condition %s -> %v", condition, c.width)
    }
    for condition in ([]string{"(future-size: 1)", "not (future-size:1)", "style(--theme:dark)", "(width > 0px) and garbage", "(width > 0px) or (width < 100px) and (width < 900px)"}) {
        c := cq_test_compute(strings.concatenate({`section{container-type:inline-size} #target{width:10px} @container `, condition, `{#target{width:90px}}`}, context.temp_allocator), {{"outer",200,0}})
        testing.expectf(t, c.width == 10, "unsupported/malformed condition %s -> %v", condition, c.width)
    }
}

@(test)
cq_nested_queries_keep_each_container :: proc(t: ^testing.T) {
    sheet := `section{container:outer / inline-size} article{container:inner / inline-size} #target{width:10px}
        @container outer (min-width:300px){@container inner (min-width:200px){#target{width:90px}}}`
    c := cq_test_compute(sheet, {{"outer",100,0}, {"inner",400,0}})
    testing.expect_value(t, c.width, 10)
    d := cq_test_compute(sheet, {{"outer",400,0}, {"inner",250,0}})
    testing.expect_value(t, d.width, 90)
    e := cq_test_compute(sheet, {{"outer",400,0}, {"inner",100,0}})
    testing.expect_value(t, e.width, 10)
}

@(test)
cq_names_are_case_sensitive_lists :: proc(t: ^testing.T) {
    sheet := `section{container-name:Card Other;container-type:inline-size} #target{width:10px}
        @container Card (width > 100px){#target{width:20px}}
        @container Other (width > 100px){#target{height:30px}}
        @container card (width > 100px){#target{width:90px}}`
    c := cq_test_compute(sheet, {{"outer",200,0}})
    testing.expect_value(t, c.width, 20)
    testing.expect_value(t, c.height, 30)
}

@(test)
cq_comma_alternatives_choose_containers_independently :: proc(t: ^testing.T) {
    sheet := `section{container:outer / inline-size} article{container:inner / size} #target{width:10px;height:20px}
        @container absent (width > 1px), outer (width >= 300px){#target{width:90px}}
        @container outer (width < 100px), inner (height > 100px){#target{height:70px}}
        @container outer (width > 1000px), missing (width > 1px){@container inner (height > 100px){#target{width:200px}}}`
    c := cq_test_compute(sheet,{{"outer",400,100},{"inner",200,150}})
    testing.expect_value(t,c.width,90)
    testing.expect_value(t,c.height,70)
}

@(test)
cq_physical_logical_axes_and_container_selection :: proc(t: ^testing.T) {
    for condition in ([]string{"(height >= 150px)", "(block-size:200px)", "(aspect-ratio:2/1)", "(orientation:landscape)", "(100px < height <= 200px)"}) {
        c := cq_test_compute(strings.concatenate({`section{container-type:size} #target{width:10px} @container `, condition, `{#target{width:90px}}`}, context.temp_allocator), {{"outer",400,200}})
        testing.expectf(t, c.width == 90, "%s => %v", condition, c.width)
    }
    // A horizontal inline-size container cannot answer block/height queries.
    c := cq_test_compute(`section{container:outer / size} article{container-type:inline-size} #target{width:10px}
        @container (height >= 150px){#target{width:90px}}`, {{"outer",400,200},{"inner",300,50}})
    testing.expect_value(t, c.width, 90)
    d := cq_test_compute(`section{container-type:inline-size} #target{width:10px}
        @container (height >= 10px){#target{width:90px}}`, {{"outer",400,200}})
    testing.expect_value(t, d.width, 10)
    for condition in ([]string{"(inline-size:300px)", "(height:300px)"}) {
        e := cq_test_compute(strings.concatenate({`section{container-type:inline-size;writing-mode:vertical-rl} #target{width:10px} @container `,condition,`{#target{width:90px}}`},context.temp_allocator), {{"outer",200,300}})
        testing.expect_value(t, e.width, 90)
    }
    f := cq_test_compute(`section{container-type:inline-size;writing-mode:vertical-rl} #target{width:10px}
        @container (block-size > 10px){#target{width:90px}}`, {{"outer",200,300}})
    testing.expect_value(t, f.width, 10)
    zero := cq_test_compute(`section{container-type:size} #target{width:10px}
        @container(aspect-ratio:2/1){#target{width:90px}}`,{{"outer",0,0}})
    testing.expect_value(t,zero.width,10)
    flat := cq_test_compute(`section{container-type:size} #target{width:10px}
        @container(aspect-ratio > 1000/1){#target{width:90px}}`,{{"outer",200,0}})
    testing.expect_value(t,flat.width,90)
}

@(test)
cq_relative_lengths_strict_ranges_and_closest_ancestor :: proc(t: ^testing.T) {
    c := cq_test_compute(`section{container-type:inline-size;font-size:20px} #target{width:10px}
        @container (width >= 10em){#target{width:90px}}`, {{"outer",200,50}})
    testing.expect_value(t, c.width, 90)
    d := cq_test_compute(`section{container-type:inline-size;font-size:24px} #target{width:10px}
        @container (width >= 10em){#target{width:90px}}`, {{"outer",200,50}})
    testing.expect_value(t, d.width, 10)
    e := cq_test_compute(`section,article{container-type:inline-size} #target{width:10px}
        @container (width > 200px){#target{width:90px}}`, {{"outer",600,50},{"inner",200,50}})
    testing.expect_value(t, e.width, 10)
    f := cq_test_compute(`section{container-type:inline-size} #target{width:10px}
        @container (width > 200px){#target{width:90px}}`, {{"outer",200.0005,50}})
    testing.expect_value(t, f.width, 90)
}

@(test)
cq_container_values_and_shorthand_priority :: proc(t: ^testing.T) {
    for entry in ([][2]string{{"container-type","banana"},{"container-name","none Card"},{"container-name","initial Card"},{"container","Card / size extra"},{"container","Card /"},{"container","Card / size / size"}}) {
        testing.expect(t, !css_supports_decl(entry[0],entry[1]))
    }
    a := cq_test_compute(`section{container-type:size;container:Card} #target{width:10px}
        @container Card (width > 100px){#target{width:90px}}`,{{"outer",400,200}})
    testing.expect_value(t, a.width, 10)
    b := cq_test_compute(`section{container:Card / size;container-type:normal} #target{width:10px}
        @container Card (width > 100px){#target{width:90px}}`,{{"outer",400,200}})
    testing.expect_value(t, b.width, 10)
    c := cq_test_compute(`section{container:Card / size;container-name:none} #target{width:10px}
        @container Card (width > 100px){#target{width:90px}}`,{{"outer",400,200}})
    testing.expect_value(t, c.width, 10)
    d := cq_test_compute(`section{container:Card / size} article{container:inherit} #target{width:10px}
        @container Card (width > 300px){#target{width:90px}}`,{{"outer",500,200},{"inner",100,200}})
    testing.expect_value(t,d.width,10)
}

@(test)
cq_layout_content_box_containment_and_nested_convergence :: proc(t: ^testing.T) {
    old_w, old_used, old_h, old_h_used, old_dirty := g_container_w, g_container_used, g_container_h, g_container_h_used, g_container_dirty
    g_container_w = nil; g_container_used = nil; g_container_h = nil; g_container_h_used = nil; g_container_dirty = false
    defer {
        delete(g_container_w); delete(g_container_used); delete(g_container_h); delete(g_container_h_used)
        g_container_w, g_container_used, g_container_h, g_container_h_used, g_container_dirty = old_w, old_used, old_h, old_h_used, old_dirty
    }
    root := html.parse(`<section id="outer"><article id="inner"><div id="target"></div></article></section>`)
    defer dom.free_tree(root)
    rules, keys := css.parse(`section{container:outer / size;width:400px;height:200px;padding:10px;border:5px solid}
        article{container:inner / size;width:100px;height:40px} #target{width:10px;height:20px}
        @container outer (width = 400px) and (height = 200px){article{width:300px}}
        @container inner (width >= 300px){#target{width:90px}}
        @container inner (height > 40px){#target{height:100px}}`)
    defer css.free_rules(&rules); defer css.free_keyframes(&keys)
    styles, _ := compute_styles(root, &rules, 800, 600)
    layout := build_layout(root, styles, "")
    defer { free_layout(layout); free_styles(styles) }
    settle_container_tree(root, &rules, keys[:], &styles, &layout, "", 800, 600)
    testing.expect_value(t, g_container_w[cq_test_node(root,"outer")],400)
    testing.expect_value(t, g_container_h[cq_test_node(root,"outer")],200)
    testing.expect_value(t, styles[cq_test_node(root,"target")].width,90)
    testing.expect_value(t, styles[cq_test_node(root,"target")].height,20)
    testing.expect(t, !g_container_dirty)
}

@(test)
cq_size_containment_ignores_descendants_on_contained_axes :: proc(t: ^testing.T) {
    old_w, old_used, old_h, old_h_used, old_dirty := g_container_w, g_container_used, g_container_h, g_container_h_used, g_container_dirty
    g_container_w = nil; g_container_used = nil; g_container_h = nil; g_container_h_used = nil; g_container_dirty = false
    defer {
        delete(g_container_w); delete(g_container_used); delete(g_container_h); delete(g_container_h_used)
        g_container_w, g_container_used, g_container_h, g_container_h_used, g_container_dirty = old_w, old_used, old_h, old_h_used, old_dirty
    }
    root := html.parse(`<main><section id="full"><div></div></section><section id="inline"><div></div></section><section id="cis"><div></div></section></main>`)
    defer dom.free_tree(root)
    rules, keys := css.parse(`section{width:200px} #full,#cis{container-type:size}
        #inline{container-type:inline-size} #cis{contain-intrinsic-height:70px} div{height:120px}`)
    defer css.free_rules(&rules); defer css.free_keyframes(&keys)
    styles, _ := compute_styles(root,&rules,800,600)
    defer free_styles(styles)
    layout := build_layout(root,styles,"")
    defer free_layout(layout)
    ensure_tab_geometry(layout,800,600)
    testing.expect_value(t,g_container_h[cq_test_node(root,"full")],0)
    testing.expect_value(t,g_container_h[cq_test_node(root,"inline")],120)
    testing.expect_value(t,g_container_h[cq_test_node(root,"cis")],70)
}

@(test)
cq_relative_units_select_axes_and_fallback :: proc(t: ^testing.T) {
    c := cq_test_compute(`section{container-type:size} article{container-type:inline-size}
        #target{width:calc(10cqw + 5cqh);height:10cqmin;padding:1cqmax}`,
        {{"outer",600,400},{"inner",200,100}})
    testing.expect_value(t,c.width,40)
    testing.expect_value(t,c.height,20)
    testing.expect_value(t,c.padding[0],4)
    fallback := cq_test_compute(`#target{width:10cqw;height:10cqh}`)
    testing.expect_value(t,fallback.width,80)
    testing.expect_value(t,fallback.height,60)
    vertical := cq_test_compute(`section{container-type:size;writing-mode:vertical-rl} #target{width:10cqi;height:10cqb}`,
        {{"outer",600,400}})
    testing.expect_value(t,vertical.width,40)
    testing.expect_value(t,vertical.height,60)
}

@(test)
cq_style_custom_properties_without_size_containment :: proc(t: ^testing.T) {
    for condition in ([]string{`style(--theme: dark)`, `style(--theme)`,
        `style((--theme: dark) and (not (--missing)))`,
        `(style(--theme: dark)) and (not style(--theme: light))`}) {
        c := cq_test_compute(strings.concatenate({`section{--theme:dark} #target{width:10px} @container `,
            condition, `{#target{width:90px}}`}, context.temp_allocator))
        testing.expectf(t,c.width==90,"condition %s gave %v",condition,c.width)
    }
    nearest := cq_test_compute(`section{--theme:dark} article{--theme:light} #target{width:10px}
        @container style(--theme:dark){#target{width:90px}}`)
    testing.expect_value(t,nearest.width,10)
    named := cq_test_compute(`section{container-name:Theme;--theme:dark} article{--theme:light} #target{width:10px}
        @container Theme style(--theme:dark){#target{width:90px}}`)
    testing.expect_value(t,named.width,90)
}

@(test)
cq_scroll_state_snapshot_and_evaluation :: proc(t: ^testing.T) {
    old := g_cq_scroll
    g_cq_scroll = make(map[^dom.Node]CQ_Scroll)
    defer { delete(g_cq_scroll); g_cq_scroll = old }
    node: dom.Node
    c := Computed{container_scroll=true}
    styles := make(map[^dom.Node]Computed,context.temp_allocator)
    styles[&node]=c
    b := Box{node=&node,overflow_scroll=true,scroll_y=40,scroll_max=100}
    cq_scroll_snapshot(&b,styles)
    for query in ([]string{`scroll-state(scrollable:top)`, `scroll-state(scrollable:bottom)`,
        `scroll-state((scrollable:top) and (scrollable:bottom))`, `not scroll-state(stuck:top)`}) {
        testing.expectf(t,cq_evaluate(css.container_query_parse(query),c,0,0,&node),"%s",query)
    }
    b.scroll_y=0
    cq_scroll_snapshot(&b,styles)
    testing.expect(t,!cq_evaluate(css.container_query_parse(`scroll-state(scrollable:top)`),c,0,0,&node))
    testing.expect(t,css_supports_decl("container-type","inline-size scroll-state"))
    testing.expect(t,!css_supports_decl("container-type","size inline-size"))
}

@(test)
cq_root_line_height_units :: proc(t: ^testing.T) {
    c := cq_test_compute(`html{font-size:20px;line-height:2} #target{font-size:10px;line-height:3;width:2rlh;height:2lh}`, nil, `<html><body><div id="target"></div></body></html>`)
    testing.expect_value(t,c.width,80)
    testing.expect_value(t,c.height,60)
}

@(test)
cq_style_computed_properties_and_shorthands :: proc(t:^testing.T) {
    base:=`article{color:rgb(255,0,0);font-size:20px;margin:1px 2px 3px 4px;opacity:.5;width:100px} #target{width:10px}`
    for condition in ([]string{`style(color:red)`,`style(font-size:20px)`,`style(margin:1px 2px 3px 4px)`,
        `style(width:5em)`,`style(opacity:.5)`,`style(opacity)`,`style((color:red) and (not (opacity:1)))`}) {
        c:=cq_test_compute(strings.concatenate({base,`@container `,condition,`{#target{width:90px}}`},context.temp_allocator))
        testing.expectf(t,c.width==90,"%s produced %v",condition,c.width)
    }
    for condition in ([]string{`style(color:blue)`,`style(margin:1px)`,`style(opacity:revert)`, `style(opacity:revert-layer)`}) {
        c:=cq_test_compute(strings.concatenate({base,`@container `,condition,`{#target{width:90px}}`},context.temp_allocator))
        testing.expectf(t,c.width==10,"%s produced %v",condition,c.width)
    }
    c:=cq_test_compute(`#target{width:10px} @container style(opacity){#target{width:90px}}`)
    testing.expect_value(t,c.width,10)
}

@(test)
cq_style_registered_values_compute_before_comparison :: proc(t:^testing.T) {
    base:=`@property --distance{syntax:"<length>";inherits:true;initial-value:96px}
        @property --tint{syntax:"<color>";inherits:true;initial-value:red}
        @property --delay{syntax:"<time>";inherits:true;initial-value:1s}
        #target{width:10px}`
    for condition in ([]string{`style(--distance:1in)`,`style(--tint:rgb(255,0,0))`,`style(--delay:1000ms)`,
        `not style(--distance)`,`style(--distance:initial)`}) {
        c:=cq_test_compute(strings.concatenate({base,`@container `,condition,`{#target{width:90px}}`},context.temp_allocator))
        testing.expectf(t,c.width==90,"%s produced %v",condition,c.width)
    }
}

@(test)
cq_sticky_physical_edges_share_geometry :: proc(t:^testing.T) {
    scroller:=Box{w=100,h=100,content_w=100,overflow_hidden=true,overflow_scroll=true,scroll_max=200,scroll_max_x=200,scroll_x=50,scroll_y=50}
    top:=Box{pos=.Sticky,w=20,h=20,inset_has={true,false,false,false}}
    left:=Box{pos=.Sticky,w=20,h=20,inset_has={false,false,false,true}}
    bottom:=Box{pos=.Sticky,y=250,w=20,h=20,inset_has={false,false,true,false}}
    right:=Box{pos=.Sticky,x=250,w=20,h=20,inset_has={false,true,false,false}}
    scroller.children=make([dynamic]^Box,context.temp_allocator)
    append(&scroller.children,&top,&left,&bottom,&right)
    sticky_geometry_tree(&scroller,0,0,100,100)
    testing.expect_value(t,top.sticky_shift[1],50)
    testing.expect_value(t,left.sticky_shift[0],50)
    testing.expect_value(t,bottom.sticky_shift[1],-120)
    testing.expect_value(t,right.sticky_shift[0],-120)
    // A percentage inset resolves against the nearest scrollport.
    top.inset_pct[0]=true; top.inset[0]=.1
    sticky_geometry_tree(&scroller,0,0,100,100)
    testing.expect_value(t,top.sticky_shift[1],60)
}

@(test)
cq_snapped_queries_use_selected_targets :: proc(t:^testing.T) {
    old:=g_cq_scroll; g_cq_scroll=nil
    defer {delete(g_cq_scroll);g_cq_scroll=old}
    a_node,b_node:dom.Node
    a:=Box{node=&a_node,w=100,h=100,snap_align={.Start,.Start}}
    b:=Box{node=&b_node,x=100,y=100,w=100,h=100,snap_align={.Start,.Start}}
    scroller:=Box{w=100,h=100,content_w=100,overflow_scroll=true,scroll_max=100,scroll_max_x=100,
        snap_axis=.Both,snap_strictness=.Mandatory,scroll_x=80,scroll_y=80}
    scroller.children=make([dynamic]^Box,context.temp_allocator);append(&scroller.children,&a,&b)
    styles:=make(map[^dom.Node]Computed,context.temp_allocator)
    c:=Computed{container_scroll=true};styles[&a_node]=c;styles[&b_node]=c
    cq_scroll_snapshot(&scroller,styles)
    testing.expect_value(t,scroller.scroll_x,100)
    testing.expect_value(t,scroller.scroll_y,100)
    testing.expect(t,cq_evaluate(css.container_query_parse(`scroll-state(snapped:both)`),c,0,0,&b_node))
    testing.expect(t,cq_evaluate(css.container_query_parse(`scroll-state(snapped:none)`),c,0,0,&a_node))
    scroller.scroll_x=0;scroller.scroll_y=0
    cq_scroll_snapshot(&scroller,styles)
    testing.expect(t,cq_evaluate(css.container_query_parse(`scroll-state(snapped:both)`),c,0,0,&a_node))
    testing.expect(t,!cq_evaluate(css.container_query_parse(`scroll-state(snapped:both)`),c,0,0,&b_node))
}

@(test)
cq_registered_lengths_inherit_computed_metrics :: proc(t:^testing.T) {
    c:=cq_test_compute(`@property --distance{syntax:"<length>";inherits:true;initial-value:1px}
        section{font-size:20px;--distance:2em} article{font-size:10px} #target{width:10px}
        @container style(--distance:40px){#target{width:90px}}`)
    testing.expect_value(t,c.width,90)
}

@(test)
cq_scroll_snap_layout_settles_styles_and_reflows :: proc(t:^testing.T) {
    old:=g_cq_scroll; g_cq_scroll=nil
    defer {delete(g_cq_scroll);g_cq_scroll=old}
    root:=html.parse(`<section id="scroller"><article id="first"><div id="target"></div></article><article id="second"></article></section>`)
    defer dom.free_tree(root)
    rules,keys:=css.parse(`section{height:100px;overflow:auto;scroll-snap-type:y mandatory}
        article{height:100px;scroll-snap-align:start;container-type:scroll-state}
        #target{height:10px;color:red} @container scroll-state(snapped:y){#target{color:lime}}`)
    defer css.free_rules(&rules);defer css.free_keyframes(&keys)
    styles,_:=compute_styles(root,&rules,400,300)
    layout:=build_layout(root,styles,"")
    defer {free_styles(styles);free_layout(layout)}
    settle_container_tree(root,&rules,keys[:],&styles,&layout,"",400,300)
    testing.expect_value(t,styles[cq_test_node(root,"target")].color,u32(0x00ff00))
    find_box :: proc(b:^Box,n:^dom.Node) -> ^Box {
        if b.node==n do return b
        for c in b.children do if found:=find_box(c,n);found!=nil do return found
        return nil
    }
    scroller:=find_box(layout,cq_test_node(root,"scroller"))
    if !testing.expect(t,scroller!=nil) do return
    scroller.scroll_y=80
    settle_container_tree(root,&rules,keys[:],&styles,&layout,"",400,300)
    testing.expect_value(t,styles[cq_test_node(root,"target")].color,u32(0xff0000))
    testing.expect_value(t,find_box(layout,cq_test_node(root,"scroller")).scroll_y,100)
}

@(test)
cq_scroll_snap_stop_proximity_padding_and_root :: proc(t:^testing.T) {
    nodes:[3]dom.Node
    a:=Box{node=&nodes[0],w=100,h=100,snap_align={.Start,.Start}}
    b:=Box{node=&nodes[1],y=100,w=100,h=100,snap_align={.Start,.Start},snap_stop=true}
    c:=Box{node=&nodes[2],y=200,w=100,h=100,snap_align={.Start,.Start}}
    scroller:=Box{w=100,h=100,overflow_scroll=true,scroll_max=200,snap_axis=.Y,snap_strictness=.Mandatory}
    scroller.children=make([dynamic]^Box,context.temp_allocator);append(&scroller.children,&a,&b,&c)
    scroll_snap_resolve(&scroller)
    scroller.scroll_y=195
    scroll_snap_resolve(&scroller)
    testing.expect_value(t,scroller.scroll_y,100)
    scroller.snap_strictness=.Proximity;scroller.scroll_y=150;b.snap_stop=false
    scroll_snap_resolve(&scroller)
    testing.expect_value(t,scroller.scroll_y,150)
    testing.expect(t,scroller.snap_targets[1]==nil)
    scroller.snap_strictness=.Mandatory;scroller.snap_padding[0]=10;scroller.scroll_y=100
    scroll_snap_resolve(&scroller)
    testing.expect_value(t,scroller.scroll_y,90)
    root_node:=dom.make_node(.Element);defer dom.free_tree(root_node)
    root_node.tag="html"
    html_box:=Box{node=root_node,w=100,h=300,children=scroller.children}
    styles:=make(map[^dom.Node]Computed,context.temp_allocator)
    styles[root_node]=Computed{snap_axis=.Y,snap_strictness=.Mandatory}
    result:=scroll_snap_viewport(&html_box,styles,100,100,{0,190},{0,200})
    testing.expect_value(t,result[1],200)
    testing.expect_value(t,html_box.snap_targets[1],&c)
    for good in ([][2]string{{"scroll-snap-align","start end"},{"scroll-snap-type","inline mandatory"},{"scroll-snap-stop","always"}}) do testing.expect(t,css_supports_decl(good[0],good[1]))
    for bad in ([][2]string{{"scroll-snap-align","start garbage"},{"scroll-snap-type","mandatory x"},{"scroll-snap-stop","sometimes"}}) do testing.expect(t,!css_supports_decl(bad[0],bad[1]))
}
