package js

import "core:strconv"
import "core:strings"
import dom "../dom"

// DOM focus and synchronous focus events. Hidden/inert ancestors and
// input[type=hidden] are rejected; disabled applies to native form controls.
// The embedder owns dom_focus_keyboard (last input modality).
dom_focus_eligible :: proc(vm: ^Interp, node: ^dom.Node) -> bool {
    if vm == nil || !dom_focus_target(node) do return false
    root := cast(^dom.Node)vm.document_node
    for p := node; p != nil; p = p.parent do if p == root do return true
    return false
}

// Shared with pointer focus and sequential navigation in the UI.
dom_focus_target :: proc(node: ^dom.Node) -> bool {
    if node == nil || node.kind != .Element do return false
    for p := node; p != nil; p = p.parent {
        if _, hidden := p.attrs["hidden"]; hidden do return false
        if _, inert := p.attrs["inert"]; inert do return false
    }
    switch node.tag {
    case "input", "button", "select", "textarea", "fieldset", "optgroup", "option":
        if _, disabled := node.attrs["disabled"]; disabled do return false
    }
    if node.tag == "input" && strings.equal_fold(node.attrs["type"], "hidden") do return false
    if index, has := node.attrs["tabindex"]; has {
        if _, valid := strconv.parse_int(strings.trim_space(index), 10); valid do return true
    }
    switch node.tag {
    case "input", "button", "select", "textarea", "iframe", "summary": return true
    case "a", "area":
        _, has := node.attrs["href"]
        return has
    }
    if editable, has := node.attrs["contenteditable"]; has {
        return editable == "" || strings.equal_fold(editable, "true") || strings.equal_fold(editable, "plaintext-only")
    }
    return false
}

// Public API for the embedder. nil clears focus; an ineligible/disconnected
// non-nil target is a no-op (does not blur the old target). Revision changes
// only when node or visibility changes. Clearing always clears visibility.
// Borrowed nodes must remain alive until focus is cleared or vm_free runs.
vm_set_focus :: proc(vm: ^Interp, node: ^dom.Node, visible: bool) {
    if vm == nil do return
    if node != nil && !dom_focus_eligible(vm, node) do return
    next_visible := node != nil && visible
    if vm.dom_focus == node && vm.dom_focus_visible == next_visible do return
    if vm.dom_focus == node {
        vm.dom_focus_visible = next_visible
        vm.dom_focus_revision += 1
        return // a modality change does not dispatch focus events
    }
    if vm.mo_task_depth == 0 {
        vm.steps = 0
        vm.call_depth = 0
        refresh_stack_limit(vm)
        reset_task_clock(vm)
    }
    mo_task_enter(vm)
    defer mo_task_exit(vm)
    old := vm.dom_focus
    vm.dom_focus = nil
    vm.dom_focus_visible = false
    // Detached/hidden/disabled targets lose focus silently on validation.
    old_live := old != nil && dom_focus_eligible(vm, old)
    if old != nil {
        vm.dom_focus_revision += 1
        revision := vm.dom_focus_revision
        if old_live {
            dispatch_focus_event(vm, old, node, "blur", false)
            if vm.dom_focus_revision != revision do return
            dispatch_focus_event(vm, old, node, "focusout", true)
            if vm.dom_focus_revision != revision do return
        }
    }
    if node == nil || !dom_focus_eligible(vm, node) do return
    vm.dom_focus = node
    vm.dom_focus_visible = next_visible
    vm.dom_focus_revision += 1
    revision := vm.dom_focus_revision
    dispatch_focus_event(vm, node, old_live ? old : nil, "focus", false)
    if vm.dom_focus_revision != revision || !dom_focus_eligible(vm, node) do return
    dispatch_focus_event(vm, node, old_live ? old : nil, "focusin", true)
}

dispatch_focus_event :: proc(vm: ^Interp, node, related: ^dom.Node, kind: string, bubbles: bool) {
    ev := new_object(vm)
    ev.proto = vm.focus_event_proto
    ev.props["type"] = kind
    ev.props["bubbles"] = bubbles
    ev.props["cancelable"] = false
    ev.props["relatedTarget"] = related != nil ? Value(wrap_element(vm, related)) : Value(JS_Null{})
    dispatch_event_obj(vm, node, kind, ev)
}

focus_event_ctor :: proc(vm: ^Interp, this: Value, args: []Value) -> Value {
    ev := new_object(vm)
    if kind, ok := arg(args, 0).(string); ok do ev.props["type"] = kind
    ev.props["bubbles"] = false
    ev.proto = vm.focus_event_proto
    ev.props["relatedTarget"] = JS_Null{}
    ev.props["cancelable"] = false
    if opts, ok := arg(args, 1).(^Object); ok {
        ev.props["bubbles"] = truthy(opts.props["bubbles"])
        if value, has := opts.props["relatedTarget"]; has do ev.props["relatedTarget"] = value
        if value, has := opts.props["cancelable"]; has do ev.props["cancelable"] = truthy(value)
    }
    return ev
}

dom_focus_text_input :: proc(node: ^dom.Node) -> bool {
    if node.tag == "textarea" do return true
    if node.tag != "input" do return false
    // Unknown/missing input types use the text state in HTML.
    switch strings.to_lower(node.attrs["type"], context.temp_allocator) {
    case "hidden", "button", "submit", "reset", "checkbox", "radio", "range", "color", "file", "image": return false
    }
    return true
}

native_focus :: proc(vm: ^Interp, this: Value, args: []Value) -> Value {
    if node := node_of(this); node != nil {
        visible := dom_focus_text_input(node) || vm.dom_focus_keyboard || vm.dom_focus_visible
        vm_set_focus(vm, node, visible)
    }
    return nil
}

native_blur :: proc(vm: ^Interp, this: Value, args: []Value) -> Value {
    if node := node_of(this); node != nil && node == vm.dom_focus do vm_set_focus(vm, nil, false)
    return nil
}

// Installed through Object.getters, not a cached document property. Validate
// again after DOM mutations; detached/disabled/hidden focus falls back to body
// (or html, or null) and invalidates the focus revision when read.
document_active_element :: proc(vm: ^Interp, this: Value, args: []Value) -> Value {
    root := node_of(this)
    if root == nil do return JS_Null{}
    if root == cast(^dom.Node) vm.document_node {
        if vm.dom_focus != nil && !dom_focus_eligible(vm, vm.dom_focus) do vm_set_focus(vm, nil, false)
        if vm.dom_focus != nil do return wrap_element(vm, vm.dom_focus)
    }
    if body := dom.find_first(root, "body"); body != nil do return wrap_element(vm, body)
    if html := dom.find_first(root, "html"); html != nil do return wrap_element(vm, html)
    return JS_Null{}
}
