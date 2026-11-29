package css

import "core:testing"

@(test)
nth_filter_specificity_and_validation :: proc(t:^testing.T) {
    for selector in ([]string{":nth-child(2n of .x, #y)", ":nth-last-child(-n + 3 of :is(.a,.b))", ":nth-child(1\tof\t.x)"}) {
        testing.expectf(t,supports_selector(selector),"rejected %s",selector)
    }
    for selector in ([]string{":nth-child(2 of)", ":nth-child(2 of .x,)", ":nth-child(2 of :unknown)", ":nth-of-type(2 of .x)"}) {
        testing.expectf(t,!supports_selector(selector),"accepted %s",selector)
    }
    sel,ok:=parse_complex(":nth-child(2n of .x, #y)")
    testing.expect(t,ok)
    defer free_selector(&sel)
    testing.expect_value(t,sel.specificity,([3]int{1,1,0}))
}

@(test)
nth_constraints_own_independent_filters :: proc(t: ^testing.T) {
    rules, keys := parse(`li:nth-child(2n of .x, #y):nth-last-child(-n+3 of :has(> .flag)):first-of-type:only-child {color:red}`)
    defer free_rules(&rules)
    defer free_keyframes(&keys)
    free_all(context.temp_allocator)
    trash := make([]u8, 65536, context.temp_allocator)
    for &b in trash do b = 'X'
    if !testing.expect_value(t, len(rules), 1) do return
    sel := rules[0].selectors[0]
    testing.expect_value(t, sel.specificity, ([3]int{1,5,1}))
    nth := sel.parts[0].nth
    if !testing.expect_value(t, len(nth), 4) do return
    testing.expect(t, nth[0].kind == .Child && nth[0].a == 2 && nth[0].b == 0)
    testing.expect(t, nth[1].kind == .Last_Child && nth[1].a == -1 && nth[1].b == 3)
    testing.expect_value(t, len(nth[0].filter), 2)
    testing.expect_value(t, len(nth[1].filter), 1)
    testing.expect_value(t, nth[0].filter[0].parts[0].classes[0], "x")
    testing.expect_value(t, nth[0].filter[1].parts[0].id, "y")
    testing.expect_value(t, nth[1].filter[0].parts[0].has[0].sel.parts[0].classes[0], "flag")
    testing.expect(t, nth[2].kind == .Of_Type && nth[2].a == 0 && nth[2].b == 1 && len(nth[2].filter) == 0)
    testing.expect(t, nth[3].kind == .Only && len(nth[3].filter) == 0)
}
