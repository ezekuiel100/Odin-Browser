package ui

import "core:testing"
import "core:strings"
import htmlp "../html"
import csspkg "../css"
import dompkg "../dom"

// Full parser/style/layout regressions with exact, font-independent geometry.
@(private="file")
fga_geometry :: proc(markup: string) -> map[string]Rect {
    dom := htmlp.parse(markup)
    rules, _ := csspkg.parse("")
    styles, _ := compute_styles(dom, &rules, 800, 600)
    root := build_layout(dom, styles, "")
    defer { free_layout(root); free_styles(styles); csspkg.free_rules(&rules); dompkg.free_tree(dom) }
    layout_box(root, 0, 0, 800)
    result := make(map[string]Rect, context.temp_allocator)
    fga_collect(root, &result)
    return result
}

@(private="file")
fga_collect :: proc(b: ^Box, result: ^map[string]Rect) {
    if b == nil do return
    if b.node != nil {
        if id, ok := b.node.attrs["id"]; ok { result[strings.clone(id, context.temp_allocator)] = Rect{b.x,b.y,b.w,b.h} }
    }
    for c in b.children do fga_collect(c, result)
}

@(private="file")
fga_eq :: proc(t: ^testing.T, got, want: f32) {
    testing.expectf(t, abs(got-want) < 0.02, "expected %v, got %v", want, got)
}

@(test)
fga_flex_shrink_uses_inner_row_basis :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;width:200px"><div id="a" style="flex:0 1 100px;min-width:0;padding:0 50px;height:10px"></div><div id="b" style="flex:0 1 100px;min-width:0;height:10px"></div></div></body>`)
    fga_eq(t,r["a"].w,150); fga_eq(t,r["b"].w,50); fga_eq(t,r["b"].x,150)
}

@(test)
fga_flex_shrink_uses_inner_column_basis :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;flex-direction:column;width:100px;height:200px"><div id="a" style="flex:0 1 100px;min-height:0;padding:50px 0"></div><div id="b" style="flex:0 1 100px;min-height:0"></div></div></body>`)
    fga_eq(t,r["a"].h,150); fga_eq(t,r["b"].h,50); fga_eq(t,r["b"].y,150)
}

@(test)
fga_flex_shrink_border_box_and_padding_floor :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;width:150px"><div id="a" style="box-sizing:border-box;flex:0 1 100px;min-width:0;padding:0 20px;height:10px"></div><div id="b" style="flex:0 1 100px;min-width:0;height:10px"></div></div><div style="display:flex;width:50px"><div id="floor" style="box-sizing:border-box;flex:0 1 0px;min-width:0;padding:0 40px;height:10px"></div><div id="after" style="width:10px;height:10px;flex:none"></div></div></body>`)
    fga_eq(t,r["a"].w,81.25); fga_eq(t,r["b"].w,68.75)
    fga_eq(t,r["floor"].w,80); fga_eq(t,r["after"].x,80)
}

@(test)
fga_flex_column_main_auto_margins :: proc(t: ^testing.T) {
    for reverse in 0 ..< 2 {
        dir := reverse == 1 ? "column-reverse" : "column"
        r := fga_geometry(strings.concatenate({`<body style="margin:0"><div style="display:flex;flex-direction:`,dir,`;width:100px;height:200px;justify-content:center;gap:10px"><div id="a" style="height:20px;flex:none"></div><div id="b" style="height:30px;flex:none;margin-top:auto"></div></div></body>`},context.temp_allocator))
        fga_eq(t,r["a"].y,reverse == 1 ? 180 : 0)
        fga_eq(t,r["b"].y,reverse == 1 ? 140 : 170)
    }
}

@(test)
fga_flex_row_cross_auto_margins :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;width:200px;height:100px;align-items:center"><div id="a" style="width:20px;height:20px;margin-top:auto"></div><div id="b" style="width:20px;height:20px;margin-bottom:auto"></div><div id="c" style="width:20px;height:20px;margin:auto 0"></div><div id="d" style="width:20px;margin-top:auto"><div style="height:30px"></div></div></div></body>`)
    fga_eq(t,r["a"].y,80); fga_eq(t,r["b"].y,0); fga_eq(t,r["c"].y,40)
    fga_eq(t,r["d"].y,70); fga_eq(t,r["d"].h,30)
}

