package ui

import "core:testing"
import css "../css"
import dom "../dom"
import html "../html"
import js "../js"

@(private = "file")
Interaction_CSSOM_Test :: struct {
    root: ^dom.Node,
    vm: ^js.Interp,
    styles: map[^dom.Node]Computed,
    rules: [dynamic]css.Rule,
    kf: [dynamic]css.Keyframe_Set,
    revision: u64,
    calls, restyles: int,
}

// The fixture is stable for the test's scope, unlike an element of app.tabs.
// Production resolves the tab by identity and uses restyle_tab instead.
@(private = "file")
interaction_cssom_flush_test :: proc(data: rawptr, node: ^dom.Node) {
    c := cast(^Interaction_CSSOM_Test)data
    c.calls += 1
    if !interaction_contains(c.root, node) do return
    if c.revision == c.vm.dom_focus_revision do return
    // Exercise recursion protection before replacing the old source.
    _ = js_computed_style(node, "display")
    saved := g_selector_interaction
    g_selector_interaction = {live = true, focus = c.vm.dom_focus, focus_visible = c.vm.dom_focus_visible}
    defer g_selector_interaction = saved
    free_styles(c.styles)
    c.styles, _ = compute_styles(c.root, &c.rules, 800, 600, c.kf[:])
    // No layout is needed for the properties tested. Publishing is mandatory:
    // the preceding free_styles invalidated the CSSOM source's borrowed map.
    js_style_source_set(c.styles, nil, 800, 600)
    c.revision = c.vm.dom_focus_revision
    c.restyles += 1
}

@(test)
test_interaction_cssom_synchronous_focus :: proc(t: ^testing.T) {
    c := Interaction_CSSOM_Test{}
    c.root = html.parse(`<style>
        #a { color: rgb(1,2,3); width: 10px }
        #a:focus { color: rgb(4,5,6); width: 40px }
        #a:focus-visible { background-color: rgb(7,8,9) }
        #parent { color: rgb(10,11,12) }
        #parent:focus-within { color: rgb(13,14,15) }
    </style><div id="parent"><input id="a"></div>`)
    html.normalize_document(c.root)
    c.vm = js.load_page(c.root)
    c.rules, c.kf = css.parse(collect_css(c.root))
    saved := g_selector_interaction
    g_selector_interaction = {live = true}
    defer g_selector_interaction = saved
    c.styles, _ = compute_styles(c.root, &c.rules, 800, 600, c.kf[:])
    defer {
        js_style_source_free()
        js.vm_free(c.vm)
        free_styles(c.styles)
        css.free_rules(&c.rules)
        css.free_keyframes(&c.kf)
        dom.free_tree(c.root)
    }
    js_style_source_set(c.styles, nil, 800, 600)
    js_style_flush_set(interaction_cssom_flush_test, &c)
    value := js.vm_run(c.vm, `(function(){
        var a = document.getElementById('a');
        var p = document.getElementById('parent');
        var s = getComputedStyle(a);
        var before = s.color;
        a.focus();
        var focused = s.color + '|' + s.width + '|' + s.backgroundColor;
        var within = getComputedStyle(p).color;
        a.blur();
        return before + '|' + focused + '|' + within + '|' + s.color + '|' + getComputedStyle(p).color;
    })()`)
    actual, ok := value.(string)
    testing.expect(t, ok)
    testing.expect_value(t, actual, "rgb(1, 2, 3)|rgb(4, 5, 6)|40px|rgb(7, 8, 9)|rgb(13, 14, 15)|rgb(1, 2, 3)|rgb(10, 11, 12)")
    testing.expect_value(t, c.restyles, 2)
    testing.expect_value(t, c.calls, 7) // recursive reads do not invoke the callback
    testing.expect_value(t, g_selector_interaction, Selector_Interaction{live = true})

    // Normal publication (switching source/page) drops the old borrowed context.
    calls := c.calls
    js_style_source_set(c.styles, nil, 800, 600)
    _ = js_computed_style(c.root, "display")
    testing.expect_value(t, c.calls, calls)
    // clear/free must also detach it, even if a new source is subsequently set.
    js_style_flush_set(interaction_cssom_flush_test, &c)
    js_style_source_clear()
    _ = js_computed_style(c.root, "display")
    testing.expect_value(t, c.calls, calls)
    js_style_source_set(c.styles, nil, 800, 600)
    _ = js_computed_style(c.root, "display")
    testing.expect_value(t, c.calls, calls)
}
