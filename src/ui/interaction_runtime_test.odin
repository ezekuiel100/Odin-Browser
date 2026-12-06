package ui

import "core:testing"
import "core:strings"
import dom "../dom"
import html "../html"
import js "../js"
import im "../../vendor/imgui"

@(test)
interaction_runtime_flush_identity_and_cssom :: proc(t: ^testing.T) {
    root := html.parse(`<html><body><div id="parent"><button id="a"></button></div></body></html>`)
    vm := js.load_page(root)
    s := State{}
    append(&s.tabs, Tab{id = 41, navigation_id = 7, dom = root, vm = vm,
        css_text = strings.clone(`
            #a { color:rgb(1,2,3); width:10px; height:12px; padding:0; border:0 }
            #a:focus { color:rgb(4,5,6); width:40px }
            #a:focus-visible { background-color:rgb(7,8,9) }
            #parent { color:rgb(10,11,12) }
            #parent:focus-within { color:rgb(13,14,15) }
        `)})
    defer {
        js_style_source_free()
        for &tab in s.tabs {
            free_layout(tab.layout)
            free_styles(tab.styles)
            tab_drop_rules(&tab)
            if tab.css_text != "" do delete(tab.css_text)
        }
        delete(s.tabs)
        js.vm_free(vm)
        dom.free_tree(root)
    }
    saved := g_selector_interaction
    defer g_selector_interaction = saved
    restyle_tab(&s.tabs[0], 800, 600)
    c := Interaction_Flush_Context{s = &s, id = 41, navigation = 7, vw = 800, vh = 600}
    js_style_flush_set(interaction_flush, &c)
    value := js.vm_run(vm, `(function(){
        var a = document.getElementById('a');
        var p = document.getElementById('parent');
        var style = getComputedStyle(a);
        var before = style.color;
        a.focus();
        var focused = style.color + '|' + style.width;
        var within = getComputedStyle(p).color;
        a.blur();
        return before + '|' + focused + '|' + within + '|' + style.color;
    })()`)
    actual, ok := value.(string)
    testing.expect(t, ok)
    testing.expect_value(t, actual, "rgb(1, 2, 3)|rgb(4, 5, 6)|40px|rgb(13, 14, 15)|rgb(1, 2, 3)")
    testing.expect_value(t, s.tabs[0].interaction.focus, cast(^dom.Node)nil)
    testing.expect_value(t, g_selector_interaction, saved)

    // Allocate the replacement while the original is still alive: relocation is
    // guaranteed, not dependent on whether realloc happens to grow in place.
    old_tabs := s.tabs
    s.tabs = make([dynamic]Tab, 0, 4)
    append(&s.tabs, Tab{id = 99, navigation_id = 7}, old_tabs[0])
    testing.expect(t, &s.tabs[1] != &old_tabs[0])
    delete(old_tabs)
    // The original callback remains bound and must resolve the moved identity.
    a := dom.find_first(root, "button")
    js.vm_set_focus(vm, a, true)
    testing.expect_value(t, js_computed_style(a, "background-color"), "rgb(7, 8, 9)")
    testing.expect_value(t, js_computed_style(a, "width"), "40px")
    testing.expect_value(t, s.tabs[1].interaction.focus, a)
    testing.expect(t, s.tabs[1].interaction.focus_visible)
    testing.expect(t, s.tabs[0].styles == nil)
    testing.expect_value(t, s.tabs[1].interaction_focus_revision, vm.dom_focus_revision)

    // Geometry is also a synchronous focus barrier, without a preceding style read.
    js.vm_set_focus(vm, nil, false)
    _, _, width, _, has_rect := js_element_rect(a)
    testing.expect(t, has_rect)
    testing.expect_value(t, width, f32(10))
    js.vm_set_focus(vm, a, false)
    metric, has_metric := js_element_metric(a, "offsetWidth")
    testing.expect(t, has_metric)
    testing.expect_value(t, metric, f32(40))

    // Same tab id but another navigation cannot expose the previous source.
    s.tabs[1].navigation_id += 1
    testing.expect_value(t, js_computed_style(a, "color"), "")
    testing.expect_value(t, js_computed_style(a, "width"), "")
    // A missing owner likewise clears a freshly published source.
    js_style_source_set(s.tabs[1].styles, s.tabs[1].layout, 800, 600)
    c.id = 1234
    js_style_flush_set(interaction_flush, &c)
    testing.expect_value(t, js_computed_style(a, "color"), "")
}