@(test)
fga_flex_column_cross_auto_margins :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;flex-direction:column;width:200px;height:100px"><div id="a" style="width:20px;height:10px;margin-left:auto"></div><div id="b" style="width:20px;height:10px;margin-right:auto"></div><div id="c" style="height:10px;margin:0 auto"><div style="width:40px"></div></div></div></body>`)
    fga_eq(t,r["a"].x,180); fga_eq(t,r["b"].x,0)
    fga_eq(t,r["c"].x,80); fga_eq(t,r["c"].w,40)
}

@(test)
fga_flex_stretch_can_shrink_cross_size :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;width:100px;height:40px"><div id="a" style="width:20px"><div style="height:100px"></div></div><div id="b" style="width:20px;min-height:60px"><div style="height:100px"></div></div></div></body>`)
    fga_eq(t,r["a"].h,40); fga_eq(t,r["b"].h,60)
}

@(test)
fga_grid_maximize_columns_freezes_growth_limits :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:grid;width:240px;grid-template-columns:minmax(20px,60px) minmax(80px,300px)"><div id="a" style="height:10px"></div><div id="b"></div></div></body>`)
    fga_eq(t,r["a"].w,60); fga_eq(t,r["b"].w,180); fga_eq(t,r["b"].x,60)
}

@(test)
fga_grid_maximize_rows_freezes_growth_limits :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:grid;width:100px;height:240px;grid-template-rows:minmax(20px,60px) minmax(80px,300px)"><div id="a"></div><div id="b"></div></div></body>`)
    fga_eq(t,r["a"].h,60); fga_eq(t,r["b"].h,180); fga_eq(t,r["b"].y,60)
}

@(test)
fga_grid_only_auto_maxima_stretch :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:grid;width:200px;height:200px;grid-template-columns:min-content auto;grid-template-rows:min-content auto"><div id="a"><div style="width:20px;height:30px"></div></div><div></div><div></div><div id="b"></div></div></body>`)
    fga_eq(t,r["a"].w,20); fga_eq(t,r["a"].h,30)
    fga_eq(t,r["b"].x,20); fga_eq(t,r["b"].w,180)
    fga_eq(t,r["b"].y,30); fga_eq(t,r["b"].h,170)
}

@(test)
fga_grid_item_margin_box_alignment :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:grid;width:200px;height:100px"><div id="a" style="margin:10px 20px"></div></div><div style="display:grid;width:200px;height:100px;justify-items:end;align-items:center"><div id="b" style="width:40px;height:20px;margin:10px 20px"></div></div></body>`)
    fga_eq(t,r["a"].x,20); fga_eq(t,r["a"].y,10); fga_eq(t,r["a"].w,160); fga_eq(t,r["a"].h,80)
    fga_eq(t,r["b"].x,140); fga_eq(t,r["b"].y,140)
}

@(test)
fga_grid_auto_margins_precede_alignment :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:grid;width:200px;height:100px;justify-items:start;align-items:end"><div id="a" style="width:40px;height:20px;margin:auto"></div></div><div style="display:grid;width:200px;height:100px"><div id="b" style="margin-left:auto;margin-top:auto"><div style="width:30px;height:10px"></div></div></div></body>`)
    fga_eq(t,r["a"].x,80); fga_eq(t,r["a"].y,40)
    fga_eq(t,r["b"].x,170); fga_eq(t,r["b"].y,190); fga_eq(t,r["b"].w,30); fga_eq(t,r["b"].h,10)
}

@(test)
fga_flex_fractional_shrink_and_freeze_with_padding :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;width:200px"><div id="a" style="flex:0 .25 100px;min-width:0;padding:0 50px;height:10px"></div><div id="b" style="flex:0 .25 100px;min-width:0;height:10px"></div></div><div style="display:flex;width:200px"><div id="c" style="flex:0 1 200px;min-width:180px;box-sizing:border-box;padding:0 50px;height:10px"></div><div id="d" style="flex:0 1 100px;min-width:0;height:10px"></div></div></body>`)
    fga_eq(t,r["a"].w,175); fga_eq(t,r["b"].w,75)
    fga_eq(t,r["c"].w,180); fga_eq(t,r["d"].w,20)
}

