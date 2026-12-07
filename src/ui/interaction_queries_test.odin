package ui

import "core:testing"
import "core:strings"
import dom "../dom"
import html "../html"
import js "../js"

@(test)
interaction_queries_follow_vm_state :: proc(t: ^testing.T) {
    root := html.parse(`<html><body><div id="p"><button id="a"></button><input id="b"></div></body></html>`)
    defer dom.free_tree(root)
    vm := js.load_page(root)
    defer js.vm_free(vm)
    vm.dom_hover = dom.find_first(root, "button")
    vm.dom_active = vm.dom_hover
    result := js.vm_run(vm, `(function(){
        var a = document.getElementById('a'), b = document.getElementById('b');
        var p = document.getElementById('p');
        var ok = a.matches(':hover:active:not(:focus)') && p.matches(':hover:active');
        ok = ok && document.querySelector(':is(button:hover:active)') === a;
        ok = ok && document.querySelectorAll('#p:has(> :hover)').length === 1;
        ok = ok && a.closest(':hover') === a && b.closest(':hover') === p;
        a.focus();
        ok = ok && a.matches(':focus:not(:focus-visible)') && p.matches(':focus-within');
        ok = ok && document.querySelector(':focus') === a;
        ok = ok && p.querySelector(':nth-child(1 of :focus)') === a;
        b.focus();
        ok = ok && !a.matches(':focus') && b.matches(':focus:focus-visible');
        ok = ok && document.querySelectorAll(':focus').length === 1;
        ok = ok && document.querySelector('#p:has(:focus-visible)') === p;
        b.blur();
        ok = ok && document.querySelector(':focus') === null && !p.matches(':focus-within');
        a.remove();
        return ok && !a.matches(':hover, :active, :focus') && !p.matches(':hover, :active');
    })()`)
    testing.expect_value(t, result, js.Value(true))
}

@(test)
interaction_queries_isolate_documents :: proc(t: ^testing.T) {
    first := html.parse(`<html><body><input></body></html>`)
    second := html.parse(`<html><body><button></button></body></html>`)
    defer dom.free_tree(first)
    defer dom.free_tree(second)
    a := js.load_page(first); defer js.vm_free(a)
    b := js.load_page(second); defer js.vm_free(b)
    a.dom_hover = dom.find_first(first, "input")
    b.dom_active = dom.find_first(second, "button")
    saved := g_selector_interaction
    g_selector_interaction = {live = true, hover = b.dom_active, focus = a.dom_hover}
    defer g_selector_interaction = saved
    js.vm_run(a, `document.getElementsByTagName('input')[0].focus()`)
    testing.expect_value(t, js.vm_run(b, `document.querySelector(':focus, :hover') === null && document.querySelector('button:active').tagName === 'BUTTON'`), js.Value(true))
    testing.expect_value(t, js.vm_run(a, `document.querySelector('input:hover:focus:focus-visible') !== null && document.querySelector(':active') === null`), js.Value(true))
    testing.expect_value(t, js.vm_run(b, `document.querySelector(':focus') === null`), js.Value(true))
}

@(test)
interaction_tabindex_positive_stable_order :: proc(t: ^testing.T) {
    root := html.parse(`<html><body><button id="native"></button><div id="three" tabindex=" 3 "></div><div id="one" tabindex="1"></div><div id="tie" tabindex="1"></div><div id="zero" tabindex="0"></div><div tabindex="-1"></div><div tabindex="bogus"></div><div hidden><button tabindex="1"></button></div><div inert><button tabindex="1"></button></div><input disabled tabindex="1"></body></html>`)
    defer dom.free_tree(root)
    tab := Tab{dom = root}
    order := []string{"one", "tie", "three", "native", "zero"}
    for id in order {
        interaction_tab(&tab, false)
        testing.expect_value(t, tab.interaction.focus.attrs["id"], id)
    }
    interaction_tab(&tab, false)
    testing.expect_value(t, tab.interaction.focus.attrs["id"], "one")
    for i := len(order)-1; i >= 0; i -= 1 {
        interaction_tab(&tab, true)
        testing.expect_value(t, tab.interaction.focus.attrs["id"], order[i])
    }
}

@(test)
interaction_animation_events_survive_focus_rebuild :: proc(t: ^testing.T) {
    root := html.parse(`<html><body><button></button><div></div><div></div></body></html>`)
    defer dom.free_tree(root)
    vm := js.load_page(root); defer js.vm_free(vm)
    s := State{}
    append(&s.tabs, Tab{id = 71, navigation_id = 2, dom = root, vm = vm,
        css_text = strings.clone(`button{width:10px}button:focus{width:30px}div{animation:Fade 1s}@keyframes Fade{from{opacity:0}to{opacity:1}}`)})
    defer {
        js_style_source_free()
        free_layout(s.tabs[0].layout)
        free_styles(s.tabs[0].styles)
        tab_drop_rules(&s.tabs[0])
        delete(s.tabs[0].css_text)
        delete(s.tabs)
    }
    restyle_tab(&s.tabs[0], 800, 600)
    c := Interaction_Flush_Context{s = &s, id = 71, navigation = 2, vw = 800, vh = 600}
    js_style_flush_set(interaction_flush, &c)
    js.vm_run(vm, `var names=[]; document.body.addEventListener('animationstart', function(e){
        document.getElementsByTagName('button')[0].focus();
        names.push(e.animationName + ':' + getComputedStyle(document.activeElement).width);
    });`)
    animation_step_tree(s.tabs[0].layout, 0.1)
    testing.expect(t, animation_dispatch(s.tabs[0].layout, vm))
    testing.expect_value(t, js.vm_run(vm, `names.join('|')`), js.Value("Fade:30px|Fade:30px"))
}
