package css

import "core:testing"

@(test)
interaction_states_combined_and_legacy :: proc(t: ^testing.T) {
    cases := []struct { text: string, first: Element_State, states: bit_set[Element_State], spec: [3]int }{
        {":hover:focus:active:focus-visible:focus-within", .Hover, {.Hover, .Focus, .Active, .Focus_Visible, .Focus_Within}, {0,5,0}},
        {"input:focus-visible:hover:focus-visible", .Focus_Visible, {.Focus_Visible, .Hover}, {0,3,1}},
        {":focus-within:active", .Focus_Within, {.Focus_Within, .Active}, {0,2,0}},
        {":ACTIVE:HOVER", .Active, {.Active, .Hover}, {0,2,0}},
        {"button", .None, {}, {0,0,1}},
    }
    for c in cases {
        sels := parse_selectors(c.text)
        if testing.expect_value(t, len(sels), 1) {
            p := sels[0].parts[0]
            testing.expect_value(t, p.states, c.states)
            testing.expect_value(t, p.state, c.first)
            testing.expect(t, .None not_in p.states && !p.never && !p.pseudo_only, c.text)
            testing.expect_value(t, p.pseudo, Pseudo_Kind.None)
            testing.expect_value(t, sels[0].specificity, c.spec)
        }
        for &s in sels do free_selector(&s)
        delete(sels)
    }
}

@(test)
interaction_states_terminal_pseudo_elements :: proc(t: ^testing.T) {
    cases := []struct { text: string, pseudo: Pseudo_Kind, spec: [3]int }{
        {"a:hover:focus::before", .Before, {0,2,2}},
        {":active:focus-visible::after", .After, {0,2,1}},
        {"input:focus-within:hover::placeholder", .Placeholder, {0,2,2}},
        {"p:hover:active::first-letter", .FirstLetter, {0,2,2}},
    }
    for c in cases {
        sels := parse_selectors(c.text)
        if testing.expect_value(t, len(sels), 1) {
            p := sels[0].parts[0]
            testing.expect_value(t, p.pseudo, c.pseudo)
            testing.expect(t, p.states != {} && p.state != .None && !p.never && !p.pseudo_only, c.text)
            testing.expect_value(t, sels[0].specificity, c.spec)
        }
        for &s in sels do free_selector(&s)
        delete(sels)
    }
}

@(test)
interaction_states_functional_groups :: proc(t: ^testing.T) {
    sels := parse_selectors(`:is(:hover:active, #id:focus):where(:focus-visible, :focus-within):not(:active, :focus:hover):has(> :hover:focus, + #child:active):has(~ :focus-within)`)
    defer { for &s in sels do free_selector(&s); delete(sels) }
    if !testing.expect_value(t, len(sels), 1) do return
    p := sels[0].parts[0]
    testing.expect(t, !p.never && !p.is_unresolved && !p.pseudo_only && p.states == {} && p.state == .None)
    testing.expect_value(t, sels[0].specificity, ([3]int{2,5,0}))
    if !testing.expect_value(t, len(p.ors), 4) do return
    testing.expect(t, !p.ors[0].or_group_end && p.ors[1].or_group_end && !p.ors[2].or_group_end && p.ors[3].or_group_end)
    testing.expect_value(t, p.ors[0].parts[0].states, (bit_set[Element_State]{.Hover,.Active}))
    testing.expect_value(t, p.ors[2].parts[0].states, (bit_set[Element_State]{.Focus_Visible}))
    testing.expect_value(t, p.ors[3].parts[0].states, (bit_set[Element_State]{.Focus_Within}))
    if !testing.expect_value(t, len(p.nots), 2) do return
    testing.expect_value(t, p.nots[1].parts[0].states, (bit_set[Element_State]{.Focus,.Hover}))
    if !testing.expect_value(t, len(p.has), 3) do return
    testing.expect(t, p.has[0].lead == .Child && p.has[1].lead == .Adjacent && p.has[2].lead == .Sibling)
    testing.expect(t, !p.has[0].group_end && p.has[1].group_end && p.has[2].group_end)
    testing.expect_value(t, p.has[0].sel.parts[0].states, (bit_set[Element_State]{.Hover,.Focus}))
}