@(test)
fga_flex_percentage_edges_use_container_width :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;width:200px"><div id="a" style="flex:0 1 100px;min-width:0;padding:0 10%;height:10px"></div><div id="b" style="flex:0 1 100px;min-width:0;height:10px"></div></div><div style="display:flex;flex-direction:column;width:200px;height:200px"><div id="c" style="flex:0 1 100px;min-height:0;padding:5% 0"></div><div id="d" style="flex:0 1 100px;min-height:0"></div></div></body>`)
    fga_eq(t,r["a"].w,120); fga_eq(t,r["b"].w,80); fga_eq(t,r["b"].x,120)
    fga_eq(t,r["c"].h,110); fga_eq(t,r["d"].h,90)
}

@(test)
fga_flex_wrapped_column_auto_margins_are_per_line :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;flex-flow:column wrap;width:100px;height:100px;align-content:flex-start"><div id="a" style="width:20px;height:60px;margin-top:auto"></div><div id="b" style="width:30px;height:60px;margin-top:auto"></div></div></body>`)
    fga_eq(t,r["a"].y,40); fga_eq(t,r["b"].x,20); fga_eq(t,r["b"].y,40)
}

@(test)
fga_flex_auto_cross_overflow_and_baseline :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;width:200px;height:100px;align-items:center"><div id="a" style="width:20px;height:140px;margin-top:auto"></div><div id="b" style="width:20px;height:140px;margin-bottom:auto"></div></div><div style="display:flex;width:200px;height:100px;align-items:baseline"><div id="c" style="width:20px;height:20px"></div><div id="d" style="width:20px;height:80px;margin-top:auto"></div></div></body>`)
    fga_eq(t,r["a"].y,0); fga_eq(t,r["b"].y,0)
    fga_eq(t,r["c"].y,100); fga_eq(t,r["d"].y,120)
}

@(test)
fga_grid_intrinsic_maxima_grow_equally :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:grid;width:240px;grid-template-columns:auto auto"><div id="a" style="display:flex;flex-wrap:wrap"><div style="width:50px;height:10px;flex:none"></div><div style="width:50px;height:10px;flex:none"></div></div><div id="b" style="display:flex;flex-wrap:wrap"><div style="width:50px;height:10px;flex:none"></div><div style="width:50px;height:10px;flex:none"></div><div style="width:50px;height:10px;flex:none"></div><div style="width:50px;height:10px;flex:none"></div><div style="width:50px;height:10px;flex:none"></div><div style="width:50px;height:10px;flex:none"></div></div></div></body>`)
    fga_eq(t,r["a"].w,100); fga_eq(t,r["b"].w,140); fga_eq(t,r["b"].x,100)
}

@(test)
fga_grid_fixed_percent_maxima_and_gaps :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:grid;width:250px;column-gap:10px;grid-template-columns:minmax(20px,60px) minmax(80px,300px)"><div id="a" style="height:10px"></div><div id="b"></div></div><div style="display:grid;width:200px;height:200px;grid-template-columns:minmax(20px,30%) minmax(0,80%);grid-template-rows:minmax(20px,30%) minmax(0,80%)"><div id="c"></div><div></div><div></div><div id="d"></div></div></body>`)
    fga_eq(t,r["a"].w,60); fga_eq(t,r["b"].w,180); fga_eq(t,r["b"].x,70)
    fga_eq(t,r["c"].w,60); fga_eq(t,r["c"].h,60)
    fga_eq(t,r["d"].w,140); fga_eq(t,r["d"].h,140); fga_eq(t,r["d"].y,70)
}

@(test)
fga_grid_intrinsic_rows_with_zero_minimum :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div id="g" style="display:grid;width:100px;grid-template-columns:50px 50px;grid-template-rows:minmax(0,1fr) minmax(0,2fr);row-gap:10px"><div style="grid-column:1;grid-row:1 / span 2"><div style="height:310px"></div></div><div id="a" style="grid-column:2;grid-row:1"></div><div id="b" style="grid-column:2;grid-row:2"></div></div></body>`)
    fga_eq(t,r["g"].h,310); fga_eq(t,r["a"].h,100); fga_eq(t,r["b"].h,200); fga_eq(t,r["b"].y,110)
}

@(test)
fga_grid_place_content_start_disables_stretch :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:grid;width:200px;height:100px;place-content:start;grid-template-columns:auto auto;grid-template-rows:auto auto"><div style="width:20px;height:10px"></div><div></div><div></div><div id="a"></div></div><div style="display:grid;width:200px;height:100px;grid-template-rows:fit-content(50px) auto;grid-template-columns:fit-content(50px) auto"><div id="b"><div style="width:20px;height:10px"></div></div><div></div><div></div><div id="c"></div></div></body>`)
    fga_eq(t,r["a"].x,20); fga_eq(t,r["a"].y,10); fga_eq(t,r["a"].w,0); fga_eq(t,r["a"].h,0)
    fga_eq(t,r["b"].w,20); fga_eq(t,r["b"].h,10)
    fga_eq(t,r["c"].w,180); fga_eq(t,r["c"].h,90)
}

