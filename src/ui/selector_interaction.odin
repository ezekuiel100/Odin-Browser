package ui

import css "../css"
import dom "../dom"

// Inclusive ancestry also crosses the engine's synthetic shadow-root node.
interaction_ancestor :: proc(ancestor, target: ^dom.Node) -> bool {
    if ancestor == nil do return false
    for p := target; p != nil; p = p.parent do if p == ancestor do return true
    return false
}

interaction_matches :: proc(c: css.Compound, n: ^dom.Node, state: Selector_Interaction) -> bool {
    requirements := c.states
    if c.state != .None do requirements += {c.state}
    if requirements == {} do return true
    hover, focus, active := state.hover, state.focus, state.active
    visible := state.focus_visible
    #partial switch state.state {
    case .Hover: hover = state.node
    case .Focus: focus = state.node
    case .Active: active = state.node
    case .Focus_Visible: focus = state.node; visible = true
    case .Focus_Within: focus = state.node
    }
    for required in requirements {
        #partial switch required {
        case .Hover: if !interaction_ancestor(n, hover) do return false
        case .Focus: if n != focus do return false
        case .Active: if !interaction_ancestor(n, active) do return false
        case .Focus_Visible: if n != focus || !visible do return false
        case .Focus_Within: if !interaction_ancestor(n, focus) do return false
        }
    }
    return true
}
