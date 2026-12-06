package ui

import "core:testing"
import css "../css"
import dom "../dom"

// Compute the real cascade, not the compatibility single-state hover probe.
// Each invocation restores even a pre-existing live interaction context.
@(private = "file")
selector_interaction_expect :: proc(t: ^testing.T, root: ^dom.Node, rules: ^[dynamic]css.Rule, interaction: Selector_Interaction, nodes: []^dom.Node, widths, heights: []f32) {
    saved := g_selector_interaction
    g_selector_interaction = interaction
    defer g_selector_interaction = saved
    testing.expect(t, interaction.live)
    styles, _ := compute_styles(root, rules)
    defer free_styles(styles)
    for node, i in nodes {
        value, ok := styles[node]
        testing.expect(t, ok)
        testing.expect_value(t, value.width, widths[i])
        testing.expect_value(t, value.height, heights[i])
        // Live styles must not leave a second, synthetic hover cascade behind.
        testing.expect(t, !value.hover.has_color)
        testing.expect(t, !value.hover.has_bg)
    }
}

@(test)
selector_interaction_conjunction_and_independent_states :: proc(t: ^testing.T) {
    root := dom.make_node(.Document)
    defer dom.free_tree(root)
    isolation_sheet(root, `
        .x { width:10px; height:10px; color:blue }
        .x:hover:focus { width:40px; color:red }
        .x:active { height:30px }
        .x:hover:focus:active { height:60px }
    `)
    x := isolation_element(root, "button", "x")
    other := isolation_element(root, "button", "x")
    rules, keys := css.parse(collect_css(root))
    defer css.free_rules(&rules)
    defer css.free_keyframes(&keys)
    // All eight combinations: neither, each alone, each pair, and all three.
    for bits in 0..<8 {
        interaction := Selector_Interaction{live = true}
        if bits & 1 != 0 do interaction.hover = x
        if bits & 2 != 0 do interaction.focus = x
        if bits & 4 != 0 do interaction.active = x
        width: f32 = 10
        height: f32 = 10
        if bits & 3 == 3 do width = 40
        if bits & 4 != 0 do height = 30
        if bits == 7 do height = 60
        selector_interaction_expect(t, root, &rules, interaction, {x, other}, {width, 10}, {height, 10})
    }
    // Hover/focus on different elements cannot satisfy one compound.
    selector_interaction_expect(t, root, &rules,
        {live = true, hover = x, focus = other, active = other},
        {x, other}, {10, 10}, {10, 30})
    selector_interaction_expect(t, root, &rules,
        {live = true, hover = other, focus = x, active = x},
        {x, other}, {10, 10}, {30, 10})
}

@(test)
selector_interaction_hover_ancestor_cascade :: proc(t: ^testing.T) {
    root := dom.make_node(.Document)
    defer dom.free_tree(root)
    isolation_sheet(root, `
        .item { width:10px; height:10px }
        .menu:hover .item { width:40px }
        .menu:focus .item { height:30px }
        .menu:hover .item:active { height:60px }
    `)
    menu := isolation_element(root, "div", "menu")
    item := isolation_element(menu, "button", "item")
    sibling := isolation_element(menu, "button", "item")
    outside := isolation_element(root, "button", "item")
    rules, keys := css.parse(collect_css(root))
    defer css.free_rules(&rules)
    defer css.free_keyframes(&keys)
    selector_interaction_expect(t, root, &rules, {live = true},
        {item, sibling, outside}, {10, 10, 10}, {10, 10, 10})
    selector_interaction_expect(t, root, &rules, {live = true, hover = menu},
        {item, sibling, outside}, {40, 40, 10}, {10, 10, 10})
    // The hovered leaf also hovers its menu; its sibling is not :active.
    selector_interaction_expect(t, root, &rules,
        {live = true, hover = item, focus = outside, active = item},
        {item, sibling, outside}, {40, 40, 10}, {60, 10, 10})
    selector_interaction_expect(t, root, &rules,
        {live = true, hover = outside, focus = menu, active = item},
        {item, sibling, outside}, {10, 10, 10}, {30, 30, 10})
}

