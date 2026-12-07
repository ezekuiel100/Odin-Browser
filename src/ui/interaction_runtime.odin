package ui

import "core:strconv"
import "core:strings"
import dompkg "../dom"
import js "../js"
import im "../../vendor/imgui"

// Persistent identities are validated by walking the CURRENT tree, never by
// following a saved pointer. Navigation resets even if an allocator reuses it.
interaction_contains :: proc(root, target: ^dompkg.Node) -> bool {
    if root == nil || target == nil do return false
    if root == target do return true
    for child in root.children do if interaction_contains(child, target) do return true
    return false
}

interaction_prepare :: proc(tab: ^Tab) {
    if tab.interaction_root != tab.dom || tab.interaction_navigation != tab.navigation_id {
        tab.interaction = {}
        tab.interaction_root = tab.dom
        tab.interaction_navigation = tab.navigation_id
        tab.interaction_focus_request = false
    }
    tab.interaction.live = tab.dom != nil
    if !interaction_contains(tab.dom, tab.interaction.hover) do tab.interaction.hover = nil
    if !interaction_contains(tab.dom, tab.interaction.active) do tab.interaction.active = nil
    if !interaction_contains(tab.dom, tab.interaction.focus) {
        tab.interaction.focus = nil
        tab.interaction.focus_visible = false
    }
}

interaction_element :: proc(n: ^dompkg.Node) -> ^dompkg.Node {
    for p := n; p != nil; p = p.parent do if p.kind == .Element do return p
    return nil
}

interaction_editable :: proc(n: ^dompkg.Node) -> bool {
    if n == nil do return false
    if n.tag == "textarea" || n.tag == "input" do return js.dom_focus_text_input(n)
    v, ok := n.attrs["contenteditable"]
    return ok && (v == "" || strings.equal_fold(v, "true") || strings.equal_fold(v, "plaintext-only"))
}

interaction_focusable :: proc(n: ^dompkg.Node) -> bool {
    return js.dom_focus_target(n)
}

interaction_pointer :: proc(state: ^Selector_Interaction, hit: ^dompkg.Node, pressed, down: bool) {
    state.hover = interaction_element(hit)
    if pressed {
        state.active = state.hover
        state.focus = nil
        for p := state.hover; p != nil; p = p.parent {
            if interaction_focusable(p) { state.focus = p; break }
        }
        state.focus_visible = interaction_editable(state.focus)
    }
    if !down do state.active = nil
}

interaction_tab_candidates :: proc(n: ^dompkg.Node, styles: map[^dompkg.Node]Computed, out: ^[dynamic]^dompkg.Node) {
    if n == nil do return
    if c, ok := styles[n]; ok && c.display_none do return
    if _, hidden := n.attrs["hidden"]; hidden do return
    if _, inert := n.attrs["inert"]; inert do return
    visible := true
    if c, ok := styles[n]; ok do visible = !c.invisible
    if visible && interaction_focusable(n) {
        index, ok := strconv.parse_int(strings.trim_space(n.attrs["tabindex"]))
        if !ok || index >= 0 do append(out, n)
    }
    for child in n.children do interaction_tab_candidates(child, styles, out)
}

// Positive tabindex first, ascending; ties and tabindex=0 retain DOM order.
interaction_tab :: proc(tab: ^Tab, backwards: bool) {
    candidates := make([dynamic]^dompkg.Node, context.temp_allocator)
    interaction_tab_candidates(tab.dom, tab.styles, &candidates)
    if len(candidates) == 0 do return
    for i := 1; i < len(candidates); i += 1 {
        candidate := candidates[i]
        rank, _ := strconv.parse_int(strings.trim_space(candidate.attrs["tabindex"]))
        if rank <= 0 do continue
        j := i
        for j > 0 {
            previous, _ := strconv.parse_int(strings.trim_space(candidates[j-1].attrs["tabindex"]))
            if previous > 0 && previous <= rank do break
            candidates[j] = candidates[j-1]
            j -= 1
        }
        candidates[j] = candidate
    }
    index := backwards ? 0 : -1
    for n, i in candidates do if n == tab.interaction.focus { index = i; break }
    index = backwards ? (index + len(candidates) - 1) % len(candidates) : (index + 1) % len(candidates)
    tab.interaction.focus = candidates[index]
    tab.interaction.focus_visible = true
    tab.interaction_focus_request = true
}

