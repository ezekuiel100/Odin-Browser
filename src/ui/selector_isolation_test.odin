package ui

import "core:strings"
import "core:testing"
import css "../css"
import dom "../dom"

@(test)
selector_negated_interaction_cascade :: proc(t: ^testing.T) {
    c := declaration_order_compute(`.x{color:blue} .x:not(:hover){color:red}`)
    testing.expect_value(t, c.color & 0xffffff, u32(0xff0000))
    testing.expect(t, c.hover.has_color)
    testing.expect_value(t, c.hover.color & 0xffffff, u32(0x0000ff))
    d := declaration_order_compute(`.x{color:blue} .x:hover:not(:hover){color:red}`)
    testing.expect(t, !d.hover.has_color)
    e := declaration_order_compute(`.x:not(:hover){color:red}`)
    testing.expect(t, e.hover.has_color)
    testing.expect_value(t, e.hover.color, DEFAULT_TEXT)
    f := declaration_order_compute(`.x:not(:hover){color:red!important}`, "color:green")
    testing.expect_value(t, f.hover.color & 0xffffff, u32(0x008000))
    g := declaration_order_compute(`.x:not(:not(:hover)){color:red} .x{color:blue}`)
    testing.expect_value(t, g.color & 0xffffff, u32(0x0000ff))
    testing.expect_value(t, g.hover.color & 0xffffff, u32(0xff0000))
    h := declaration_order_compute(`.x:not(:hover){background:red}`)
    testing.expect(t, h.hover.has_bg)
    testing.expect_value(t, h.hover.bg, COLOR_TRANSPARENT)
}

isolation_element :: proc(parent: ^dom.Node, tag: string, class := "") -> ^dom.Node {
    n := dom.make_node(.Element)
    n.tag = strings.clone(tag)
    if class != "" do dom.set_attr(n, strings.clone("class"), strings.clone(class))
    dom.append_child(parent, n)
    return n
}

isolation_sheet :: proc(parent: ^dom.Node, sheet: string) {
    style := isolation_element(parent, "style")
    text := dom.make_node(.Text)
    text.text = strings.clone(sheet)
    dom.append_child(style, text)
}

@(test)
selector_shadow_tree_boundaries :: proc(t: ^testing.T) {
    root := dom.make_node(.Document)
    defer dom.free_tree(root)
    isolation_sheet(root, `.target{width:900px} x-inner:has(.secret){height:900px}`)
    host := isolation_element(root, "x-outer", "outside")
    shadow := isolation_element(host, "#shadow")
    isolation_sheet(shadow, `.target{width:100px} :host{height:10px}
        .outside .target{height:900px} .target:has(.secret){height:800px}`)
    own := isolation_element(shadow, "div", "target")
    slot := isolation_element(shadow, "slot")
    fallback := isolation_element(slot, "div", "target")
    assigned := isolation_element(host, "div", "target")
    nested := isolation_element(shadow, "x-inner", "target")
    inner := isolation_element(nested, "#shadow")
    isolation_sheet(inner, `.target{width:200px} :host{height:20px}`)
    secret := isolation_element(inner, "div", "target secret")
    nested_light := isolation_element(nested, "div", "target")

    rules, keys := css.parse(collect_page_css(root, "https://example.test/"))
    defer css.free_rules(&rules)
    defer css.free_keyframes(&keys)
    styles, _ := compute_styles(root, &rules)
    defer free_styles(styles)
    testing.expect_value(t, styles[own].width, 100)
    testing.expect(t, !styles[own].has_height)
    testing.expect_value(t, styles[fallback].width, 100)
    testing.expect_value(t, styles[assigned].width, 900)
    testing.expect_value(t, styles[nested].width, 100)
    testing.expect_value(t, styles[nested].height, 20)
    testing.expect_value(t, styles[secret].width, 200)
    testing.expect_value(t, styles[nested_light].width, 100)
    testing.expect_value(t, styles[host].height, 10)
}