@(test)
interaction_states_nth_filters_owned :: proc(t: ^testing.T) {
    rules, keys := parse(`li:nth-child(2n of :hover:focus, #chosen:focus-visible):nth-last-child(1 of :where(:focus-within)):not(:has(> :active)) {color:red}`)
    defer free_rules(&rules)
    defer free_keyframes(&keys)
    free_all(context.temp_allocator)
    trash := make([]u8, 65536, context.temp_allocator)
    for &b in trash do b = 'X'
    if !testing.expect_value(t, len(rules), 1) do return
    s := rules[0].selectors[0]
    testing.expect_value(t, s.specificity, ([3]int{1,4,1}))
    p := s.parts[0]
    if !testing.expect_value(t, len(p.nth), 2) do return
    testing.expect(t, p.nth[0].kind == .Child && p.nth[0].a == 2 && p.nth[0].b == 0)
    testing.expect(t, p.nth[1].kind == .Last_Child && p.nth[1].a == 0 && p.nth[1].b == 1)
    if !testing.expect_value(t, len(p.nth[0].filter), 2) do return
    testing.expect_value(t, p.nth[0].filter[0].parts[0].states, (bit_set[Element_State]{.Hover,.Focus}))
    testing.expect_value(t, p.nth[0].filter[1].parts[0].id, "chosen")
    testing.expect_value(t, p.nth[0].filter[1].parts[0].states, (bit_set[Element_State]{.Focus_Visible}))
    testing.expect_value(t, p.nth[1].filter[0].parts[0].ors[0].parts[0].states, (bit_set[Element_State]{.Focus_Within}))
    testing.expect_value(t, p.nots[0].parts[0].has[0].sel.parts[0].states, (bit_set[Element_State]{.Active}))
}

@(test)
interaction_states_forgiving_validation :: proc(t: ^testing.T) {
    for text in ([]string{":is(:hover, :unknown, 123, ::before)", ":where(:hover, :focus-mystery, ::hover, div::selection)"}) {
        sels := parse_selectors(text)
        if testing.expect_value(t, len(sels), 1) {
            p := sels[0].parts[0]
            if testing.expect_value(t, len(p.ors), 1) {
                testing.expect_value(t, p.ors[0].parts[0].states, (bit_set[Element_State]{.Hover}))
            }
            testing.expect(t, !p.is_unresolved && !p.never, text)
        }
        for &s in sels do free_selector(&s)
        delete(sels)
    }
    for text in ([]string{":focus-mystery", ":hover()", "::hover", "a::before:hover", ":not(:hover, :unknown)", ":has(> :focus, :unknown)", ":nth-child(1 of :active, :unknown)"}) {
        sels := parse_selectors(text)
        testing.expect_value(t, len(sels), 0)
        for &s in sels do free_selector(&s)
        delete(sels)
    }
    for text in ([]string{":is(:unknown)", ":is(::before)", ":where(123, ::hover)"}) {
        sels := parse_selectors(text)
        if testing.expect_value(t, len(sels), 1) {
            testing.expect(t, sels[0].parts[0].never && len(sels[0].parts[0].ors) == 0, text)
        }
        for &s in sels do free_selector(&s)
        delete(sels)
    }
}

@(test)
interaction_states_nesting_maximum_specificity :: proc(t: ^testing.T) {
    cases := []struct { parent, child: string, spec: [3]int, parts: int }{
        {".x:hover, #y:focus", "&:active", {1,2,0}, 1},
        {".x:hover, #y:focus", "& + &", {2,2,0}, 2},
        {".x:hover, #y:focus", ".child", {1,2,0}, 2},
        {"section:hover > .x:focus", ".outer &", {0,4,1}, 2},
        {".x:hover, #y:focus", "&::before", {1,1,1}, 1},
    }
    for c in cases {
        combined := combine_nested_selector(c.parent, c.child)
        sels := parse_selectors(combined)
        if testing.expect_value(t, len(sels), 1) {
            testing.expect_value(t, sels[0].specificity, c.spec)
            if testing.expect_value(t, len(sels[0].parts), c.parts) {
                group := c.child == ".outer &" ? sels[0].parts[1] : sels[0].parts[0]
                testing.expect(t, len(group.ors) > 0 && !group.never && !group.is_unresolved, combined)
                if len(group.ors) > 0 do testing.expect_value(t, group.ors[0].parts[0].state, Element_State.Hover)
            }
        }
        for &s in sels do free_selector(&s)
        delete(sels)
    }
    rules, keys := parse(`.x:hover, #y:focus { &:active { &::before {color:red} } }`)
    defer free_rules(&rules)
    defer free_keyframes(&keys)
    if !testing.expect_value(t, len(rules), 3) do return
    s := rules[2].selectors[0]
    testing.expect_value(t, len(rules[2].selectors), 1)
    testing.expect_value(t, s.specificity, ([3]int{1,2,1}))
    testing.expect_value(t, s.parts[0].pseudo, Pseudo_Kind.Before)
    testing.expect_value(t, s.parts[0].states, (bit_set[Element_State]{.Active}))
    testing.expect_value(t, len(s.parts[0].ors), 2)
}