@(test)
interaction_runtime_pointer_keyboard_and_removal :: proc(t: ^testing.T) {
    root := html.parse(`<html><body><button><span>button</span></button><input></body></html>`)
    defer dom.free_tree(root)
    vm := js.load_page(root)
    defer js.vm_free(vm)
    button := dom.find_first(root, "button")
    span := dom.find_first(root, "span")
    input := dom.find_first(root, "input")
    tab := Tab{dom = root, vm = vm, navigation_id = 1}
    interaction_prepare(&tab)
    interaction_pointer(&tab.interaction, span.children[0], true, true)
    testing.expect_value(t, tab.interaction.hover, span)
    testing.expect_value(t, tab.interaction.active, span)
    testing.expect_value(t, tab.interaction.focus, button)
    testing.expect(t, !tab.interaction.focus_visible)
    interaction_push_focus(&tab)
    testing.expect_value(t, vm.dom_focus, button)
    testing.expect(t, !vm.dom_focus_keyboard)

    interaction_pointer(&tab.interaction, input, false, false)
    testing.expect_value(t, tab.interaction.hover, input)
    testing.expect_value(t, tab.interaction.active, cast(^dom.Node)nil)
    testing.expect_value(t, tab.interaction.focus, button)
    interaction_tab(&tab, false)
    testing.expect_value(t, tab.interaction.focus, input)
    testing.expect(t, tab.interaction.focus_visible && tab.interaction_focus_request)
    interaction_tab(&tab, true)
    testing.expect_value(t, tab.interaction.focus, button)
    interaction_push_focus(&tab)
    testing.expect(t, vm.dom_focus_keyboard && vm.dom_focus_visible)
    // Moving the pointer must not steal keyboard focus or its visible ring.
    interaction_pointer(&tab.interaction, nil, false, false)
    testing.expect_value(t, tab.interaction.hover, cast(^dom.Node)nil)
    testing.expect_value(t, tab.interaction.focus, button)
    testing.expect(t, tab.interaction.focus_visible)
    // Editable controls retain a visible focus ring even on pointer activation.
    interaction_pointer(&tab.interaction, input, true, true)
    testing.expect(t, tab.interaction.focus_visible)
    interaction_push_focus(&tab)
    testing.expect(t, !vm.dom_focus_keyboard)

    interaction_pointer(&tab.interaction, button, true, true)
    interaction_push_focus(&tab)
    js.vm_run(vm, `document.body.removeChild(document.querySelector('button'))`)
    interaction_prepare(&tab)
    interaction_pull_focus(&tab)
    testing.expect_value(t, tab.interaction.hover, cast(^dom.Node)nil)
    testing.expect_value(t, tab.interaction.active, cast(^dom.Node)nil)
    testing.expect_value(t, tab.interaction.focus, cast(^dom.Node)nil)
    testing.expect_value(t, vm.dom_focus, cast(^dom.Node)nil)
    testing.expect(t, !tab.interaction.focus_visible)

    interaction_pointer(&tab.interaction, input, true, true)
    tab.interaction_focus_request = true
    tab.navigation_id += 1 // root address may be reused across navigation
    interaction_prepare(&tab)
    testing.expect_value(t, tab.interaction, Selector_Interaction{live = true})
    testing.expect(t, !tab.interaction_focus_request)
    tab.dom = nil
    interaction_prepare(&tab)
    testing.expect_value(t, tab.interaction, Selector_Interaction{})
}

@(test)
interaction_runtime_inline_source_clipping :: proc(t: ^testing.T) {
    // Synthetic fixed advances, as in text_direction_test: no atlas/window.
    advances: [128]f32
    for &advance in advances do advance = 10
    font := im.Font{FontSize = 20, IndexAdvanceX = {Size = 128, Capacity = 128, Data = &advances[0]}}
    defer text_metrics_clear()
    b := Box{}
    it := Inline_Item{kind = .Word, text = "abcd", source_start = 2,
        font = &font, fsize = 20, em = 1, x = 10, y = 20, w = 40, h = 20,
        ibl = 3, ibr = 5, ipt = 2, ipb = 4}
    // The painted word is [2,6); leaves can straddle either end or be inside.
    cases := []struct { offset, length: int, rect: Rect, ok: bool }{
        {0, 3, {107, 218, 13, 26}, true},
        {3, 2, {120, 218, 20, 26}, true},
        {5, 4, {140, 218, 15, 26}, true},
        {0, 8, {107, 218, 48, 26}, true},
        {0, 2, {}, false},
        {6, 2, {}, false},
    }
    for c in cases {
        source := Inline_Source{length = c.length}
        rect, ok := interaction_inline_rect(&b, &it, &source, c.offset, {100, 200})
        testing.expect_value(t, ok, c.ok)
        if ok do testing.expect_value(t, rect, c.rect)
    }
    source := Inline_Source{length = 2}
    it.bidi_level = 1
    rect, ok := interaction_inline_rect(&b, &it, &source, 3, {100, 200})
    testing.expect(t, ok)
    testing.expect_value(t, rect, Rect{120, 218, 20, 26})
    it.bidi_level = 0
    b.writing_mode = .Vertical_Rl
    it.w, it.h = 20, 40
    rect, ok = interaction_inline_rect(&b, &it, &source, 3, {100, 200})
    testing.expect(t, ok)
    testing.expect_value(t, rect, Rect{110, 230, 20, 20})
    source.length = 8
    rect, ok = interaction_inline_rect(&b, &it, &source, 0, {100, 200})
    testing.expect(t, ok)
    testing.expect_value(t, rect, Rect{110, 220, 20, 40})
    // Suppressed items must never become hit targets, regardless of provenance.
    it.hidden = true
    _, ok = interaction_inline_rect(&b, &it, &source, 0, {})
    testing.expect(t, !ok)
    it.hidden = false
    it.invisible = true
    _, ok = interaction_inline_rect(&b, &it, &source, 0, {})
    testing.expect(t, !ok)
    it.invisible = false
    it.kind = .Break
    _, ok = interaction_inline_rect(&b, &it, &source, 0, {})
    testing.expect(t, !ok)
    _, ok = interaction_inline_rect(&b, &it, nil, 0, {})
    testing.expect(t, !ok)
}