@(test)
selector_interaction_focus_variants :: proc(t: ^testing.T) {
    root := dom.make_node(.Document)
    defer dom.free_tree(root)
    isolation_sheet(root, `
        .target { width:10px; height:10px }
        .target:focus-within { width:20px }
        .target:focus { width:30px }
        .target:focus-visible { height:40px }
    `)
    parent := isolation_element(root, "div", "target")
    leaf := isolation_element(parent, "input", "target")
    other := isolation_element(root, "button", "target")
    rules, keys := css.parse(collect_css(root))
    defer css.free_rules(&rules)
    defer css.free_keyframes(&keys)
    selector_interaction_expect(t, root, &rules,
        {live = true, hover = leaf, active = leaf, focus_visible = true},
        {parent, leaf, other}, {10, 10, 10}, {10, 10, 10})
    selector_interaction_expect(t, root, &rules, {live = true, focus = leaf},
        {parent, leaf, other}, {20, 30, 10}, {10, 10, 10})
    selector_interaction_expect(t, root, &rules,
        {live = true, focus = leaf, focus_visible = true},
        {parent, leaf, other}, {20, 30, 10}, {10, 40, 10})
    selector_interaction_expect(t, root, &rules,
        {live = true, focus = parent, focus_visible = true},
        {parent, leaf, other}, {30, 10, 10}, {40, 10, 10})
    selector_interaction_expect(t, root, &rules, {live = true, focus = other},
        {parent, leaf, other}, {10, 10, 30}, {10, 10, 10})
    selector_interaction_expect(t, root, &rules, {live = true},
        {parent, leaf, other}, {10, 10, 10}, {10, 10, 10})
}

@(test)
selector_interaction_functional_pseudos :: proc(t: ^testing.T) {
    root := dom.make_node(.Document)
    defer dom.free_tree(root)
    isolation_sheet(root, `
        .target, .box { width:10px; height:10px }
        .target:is(:hover, :focus) { width:20px }
        .target:where(:hover:focus) { height:30px }
        .target:not(:hover):not(:focus) { width:40px }
        .target:is(:hover):not(:focus) { height:50px }
        .target:where(:active) { height:60px }
        .box:has(> .target:is(:hover, :focus)) { width:70px }
        .box:has(> .target:hover:focus):not(:active) { height:80px }
        .box:has(> .target:active) { height:90px }
    `)
    box := isolation_element(root, "div", "box")
    target := isolation_element(box, "button", "target")
    outside := isolation_element(root, "button", "target")
    rules, keys := css.parse(collect_css(root))
    defer css.free_rules(&rules)
    defer css.free_keyframes(&keys)
    selector_interaction_expect(t, root, &rules, {live = true},
        {target, box}, {40, 10}, {10, 10})
    selector_interaction_expect(t, root, &rules, {live = true, hover = target},
        {target, box}, {20, 70}, {50, 10})
    selector_interaction_expect(t, root, &rules, {live = true, focus = target},
        {target, box}, {20, 70}, {10, 10})
    selector_interaction_expect(t, root, &rules,
        {live = true, hover = target, focus = target},
        {target, box}, {20, 70}, {30, 80})
    selector_interaction_expect(t, root, &rules,
        {live = true, hover = target, focus = outside},
        {target, box}, {20, 70}, {50, 10})
    selector_interaction_expect(t, root, &rules, {live = true, active = target},
        {target, box}, {40, 10}, {60, 90})
    selector_interaction_expect(t, root, &rules,
        {live = true, hover = target, focus = target, active = box},
        {target, box}, {20, 70}, {30, 10})
    selector_interaction_expect(t, root, &rules,
        {live = true, hover = outside, focus = outside, active = outside},
        {target, box}, {40, 10}, {10, 10})
}

@(test)
selector_interaction_nested_list_specificity :: proc(t: ^testing.T) {
    root := dom.make_node(.Document)
    defer dom.free_tree(root)
    isolation_sheet(root, `
        .item { width:10px; height:10px }
        .x:hover, #unused {
            & .item { width:70px }
            & .item:focus { height:80px }
        }
        .x:hover .item { width:20px }
        .x:hover .item:focus { height:30px }
    `)
    x := isolation_element(root, "div", "x")
    item := isolation_element(x, "button", "item")
    outside := isolation_element(root, "button", "item")
    rules, keys := css.parse(collect_css(root))
    defer css.free_rules(&rules)
    defer css.free_keyframes(&keys)
    // The unused ID contributes the parent's maximum specificity, but cannot
    // make the .x:hover branch match while .x is not hovered.
    selector_interaction_expect(t, root, &rules, {live = true, focus = item},
        {item, outside}, {10, 10}, {10, 10})
    selector_interaction_expect(t, root, &rules, {live = true, hover = x},
        {item, outside}, {70, 10}, {10, 10})
    selector_interaction_expect(t, root, &rules,
        {live = true, hover = item, focus = item},
        {item, outside}, {70, 10}, {80, 10})
    selector_interaction_expect(t, root, &rules,
        {live = true, hover = outside, focus = item, active = x},
        {item, outside}, {10, 10}, {10, 10})
}