@(test)
fga_grid_auto_margins_overflow_at_start :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:grid;width:100px;height:50px;grid-template-columns:100px;grid-template-rows:50px;align-items:end;justify-items:center"><div id="a" style="width:150px;height:80px;margin:auto"></div></div></body>`)
    fga_eq(t,r["a"].x,0); fga_eq(t,r["a"].y,0); fga_eq(t,r["a"].w,150); fga_eq(t,r["a"].h,80)
}

@(test)
fga_flex_column_empty_content_minimum_control :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;flex-direction:column;width:100px;height:150px"><div id="a" style="height:100px;padding:50px 0"></div></div></body>`)
    // Empty content does not make the preferred content height an automatic floor.
    fga_eq(t,r["a"].h,150)
}

@(test)
fga_flex_stretch_reflows_height_dependent_contents :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;width:200px;height:80px"><div style="width:100px"><div id="a" style="height:50%;padding:0"></div></div><div style="display:flex;width:100px;align-items:center"><div id="b" style="width:20px;height:20px"></div></div></div></body>`)
    fga_eq(t,r["a"].h,40); fga_eq(t,r["b"].y,30)
}

@(test)
fga_flex_definite_stretch_has_linear_layout_calls :: proc(t: ^testing.T) {
    markup := strings.builder_make(context.temp_allocator)
    strings.write_string(&markup,`<body style="margin:0"><div style="display:flex;width:200px;height:100px">`)
    for _ in 0 ..< 20 do strings.write_string(&markup,`<div style="display:flex;flex:1">`)
    strings.write_string(&markup,`<div id="a" style="width:20px;height:10px;align-self:center"></div>`)
    for _ in 0 ..< 21 do strings.write_string(&markup,`</div>`)
    strings.write_string(&markup,`</body>`)
    r := fga_geometry(strings.to_string(markup))
    fga_eq(t,r["a"].y,45)
    testing.expectf(t,g_layout_calls < 200,"nested definite stretch performed %v layout calls",g_layout_calls)
}

@(test)
fga_flex_column_cross_margins_affect_natural_basis :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;flex-direction:column;width:100px;height:100px"><div id="a" style="display:flex;flex-wrap:wrap;flex:none;margin:0 10px"><div style="width:50px;height:20px;flex:none"></div><div style="width:50px;height:20px;flex:none"></div></div><div id="b" style="height:60px;flex:none"></div></div></body>`)
    fga_eq(t,r["a"].x,10); fga_eq(t,r["a"].w,80); fga_eq(t,r["a"].h,40); fga_eq(t,r["b"].y,40)
}

@(test)
fga_grid_percentage_edges_use_grid_area :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:grid;width:200px;height:100px;grid-template-columns:100px 100px;grid-template-rows:100px"><div id="a" style="margin:10%;padding:10%"><div id="b" style="width:50%;height:50%"></div></div></div></body>`)
    fga_eq(t,r["a"].x,10); fga_eq(t,r["a"].y,10); fga_eq(t,r["a"].w,80); fga_eq(t,r["a"].h,80)
    fga_eq(t,r["b"].w,30); fga_eq(t,r["b"].h,30)
}

@(test)
fga_column_auto_min_uses_content_not_preferred_height :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;flex-direction:column;width:100px;height:100px"><div id="a" style="height:300px"><div style="height:20px"></div></div><div id="b" style="height:80px;flex:none"></div></div></body>`)
    fga_eq(t,r["a"].h,20); fga_eq(t,r["b"].y,20)
}