Interaction_Paint :: struct {
    hit, widget_focus, widget_active, focus_request: ^dompkg.Node,
    styles: map[^dompkg.Node]Computed,
}
// Scoped to paint_layout including replay; widgets are emitted during replay.
g_interaction_paint: ^Interaction_Paint

interaction_paint_hit :: proc(n: ^dompkg.Node) {
    if g_interaction_paint == nil || n == nil do return
    element := interaction_element(n)
    if c, ok := g_interaction_paint.styles[element]; ok && (c.pe_none || c.invisible) do return
    g_interaction_paint.hit = element
}

interaction_widget :: proc(n: ^dompkg.Node) {
    if g_interaction_paint == nil do return
    if im.IsItemFocused() || im.IsItemActive() do g_interaction_paint.widget_focus = n
    if im.IsItemActive() do g_interaction_paint.widget_active = n
}

interaction_after_paint :: proc(tab: ^Tab, paint: Interaction_Paint) {
    interaction_prepare(tab)
    hit := paint.hit
    if !interaction_contains(tab.dom, hit) do hit = nil
    pressed := im.IsMouseClicked(.Left)
    down := im.IsMouseDown(.Left)
    interaction_pointer(&tab.interaction, hit, pressed, down)
    keyboard_tab := im.IsWindowFocused({.ChildWindows}) && im.IsKeyPressed(.Tab)
    if keyboard_tab {
        interaction_tab(tab, im.GetIO().KeyShift)
    } else if !pressed && interaction_contains(tab.dom, paint.widget_focus) {
        tab.interaction.focus = paint.widget_focus
        tab.interaction.focus_visible = true
    }
    if down && interaction_contains(tab.dom, paint.widget_active) do tab.interaction.active = paint.widget_active
}

// Restyling interaction may rebuild every Box. Preserve user-edited widget
// buffers without writing DOM attributes (nor dispatching JS inside painting).
interaction_form_boxes :: proc(b: ^Box, out: ^map[^dompkg.Node]^Box) {
    if b == nil do return
    if b.node != nil && b.ctrl != .None do out[b.node] = b
    for child in b.children do interaction_form_boxes(child, out)
    for it in b.inlines do if it.box != nil do interaction_form_boxes(it.box, out)
}

interaction_restore_forms :: proc(b: ^Box, old: map[^dompkg.Node]^Box) {
    if b == nil do return
    if previous, ok := old[b.node]; ok && previous.ctrl == b.ctrl {
        b.edit_buf = previous.edit_buf
        b.ctrl_checked = previous.ctrl_checked
    }
    for child in b.children do interaction_restore_forms(child, old)
    for it in b.inlines do if it.box != nil do interaction_restore_forms(it.box, old)
}

interaction_pull_focus :: proc(tab: ^Tab) {
    if tab.vm == nil do return
    if !interaction_contains(tab.dom, tab.vm.dom_focus) do js.vm_set_focus(tab.vm, nil, false)
    if tab.interaction_focus_revision == tab.vm.dom_focus_revision do return
    tab.interaction.focus = tab.vm.dom_focus
    tab.interaction.focus_visible = tab.vm.dom_focus_visible
    tab.interaction_focus_revision = tab.vm.dom_focus_revision
    tab.interaction_focus_request = tab.interaction.focus != nil
}

interaction_push_focus :: proc(tab: ^Tab) {
    if tab.vm == nil do return
    tab.vm.dom_hover = tab.interaction.hover
    tab.vm.dom_active = tab.interaction.active
    js.vm_set_focus(tab.vm, tab.interaction.focus, tab.interaction.focus_visible)
    // Event handlers may redirect focus. Pull the actual result rather than
    // acknowledging a revision whose target differs from the tab's state.
    tab.interaction.focus = tab.vm.dom_focus
    tab.interaction.focus_visible = tab.vm.dom_focus_visible
    tab.vm.dom_focus_keyboard = tab.interaction.focus_visible && !interaction_editable(tab.interaction.focus)
    tab.interaction_focus_revision = tab.vm.dom_focus_revision
}

// Resolve by identity on every read: opening/closing tabs can relocate the array.
Interaction_Flush_Context :: struct {
    s: ^State,
    id, navigation: u64,
    vw, vh: f32,
    settle: bool, // offscreen rendering also resolves container-query feedback
}

