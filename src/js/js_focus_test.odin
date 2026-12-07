package js

import "core:strings"
import "core:testing"
import dom "../dom"

@(private = "file")
focus_document :: proc() -> ^dom.Node {
    root := dom.make_node(.Document)
    html := dom.make_node(.Element); html.tag = strings.clone("html")
    body := dom.make_node(.Element); body.tag = strings.clone("body")
    dom.append_child(root, html)
    dom.append_child(html, body)
    return root
}

@(test)
test_focus_bindings_active_element :: proc(t: ^testing.T) {
    root := focus_document()
    defer dom.free_tree(root)
    vm := vm_create_with_dom(root)
    defer vm_free(vm)
    r := vm_run(vm, `
        document.body.innerHTML = '<button id="b">B</button><input id="i"><textarea id="ta"></textarea>';
        var b = document.getElementById('b'), i = document.getElementById('i');
        var events = 0;
        b.addEventListener('focus', function(){ events++; });
        b.addEventListener('blur', function(){ events++; });
        var ok = document.activeElement === document.body;
        b.focus(); ok = ok && document.activeElement === b;
        i.blur(); ok = ok && document.activeElement === b;
        b.blur(); ok = ok && document.activeElement === document.body;
        i.focus(); ok = ok && document.activeElement === i;
        i.remove(); ok = ok && document.activeElement === document.body;
        var descriptor = Object.getOwnPropertyDescriptor(document, 'activeElement');
        ok && typeof descriptor.get === 'function' && events === 2;
    `)
    testing.expect_value(t, r, Value(true))
    testing.expect(t, vm.dom_focus == nil)
    testing.expect_value(t, vm.dom_focus_revision, u64(4))
}

@(test)
test_focus_api_revision_modality :: proc(t: ^testing.T) {
    root := focus_document()
    defer dom.free_tree(root)
    vm := vm_create_with_dom(root)
    defer vm_free(vm)
    vm_run(vm, `document.body.innerHTML = '<button></button><input><textarea></textarea>';`)
    button := dom.find_first(root, "button")
    input := dom.find_first(root, "input")
    vm_set_focus(vm, button, false)
    testing.expect(t, vm.dom_focus == button && !vm.dom_focus_visible)
    testing.expect_value(t, vm.dom_focus_revision, u64(1))
    vm_set_focus(vm, button, false)
    testing.expect_value(t, vm.dom_focus_revision, u64(1))
    vm_set_focus(vm, button, true)
    testing.expect_value(t, vm.dom_focus_revision, u64(2))
    vm_set_focus(vm, nil, true)
    testing.expect(t, vm.dom_focus == nil && !vm.dom_focus_visible)
    vm_run(vm, `document.getElementsByTagName('input')[0].focus()`)
    testing.expect(t, vm.dom_focus == input && vm.dom_focus_visible)
    vm_run(vm, `document.getElementsByTagName('button')[0].focus()`)
    testing.expect(t, vm.dom_focus == button && vm.dom_focus_visible)
    vm_set_focus(vm, nil, false)
    vm.dom_focus_keyboard = true
    vm_run(vm, `document.getElementsByTagName('button')[0].focus()`)
    testing.expect(t, vm.dom_focus == button && vm.dom_focus_visible)
    vm.dom_focus_keyboard = false
    vm_set_focus(vm, nil, false)
    vm_run(vm, `document.getElementsByTagName('button')[0].focus()`)
    testing.expect(t, vm.dom_focus == button && !vm.dom_focus_visible)
    vm_run(vm, `document.getElementsByTagName('textarea')[0].focus()`)
    testing.expect(t, vm.dom_focus_visible)
}

@(test)
test_focus_reject_invalid_targets :: proc(t: ^testing.T) {
    root := focus_document()
    defer dom.free_tree(root)
    vm := vm_create_with_dom(root)
    defer vm_free(vm)
    r := vm_run(vm, `
        document.body.innerHTML = '<button id="b"></button><div id="plain"></div><input id="d" disabled><input id="h" type="hidden"><div hidden><button id="nested"></button></div><a id="a"></a><div id="tab" tabindex="-1"></div><div id="edit" contenteditable></div>';
        var b = document.getElementById('b'); b.focus();
        var ok = true;
        ['plain','d','h','nested','a'].forEach(function(id) {
            document.getElementById(id).focus();
            ok = ok && document.activeElement === b;
        });
        document.createElement('input').focus(); ok = ok && document.activeElement === b;
        var tab = document.getElementById('tab'); tab.focus(); ok = ok && document.activeElement === tab;
        var edit = document.getElementById('edit'); edit.focus(); ok = ok && document.activeElement === edit;
        b.focus(); b.disabled = true; ok = ok && document.activeElement === document.body;
        b.disabled = false; b.focus(); b.hidden = true;
        ok && document.activeElement === document.body;
    `)
    testing.expect_value(t, r, Value(true))
    // A node attached to a different document must not be focused by this VM.
    other := focus_document()
    defer dom.free_tree(other)
    foreign_node := dom.make_node(.Element); foreign_node.tag = strings.clone("input")
    dom.append_child(other, foreign_node)
    revision := vm.dom_focus_revision
    vm_set_focus(vm, foreign_node, true)
    vm_set_focus(vm, root, true)
    testing.expect(t, vm.dom_focus == nil)
    testing.expect_value(t, vm.dom_focus_revision, revision)
}