@(test)
fga_column_auto_min_specified_suggestion_is_border_box :: proc(t: ^testing.T) {
    for sizing in ([]string{"content-box", "border-box"}) {
        r := fga_geometry(strings.concatenate({`<body style="margin:0"><div style="display:flex;flex-direction:column;width:100px;height:30px"><div id="a" style="height:20px;padding:10px 0;box-sizing:`,sizing,`"><div style="height:100px"></div></div></div></body>`},context.temp_allocator))
        fga_eq(t,r["a"].h,sizing == "content-box" ? 40 : 20)
    }
}

@(test)
fga_column_ratio_content_and_specified_suggestions :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;flex-direction:column;width:100px;height:100px"><div id="a" style="width:100px;height:300px;aspect-ratio:1"><div style="height:20px"></div></div></div></body>`)
    fga_eq(t,r["a"].h,100)
}

@(test)
fga_grid_orthogonal_auto_height_uses_available_content_height :: proc(t: ^testing.T) {
    for mode in ([]string{"vertical-rl", "vertical-lr"}) {
        for padding in ([]string{"height:100px", "height:140px;box-sizing:border-box;padding:20px 0"}) {
            r := fga_geometry(strings.concatenate({`<body style="margin:0"><div style="display:flex;width:100px"><div id="a" style="display:grid;`,padding,`"><div id="v" style="writing-mode:`,mode,`;line-height:0"><span style="display:inline-block;width:50px;height:100px"></span><span style="display:inline-block;width:50px;height:100px"></span></div></div><div id="b" style="width:20px;height:10px;flex:none"></div></div></body>`},context.temp_allocator))
            fga_eq(t,r["a"].w,100); fga_eq(t,r["v"].w,100); fga_eq(t,r["v"].h,100); fga_eq(t,r["b"].x,100)
        }
    }
}

@(test)
fga_grid_mixed_intrinsic_span_distributes_by_sizing_function :: proc(t: ^testing.T) {
    for width in ([]string{"300px", "max-content"}) {
        r := fga_geometry(strings.concatenate({`<body style="margin:0"><div id="grid" style="display:grid;width:`,width,`;grid-template-columns:min-content max-content"><div style="grid-column:span 2;display:flex;flex-wrap:wrap"><div style="width:50px;height:10px;flex:none"></div><div style="width:150px;height:10px;flex:none"></div></div><div id="a"></div><div id="b"></div></div></body>`},context.temp_allocator))
        fga_eq(t,r["a"].w,75); fga_eq(t,r["b"].w,125); fga_eq(t,r["b"].x,75)
        fga_eq(t,r["grid"].w,width == "300px" ? 300 : 200)
    }
}

@(test)
fga_grid_mixed_fixed_minimum_span :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:grid;width:300px;grid-template-columns:minmax(0,max-content) min-content"><div style="grid-column:span 2;display:flex;flex-wrap:wrap"><div style="width:50px;height:10px;flex:none"></div><div style="width:150px;height:10px;flex:none"></div></div><div id="a"></div><div id="b"></div></div></body>`)
    fga_eq(t,r["a"].w,50); fga_eq(t,r["b"].w,150); fga_eq(t,r["b"].x,50)
}

@(test)
fga_grid_intrinsic_minima_and_flexible_spans :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div id="g" style="display:grid;width:min-content;grid-template-columns:auto 1fr;gap:10px"><div style="grid-column:span 2;display:flex;flex-wrap:wrap"><div style="width:50px;height:10px;flex:none"></div><div style="width:150px;height:10px;flex:none"></div></div></div><div id="m" style="display:grid;width:max-content;grid-template-columns:min-content min-content;gap:10px"><div style="grid-column:span 2;display:flex;flex-wrap:wrap"><div style="width:50px;height:10px;flex:none"></div><div style="width:150px;height:10px;flex:none"></div></div></div></body>`)
    fga_eq(t,r["g"].w,10); fga_eq(t,r["m"].w,150)
}

@(test)
fga_grid_spanning_fit_content_respects_limits :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div id="g" style="display:grid;width:max-content;grid-template-columns:fit-content(80px) fit-content(80px);column-gap:10px"><div style="grid-column:span 2;display:flex;flex-wrap:wrap"><div style="width:50px;height:10px;flex:none"></div><div style="width:150px;height:10px;flex:none"></div></div><div id="a"></div><div id="b"></div></div></body>`)
    fga_eq(t,r["g"].w,170); fga_eq(t,r["a"].w,80); fga_eq(t,r["b"].w,80)
}

