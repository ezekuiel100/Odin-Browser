package js

import "core:strconv"
import "core:strings"
import dom "../dom"

// Basic DOM focus only: no focus/blur/focusin/focusout events, scrolling,
// tab navigation or layout/CSS visibility checks yet. Hidden ancestors and
// input[type=hidden] are rejected; disabled applies to native form controls.
// The embedder owns dom_focus_keyboard (last input modality).
dom_focus_eligible :: proc(vm: ^Interp, node: ^dom.Node) -> bool {
    if node == nil || node.kind != .Element do return false
    root := cast(^dom.Node) vm.document_node
    connected := false
    for p := node; p != nil; p = p.parent {
        if _, hidden := p.attrs["hidden"]; hidden do return false
        if p == root do connected = true
    }
    if !connected do return false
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
    vm.dom_focus = node
    vm.dom_focus_visible = next_visible
    vm.dom_focus_revision += 1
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