interaction_flush :: proc(data: rawptr, node: ^dompkg.Node) {
    c := cast(^Interaction_Flush_Context)data
    if c == nil || c.s == nil { js_style_source_clear(); return }
    for &tab in c.s.tabs {
        if tab.id != c.id do continue
        if tab.navigation_id != c.navigation || tab.dom == nil {
            js_style_source_clear()
            return
        }
        // Compare identities against the live tree, not through node.parent:
        // callers may retain nodes from a detached/previous document.
        if !interaction_contains(tab.dom, node) do return
        if interaction_needs_restyle(&tab, c.vw, c.vh) {
            restyle_tab(&tab, c.vw, c.vh)
            if c.settle do interaction_settle_tab(&tab, c.vw, c.vh)
        }
        return
    }
    js_style_source_clear()
}

interaction_needs_restyle :: proc(tab: ^Tab, vw, vh: f32) -> bool {
    return tab_needs_restyle(tab, vw, vh) || tab.styles == nil || !tab.rules_ready ||
        (tab.vm != nil && tab.cssom_revision != tab.vm.cssom_revision) ||
        dompkg.fingerprint(tab.dom) != tab.dom_fp
}

interaction_settle_tab :: proc(tab: ^Tab, vw, vh: f32) {
    saved := g_selector_interaction
    g_selector_interaction = tab.interaction
    defer g_selector_interaction = saved
    settle_container_tree(tab.dom, &tab.rules, tab.kf[:], &tab.styles,
        &tab.layout, tab.url, vw, vh, &tab.page_bg)
    tab.container_inputs_fp = container_inputs_fingerprint(tab.styles)
    tab.container_inputs_ready = true
    js_style_source_set(tab.styles, tab.layout, vw, vh)
}

// Same provenance slicing as CSSOM fragments. A coalesced word can contain
// several DOM leaves; each must hit only its own painted part of the word.
interaction_inline_rect :: proc(b: ^Box, it: ^Inline_Item, source: ^Inline_Source, offset: int, cs: im.Vec2) -> (Rect, bool) {
    if source == nil || it.hidden || it.invisible || it.kind == .Break do return {}, false
    lo, hi := max(offset, it.source_start), min(offset + source.length, it.source_start + len(it.text))
    x0, x1 := it.x, it.x + it.w
    if it.kind == .Word {
        if source.length == 0 {
            if offset < it.source_start || offset > it.source_start + len(it.text) do return {}, false
            if offset == it.source_start && it.source_start > 0 do return {}, false
        } else if hi <= lo do return {}, false
        prefix := it^; prefix.text = it.text[:lo-it.source_start]; prefix.text_w = 0
        if lo != it.source_start do x0 += word_width(&prefix)
        prefix.text = it.text[:hi-it.source_start]; prefix.text_w = 0
        if hi != it.source_start + len(it.text) do x1 = it.x + word_width(&prefix)
        if it.bidi_level % 2 == 1 { x0, x1 = it.x + it.w - (x1-it.x), it.x + it.w - (x0-it.x) }
    }
    if lo == it.source_start do x0 -= it.ibl
    if hi == it.source_start + len(it.text) do x1 += it.ibr
    rect := Rect{cs.x+x0, cs.y+it.y-it.ipt, x1-x0, it.h+it.ipt+it.ipb}
    if b.writing_mode != .Horizontal && it.kind == .Word {
        a, z := f32(0), it.h
        prefix := it^; prefix.text_w = 0
        if lo != it.source_start { prefix.text = it.text[:lo-it.source_start]; a = word_width(&prefix) }
        prefix.text_w = 0
        if hi != it.source_start + len(it.text) { prefix.text = it.text[:hi-it.source_start]; z = word_width(&prefix) }
        rect = Rect{cs.x+it.x, cs.y+it.y+a, it.w, z-a}
    }
    return rect, rect.w > 0 && rect.h > 0
}

interaction_inline_hit :: proc(b: ^Box, it: ^Inline_Item, source: ^Inline_Source, offset: int, cs: im.Vec2) {
    if source == nil || g_interaction_paint == nil do return
    if source.left != nil {
        interaction_inline_hit(b, it, source.left, offset, cs)
        interaction_inline_hit(b, it, source.right, offset+source.left.length, cs)
        return
    }
    rect, ok := interaction_inline_rect(b, it, source, offset, cs)
    if ok && x_mouse_rect(b, {rect.x, rect.y}, {rect.x+rect.w, rect.y+rect.h}) do interaction_paint_hit(source.node)
}