@(test)
fga_grid_spanning_auto_min_capped_by_fixed_maxima :: proc(t: ^testing.T) {
    for width in ([]string{"300px", "min-content", "max-content"}) {
        r := fga_geometry(strings.concatenate({`<body style="margin:0"><div id="g" style="display:grid;width:`,width,`;grid-template-columns:minmax(auto,50px) minmax(auto,50px);column-gap:10px"><div style="grid-column:span 2;display:flex;flex-wrap:wrap"><div style="width:50px;height:10px;flex:none"></div><div style="width:150px;height:10px;flex:none"></div></div><div id="a"></div><div id="b"></div></div></body>`},context.temp_allocator))
        fga_eq(t,r["a"].w,50); fga_eq(t,r["b"].w,50)
        fga_eq(t,r["g"].w,width == "300px" ? 300 : 110)
    }
}

@(test)
fga_grid_specified_item_can_exceed_fixed_track_maximum :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:grid;width:160px;grid-template-columns:minmax(auto,50px) 1fr;column-gap:10px"><div style="width:60px;height:10px"></div><div id="b"></div></div></body>`)
    fga_eq(t,r["b"].x,70); fga_eq(t,r["b"].w,90)
}

@(test)
fga_grid_empty_intrinsic_tracks :: proc(t: ^testing.T) {
    for width in ([]string{"min-content", "max-content"}) {
        r := fga_geometry(strings.concatenate({`<body style="margin:0"><div id="g" style="display:grid;width:`,width,`;grid-template-columns:50px minmax(20px,100px);gap:10px"></div></body>`},context.temp_allocator))
        fga_eq(t,r["g"].w,width == "min-content" ? 80 : 160)
    }
}

@(test)
fga_grid_cyclic_percentage_tracks_use_intrinsic_basis_once :: proc(t: ^testing.T) {
    for width in ([]string{"min-content", "max-content"}) {
        r := fga_geometry(strings.concatenate({`<body style="margin:0"><div id="g" style="display:grid;width:`,width,`;grid-template-columns:50% 50%;column-gap:10px"><div id="a" style="display:flex;flex-wrap:wrap"><div style="width:100px;height:10px;flex:none"></div><div style="width:100px;height:10px;flex:none"></div></div><div id="b" style="width:60px;height:10px"></div></div></body>`},context.temp_allocator))
        fga_eq(t,r["g"].w,width == "min-content" ? 170 : 270)
        fga_eq(t,r["a"].w,width == "min-content" ? 85 : 135)
    }
}

@(test)
fga_grid_percentage_fit_content_intrinsic_limit_is_indefinite :: proc(t: ^testing.T) {
    for width in ([]string{"min-content", "max-content"}) {
        r := fga_geometry(strings.concatenate({`<body style="margin:0"><div id="g" style="display:grid;width:`,width,`;grid-template-columns:fit-content(30%)"><div id="a" style="display:flex;flex-wrap:wrap"><div style="width:100px;height:10px;flex:none"></div><div style="width:100px;height:10px;flex:none"></div></div></div></body>`},context.temp_allocator))
        fga_eq(t,r["g"].w,width == "min-content" ? 100 : 200); fga_eq(t,r["a"].w,100)
    }
}

@(test)
fga_column_auto_min_preserves_ratio_from_stretched_cross_size :: proc(t: ^testing.T) {
    for ratio in ([]string{"2", ".5"}) {
        for preferred in ([]string{"", "height:300px;"}) {
            for edges in ([]string{"", "padding:10px;box-sizing:border-box;"}) {
                r := fga_geometry(strings.concatenate({`<body style="margin:0"><div style="display:flex;flex-direction:column;width:100px;height:100px"><div id="a" style="`,preferred,edges,`aspect-ratio:`,ratio,`"><div style="height:20px"></div></div><div id="b" style="height:80px;flex:none"></div></div></body>`},context.temp_allocator))
                h: f32 = ratio == "2" ? 50 : 200
                fga_eq(t,r["a"].h,h); fga_eq(t,r["b"].y,h)
            }
        }
    }
}

@(test)
fga_column_replaced_css_ratio_overrides_natural_ratio :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;flex-direction:column;width:100px;height:100px"><img id="a" width="100" height="200" style="aspect-ratio:2"><div id="b" style="height:80px;flex:none"></div></div></body>`)
    fga_eq(t,r["a"].h,50); fga_eq(t,r["b"].y,50)
}