@(test)
test_focus_active_element_fallback :: proc(t: ^testing.T) {
    root := focus_document()
    defer dom.free_tree(root)
    vm := vm_create_with_dom(root)
    defer vm_free(vm)
    r := vm_run(vm, `
        document.body.remove();
        var ok = document.activeElement === document.documentElement;
        document.documentElement.remove();
        ok && document.activeElement === null;
    `)
    testing.expect_value(t, r, Value(true))
}

@(test)
test_focus_events_capture_bubble_related_and_modality :: proc(t: ^testing.T) {
    root := focus_document(); defer dom.free_tree(root)
    vm := vm_create_with_dom(root); defer vm_free(vm)
    result := vm_run(vm, `(function(){
        document.body.innerHTML = '<button id="a"></button><input id="b">';
        var a = document.getElementById('a'), b = document.getElementById('b');
        var log = [], invalid = false, bubbledFocus = 0;
        function record(e) {
            log.push(e.type + ':' + e.target.id + ':' + (e.relatedTarget ? e.relatedTarget.id : '-'));
            invalid = invalid || e.cancelable || e.defaultPrevented;
            e.preventDefault(); invalid = invalid || e.defaultPrevented;
            if (e.type === 'blur') invalid = invalid || document.activeElement !== document.body;
            if (e.type === 'focus') invalid = invalid || document.activeElement !== e.target;
        }
        document.addEventListener('focus', record, true);
        document.addEventListener('blur', record, {capture:true});
        document.addEventListener('focusin', record);
        document.addEventListener('focusout', record);
        document.addEventListener('focus', function(){ bubbledFocus++; });
        a.focus(); a.focus(); b.focus(); b.blur();
        return !invalid && bubbledFocus === 0 && log.join('|') ===
            'focus:a:-|focusin:a:-|blur:a:b|focusout:a:b|focus:b:a|focusin:b:a|blur:b:-|focusout:b:-';
    })()`)
    testing.expect_value(t, result, Value(true))
    // Only a focus-visible change: no second focus/focusin pair.
    vm_run(vm, `var focusCount=0; var target=document.getElementById('a'); target.addEventListener('focus',function(){focusCount++}); target.focus();`)
    vm_set_focus(vm, dom.find_first(root, "button"), true)
    testing.expect_value(t, vm_run(vm, `focusCount`), Value(f64(1)))
}

@(test)
test_focus_events_reentrant_redirect_and_removed_target :: proc(t: ^testing.T) {
    root := focus_document(); defer dom.free_tree(root)
    vm := vm_create_with_dom(root); defer vm_free(vm)
    result := vm_run(vm, `(function(){
        document.body.innerHTML = '<button id="a"></button><button id="b"></button><button id="c"></button>';
        var a=document.getElementById('a'), b=document.getElementById('b'), c=document.getElementById('c');
        var log=[];
        a.focus();
        a.addEventListener('blur', function(){ c.focus(); });
        b.focus();
        var ok = document.activeElement === c;
        b.addEventListener('focus', function(){ c.focus(); });
        b.addEventListener('focusin', function(){ log.push('stale'); });
        b.focus();
        ok = ok && document.activeElement === c && log.length === 0;
        c.addEventListener('blur', function(){ log.push('removed'); });
        c.remove();
        return ok && document.activeElement === document.body && log.length === 0;
    })()`)
    testing.expect_value(t, result, Value(true))
}

@(test)
test_focus_capture_removal_and_stop_propagation :: proc(t: ^testing.T) {
    root := focus_document(); defer dom.free_tree(root)
    vm := vm_create_with_dom(root); defer vm_free(vm)
    result := vm_run(vm, `(function(){
        document.body.innerHTML='<button></button>';
        var b=document.getElementsByTagName('button')[0], log=[];
        function removed(){log.push('removed');}
        document.addEventListener('focus',removed,true);
        document.removeEventListener('focus',removed,{capture:true});
        document.addEventListener('focus',function(e){log.push('capture:'+e.eventPhase)},true);
        b.addEventListener('focus',function(e){log.push('target:'+e.eventPhase);e.stopPropagation()},true);
        b.addEventListener('focus',function(){log.push('same-target')});
        b.addEventListener('focusin',function(e){e.stopImmediatePropagation();log.push('first')});
        b.addEventListener('focusin',function(){log.push('second')});
        document.addEventListener('focusin',function(){log.push('bubble')});
        b.focus();
        return log.join('|') === 'capture:1|target:2|same-target|first';
    })()`)
    testing.expect_value(t, result, Value(true))
}
