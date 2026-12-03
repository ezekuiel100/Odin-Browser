package ui

import "core:strings"
import "base:runtime"
import css "../css"
import dom "../dom"

css_value_word :: proc(s, word: string) -> bool {
    for part in strings.fields(s, context.temp_allocator) do if part == word do return true
    return false
}

// Each axis selects its own nearest eligible ancestor. A missing axis uses sv*.
cq_unit_base :: proc(unit: string, vw, vh: f32) -> f32 {
    axes := [4]f32{vw, vh, vw, vh}
    found: [4]bool
    if g_cq_node != nil && g_cq_styles != nil {
        for p := g_cq_node.parent; p != nil; p = p.parent {
            c, ok := g_cq_styles[p]
            if !ok || !c.container_inline || c.display_none || c.display_contents do continue
            w, wok := g_container_w[p]; h, hok := g_container_h[p]
            vertical := c.writing_mode != .Horizontal
            values := [4]f32{w, h, vertical ? h : w, vertical ? w : h}
            eligible := [4]bool{c.container_size || !vertical, c.container_size || vertical, true, c.container_size}
            measured := [4]bool{wok, hok, vertical ? hok : wok, vertical ? wok : hok}
            for i in 0..<4 {
                if !found[i] && eligible[i] {
                    found[i] = true
                    if measured[i] do axes[i] = values[i]
                }
            }
        }
    }
    switch unit {
    case "cqw": return axes[0]
    case "cqh": return axes[1]
    case "cqi": return axes[2]
    case "cqb": return axes[3]
    case "cqmin": return min(axes[2], axes[3])
    case "cqmax": return max(axes[2], axes[3])
    }
    return 0
}

// Token comparison preserves case and string contents, ignoring insignificant space.
cq_tokens_equal :: proc(a, b: string) -> bool {
    x, y := css.Tokenizer{source = a}, css.Tokenizer{source = b}
    for {
        ta, tb := css.next_token(&x), css.next_token(&y)
        for ta.kind == .Space || ta.kind == .Comment do ta = css.next_token(&x)
        for tb.kind == .Space || tb.kind == .Comment do tb = css.next_token(&y)
        if ta.kind != tb.kind do return false
        if ta.kind == .EOF do return true
        if a[ta.start:ta.end] != b[tb.start:tb.end] do return false
    }
}

cq_style_test :: proc(n: css.Container_Node, node: ^dom.Node) -> CQ_Truth {
    if !css.variable_name_valid(n.value) do return .Unknown
    vars := g_cq_vars[node]
    actual, exists := vars[n.value]
    if !exists || actual == css.VARIABLE_INVALID do return .False
    if n.cmp == .Boolean do return .True
    expected, _ := css.substitute_vars(n.value2, vars)
    if expected == css.VARIABLE_INVALID do return .False
    return cq_tokens_equal(actual, expected) ? .True : .False
}

CQ_Scroll :: struct { scrollable, stuck: u8 }
@(thread_local) g_cq_scroll: map[^dom.Node]CQ_Scroll

cq_scroll_snapshot :: proc(b: ^Box, styles: map[^dom.Node]Computed, scroll_y: f32 = 0, scroll_top: f32 = 0) {
    if b == nil do return
    c := styles[b.node]
    if c.container_scroll && b.node != nil {
        state: CQ_Scroll
        if b.scroll_x > 0 do state.scrollable |= 1
        if b.scroll_x < b.scroll_max_x do state.scrollable |= 2
        if b.scroll_y > 0 do state.scrollable |= 4
        if b.scroll_y < b.scroll_max do state.scrollable |= 8
        if b.pos == .Sticky && b.inset_has[0] && scroll_y + scroll_top + b.inset[0] > b.y && b.sticky_max_dy > 0 do state.stuck |= 4
        if g_cq_scroll == nil do g_cq_scroll = make(map[^dom.Node]CQ_Scroll, runtime.heap_allocator())
        old, exists := g_cq_scroll[b.node]
        if !exists || old != state { g_cq_scroll[b.node] = state; g_container_dirty = true }
    }
    sy, top := scroll_y, scroll_top
    if b.overflow_scroll { sy = b.scroll_y; top = b.content_y }
    for child in b.children do cq_scroll_snapshot(child, styles, sy, top)
    for it in b.inlines do if it.box != nil do cq_scroll_snapshot(it.box, styles, sy, top)
}

cq_scroll_test :: proc(n: css.Container_Node, c: Computed, node: ^dom.Node) -> CQ_Truth {
    state, exists := g_cq_scroll[node]
    if !exists do return .Unknown
    bits: u8
    switch strings.to_lower(n.value, context.temp_allocator) {
    case "scrollable": bits = state.scrollable
    case "stuck": bits = state.stuck
    case: return .Unknown
    }
    if n.cmp == .Boolean do return bits != 0 ? .True : .False
    mask: u8
    vertical := c.writing_mode != .Horizontal
    rtl := c.direction == .Rtl
    switch strings.to_lower(n.value2, context.temp_allocator) {
    case "none": return bits == 0 ? .True : .False
    case "left": mask = 1
    case "right": mask = 2
    case "top": mask = 4
    case "bottom": mask = 8
    case "x": mask = 3
    case "y": mask = 12
    case "inline": mask = vertical ? 12 : 3
    case "block": mask = vertical ? 3 : 12
    case "inline-start": mask = vertical ? (rtl ? 8 : 4) : (rtl ? 2 : 1)
    case "inline-end": mask = vertical ? (rtl ? 4 : 8) : (rtl ? 1 : 2)
    case "block-start": mask = vertical ? (c.writing_mode == .Vertical_Rl ? 2 : 1) : 4
    case "block-end": mask = vertical ? (c.writing_mode == .Vertical_Rl ? 1 : 2) : 8
    case: return .Unknown
    }
    return bits & mask != 0 ? .True : .False
}