@(test)
fga_rows_span_grows_from_bases_with_fixed_maximum :: proc(t: ^testing.T) {
    for height in ([]string{"auto", "160px"}) {
        for sub in ([]bool{false,true}) {
            item := `<div style="grid-column:1;grid-row:span 2"><div style="height:200px"></div></div>`
            if sub do item = strings.concatenate({`<div style="display:grid;grid-template-rows:subgrid;grid-column:1;grid-row:span 2">`,item,`</div>`},context.temp_allocator)
            r := fga_geometry(strings.concatenate({`<body style="margin:0"><div id="g" style="display:grid;width:100px;height:`,height,`;grid-template-columns:50px 50px;grid-template-rows:auto minmax(auto,50px);row-gap:10px">`,item,`<div id="a" style="grid-column:2;grid-row:1"></div><div id="b" style="grid-column:2;grid-row:2"></div></div></body>`},context.temp_allocator))
            fga_eq(t,r["g"].h,height == "auto" ? 200 : 160)
            fga_eq(t,r["a"].h,140); fga_eq(t,r["b"].h,50); fga_eq(t,r["b"].y,150)
        }
    }
}

@(test)
fga_rows_auto_minimum_caps_only_unspecified_content :: proc(t: ^testing.T) {
    for specified in ([]bool{false,true}) {
        for sub in ([]bool{false,true}) {
            item := strings.concatenate({`<div style="grid-column:1;grid-row:span 2;`,specified ? "height:200px" : "",`"><div style="height:200px"></div></div>`},context.temp_allocator)
            if sub do item = strings.concatenate({`<div style="display:grid;grid-template-rows:subgrid;grid-column:1;grid-row:span 2">`,item,`</div>`},context.temp_allocator)
            r := fga_geometry(strings.concatenate({`<body style="margin:0"><div id="g" style="display:grid;width:100px;grid-template-columns:50px 50px;grid-template-rows:minmax(auto,50px) minmax(auto,50px);row-gap:10px">`,item,`<div id="a" style="grid-column:2;grid-row:1"></div><div id="b" style="grid-column:2;grid-row:2"></div></div></body>`},context.temp_allocator))
            fga_eq(t,r["g"].h,specified ? 200 : 110)
            fga_eq(t,r["a"].h,specified ? 95 : 50); fga_eq(t,r["b"].h,specified ? 95 : 50)
        }
    }
}

@(test)
fga_subgrid_rows_feed_indefinite_flex_fraction :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div id="g" style="display:grid;width:100px;grid-template-columns:50px 50px;grid-template-rows:minmax(0,1fr) minmax(0,2fr);row-gap:10px"><div style="display:grid;grid-template-rows:subgrid;grid-column:1;grid-row:span 2"><div style="grid-row:span 2;height:310px"></div></div><div id="a" style="grid-column:2;grid-row:1"></div><div id="b" style="grid-column:2;grid-row:2"></div></div></body>`)
    fga_eq(t,r["g"].h,310); fga_eq(t,r["a"].h,100); fga_eq(t,r["b"].h,200); fga_eq(t,r["b"].y,110)
}

@(test)
fga_container_baselines_follow_placement_order :: proc(t: ^testing.T) {
    for layout in ([]string{"display:flex", "display:grid;grid-template-columns:30px 30px", "display:flex;flex-direction:row-reverse", "display:flex;flex-direction:column", "display:flex;flex-wrap:wrap;width:30px"}) {
        for last in ([]bool{false,true}) {
            r := fga_geometry(strings.concatenate({`<body style="margin:0"><div id="g" style="display:flex;align-items:`,last ? "last baseline" : "baseline",`"><div id="a" style="`,layout,`"><div style="order:2;width:30px;height:20px;flex:none"></div><div style="order:1;width:30px;height:40px;flex:none"></div></div><div id="b" style="width:30px;height:30px"></div></div></body>`},context.temp_allocator))
            if strings.contains(layout,"flex-direction:column") || strings.contains(layout,"wrap") {
                fga_eq(t,r["a"].y,0); fga_eq(t,r["b"].y,last ? 30 : 10)
            } else {
                reversed := strings.contains(layout,"reverse")
                fga_eq(t,r["a"].y,last != reversed ? 10 : 0)
                fga_eq(t,r["b"].y,last != reversed ? 0 : 10)
            }
        }
    }
}

@(test)
fga_vertical_flex_maps_main_cross_axes_and_gaps :: proc(t: ^testing.T) {
    for mode in ([]string{"vertical-rl","vertical-lr"}) {
        for rtl in ([]bool{false,true}) {
            r := fga_geometry(strings.concatenate({`<body style="margin:0"><div style="display:flex;width:120px;height:100px;writing-mode:`,mode,`;direction:`,rtl ? "rtl" : "ltr",`;column-gap:10%;row-gap:6px"><div id="a" style="width:50px;height:30px;flex:none"></div><div id="b" style="width:50px;height:30px;flex:none"></div></div></body>`},context.temp_allocator))
            fga_eq(t,r["a"].x,mode == "vertical-rl" ? 70 : 0)
            fga_eq(t,r["b"].x,r["a"].x)
            fga_eq(t,r["a"].y,rtl ? 70 : 0); fga_eq(t,r["b"].y,rtl ? 30 : 40)
        }
    }
}

@(test)
fga_vertical_flex_column_and_intrinsic_width :: proc(t: ^testing.T) {
    for flow in ([]string{"row","column"}) {
        r := fga_geometry(strings.concatenate({`<body style="margin:0"><div id="g" style="display:flex;writing-mode:vertical-rl;flex-direction:`,flow,`;width:max-content;height:100px;column-gap:10px;row-gap:6px"><div id="a" style="width:50px;height:30px;flex:none"></div><div id="b" style="width:50px;height:30px;flex:none"></div></div></body>`},context.temp_allocator))
        fga_eq(t,r["g"].w,flow == "row" ? 50 : 106)
        fga_eq(t,r["a"].x,flow == "row" ? 0 : 56)
        fga_eq(t,r["b"].x,0); fga_eq(t,r["b"].y,flow == "row" ? 40 : 0)
    }
}

@(test)
fga_horizontal_rtl_flex_uses_inline_start :: proc(t: ^testing.T) {
    r := fga_geometry(`<body style="margin:0"><div style="display:flex;direction:rtl;width:120px;height:100px;column-gap:10px"><div id="a" style="width:50px;height:30px;flex:none"></div><div id="b" style="width:50px;height:30px;flex:none"></div></div></body>`)
    fga_eq(t,r["a"].x,70); fga_eq(t,r["b"].x,10)
}

@(test)
fga_cyclic_row_gap_reresolves_tracks_without_growing_container :: proc(t: ^testing.T) {
    for tracks in ([]string{"auto auto","50% 50%","minmax(auto,50%) minmax(auto,50%)","minmax(20%,1fr) 1fr","fit-content(30%) auto"}) {
        r := fga_geometry(strings.concatenate({`<body style="margin:0"><div id="g" style="display:grid;width:100px;grid-template-columns:50px 50px;grid-template-rows:`,tracks,`;row-gap:10%"><div style="grid-row:span 2"><div style="height:200px"></div></div><div id="a" style="grid-column:2;grid-row:1"></div><div id="b" style="grid-column:2;grid-row:2"></div></div></body>`},context.temp_allocator))
        fga_eq(t,r["g"].h,200)
        size: f32 = tracks == "50% 50%" ? 100 : 90
        fga_eq(t,r["a"].h,size); fga_eq(t,r["b"].h,size); fga_eq(t,r["b"].y,size+20)
    }
}

@(test)
fga_flex_overflow_justify_preserves_default_and_safe :: proc(t: ^testing.T) {
    for column in ([]bool{false,true}) {
        for safe in ([]bool{false,true}) {
            r := fga_geometry(strings.concatenate({`<body style="margin:0"><div style="display:flex;flex-direction:`,column ? "column" : "row",`;width:120px;height:120px;gap:10px;justify-content:`,safe ? "safe center" : "center",`"><div id="a" style="width:80px;height:80px;flex:none"></div><div id="b" style="width:80px;height:80px;flex:none"></div></div></body>`},context.temp_allocator))
            if column { fga_eq(t,r["a"].y,safe ? 0 : -25); fga_eq(t,r["b"].y,safe ? 90 : 65) }
            else { fga_eq(t,r["a"].x,safe ? 0 : -25); fga_eq(t,r["b"].x,safe ? 90 : 65) }
        }
    }
}
