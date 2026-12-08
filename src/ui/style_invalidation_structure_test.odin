package ui

// Restyle incremental para mudança ESTRUTURAL, de TEXTO e com `+`/`~` na folha
// (antes os três caíam na cascata completa). Todo caso confere o mapa
// incremental contra uma cascata completa recomputada do zero, nó a nó.

import "core:strings"
import "core:testing"
import "core:mem"
import dom "../dom"
import css "../css"
import html "../html"

expect_dependency_full :: proc(t: ^testing.T, tab: ^Tab, loc := #caller_location) {
    saved := g_selector_interaction
    g_selector_interaction = tab.interaction
    defer g_selector_interaction = saved
    expect_matches_full(t, tab, loc=loc)
    expect_relational_geometry_full(t, tab)
}

@(test)
selector_dependencies_worker_live_mode_bootstrap :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><button id="a">label</button><aside>keep</aside></body></html>`)
    defer dom.free_tree(doc)
    saved := g_selector_interaction
    g_selector_interaction = {}
    defer g_selector_interaction = saved
    // A worker can supply styles without any author interaction selectors.
    tab := Tab{dom=doc,css_text=`button{width:25px}`,style_vw=400,style_vh=300,zoom_applied=g_zoom,style_dark=g_prefers_dark}
    tab.rules,tab.kf = css.parse(tab.css_text)
    tab.rules_ready = true
    tab.styles,tab.page_bg = compute_styles(doc,&tab.rules,400,300,tab.kf[:])
    tab.layout = build_layout(doc,tab.styles,"")
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    testing.expect(t,tab.styles[el(doc,"a")].hover.active)
    restyle_tab(&tab,400,300)
    testing.expect_value(t,tab.restyle_nodes,len(tab.styles))
    testing.expect(t,!tab.styles[el(doc,"a")].hover.active)
    expect_dependency_full(t,&tab)
    tab.interaction.hover = el(doc,"a")
    restyle_tab(&tab,400,300)
    testing.expect_value(t,tab.restyle_nodes,0)
}

@(test)
selector_dependencies_text_and_directionality_reads :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><article id="card"><div dir="auto" id="auto"><b id="text">abc</b><i></i></div><em id="empty"> </em></article><aside><b>keep</b></aside></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc,css_text=`article:has(i:dir(rtl)){width:31px}article:has(em:empty){height:27px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab,400,300)
    for value in ([]string{"אבג","abc","אבג"}) {
        set_text(el(doc,"text").children[0],value)
        set_text(el(doc,"empty").children[0],value=="abc" ? " " : "filled")
        restyle_tab(&tab,400,300)
        testing.expect_value(t,tab.styles[el(doc,"card")].has_width,value!="abc")
        testing.expect_value(t,tab.styles[el(doc,"card")].has_height,value=="abc")
        expect_dependency_full(t,&tab)
    }
}

@(test)
selector_dependencies_shadow_scope_moves :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><x-card id="host"></x-card><aside><b>keep</b></aside></body></html>`)
    defer dom.free_tree(doc)
    host := el(doc,"host")
    shadow,card,flag := new_el("#shadow",""),new_el("article","card"),new_el("i","flag")
    sa(card,"class","card"); sa(flag,"class","on")
    dom.append_child(host,shadow); dom.append_child(shadow,card); dom.append_child(card,flag)
    stamp_shadow_scopes(doc)
    sheet := strings.builder_make(context.temp_allocator)
    strings.write_string(&sheet,`.card:has(.on){width:11px}[data-shadow-scope="`)
    strings.write_string(&sheet,host.attrs["data-shadow-scope"])
    strings.write_string(&sheet,`"] .card:has(.on){width:73px}`)
    tab := Tab{dom=doc,css_text=strings.to_string(sheet)}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab,400,300)
    testing.expect_value(t,tab.styles[card].width,f32(73))
    for parent in ([]^dom.Node{host.parent,shadow,host.parent}) {
        remove_kid(card.parent,card)
        dom.append_child(parent,card)
        restyle_tab(&tab,400,300)
        testing.expect_value(t,tab.styles[card].width,parent==shadow ? f32(73) : f32(11))
        expect_dependency_full(t,&tab)
    }
}

@(test)
selector_dependencies_limit_rechecks_and_keep_clean_resources :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><article class="card" id="card"><i id="flag"></i><span id="label">text</span></article><aside id="far"></aside></body></html>`)
    defer dom.free_tree(doc)
    for _ in 0..<200 {
        card := new_el("article", "")
        sa(card,"class","card")
        dom.append_child(card,new_el("i",""))
        dom.append_child(el(doc,"far"),card)
    }
    tab := Tab{dom=doc,css_text=`.card{--tone:red}.card:has(>.on){--tone:blue;width:80px}.card:not(:has(>.on)){opacity:.75}.card span{color:var(--tone)}aside::before{content:'keep'}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab,400,300)
    stable := tab.styles[el(doc,"far")].before
    for cls in ([]string{"on","","on",""}) {
        sa(el(doc,"flag"),"class",cls)
        restyle_tab(&tab,400,300)
        testing.expect(t,tab.restyle_selector_checks <= 6,"only the edited subject and its reading card need matching")
        testing.expect(t,tab.restyle_nodes < 12)
        testing.expect_value(t,tab.styles[el(doc,"far")].before,stable)
        testing.expect_value(t,tab.styles[el(doc,"label")].color,cls=="on" ? u32(0x0000ff) : u32(0xff0000))
        expect_dependency_full(t,&tab)
    }
    restyle_tab(&tab,400,300)
    testing.expect_value(t,tab.restyle_selector_checks,0)
    testing.expect_value(t,tab.restyle_nodes,0)
}

@(test)
selector_dependencies_interaction_functional_sibling_and_pseudo :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><main id="scope"><button id="a"></button><button id="b"></button><span id="label">text</span></main><aside id="far"><i>keep</i></aside></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc,css_text=`main{--tone:red}main:focus-within{--tone:blue}span{color:var(--tone)}button{width:10px}button:focus{width:40px}button:hover:active{height:25px}button:not(:focus-visible)::before{content:'pointer'}main:has(>:focus-visible){opacity:.5}:is(button:hover,button:focus)+button{background:blue}button:nth-child(1 of :is(:hover,:focus)){margin-left:3px}aside::before{content:'keep'}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab,400,300)
    a,b := el(doc,"a"),el(doc,"b")
    stable := tab.styles[el(doc,"far")].before
    states := []Selector_Interaction{
        {live=true,hover=a}, {live=true,hover=a,active=a,focus=a},
        {live=true,hover=b,focus=a,focus_visible=true},
        {live=true,focus=b,focus_visible=true}, {live=true,focus=b}, {live=true},
    }
    for state in states {
        tab.interaction = state
        restyle_tab(&tab,400,300)
        testing.expect(t,tab.restyle_nodes < len(tab.styles))
        testing.expect_value(t,tab.styles[el(doc,"far")].before,stable)
        testing.expect_value(t,tab.styles[a].width,state.focus==a ? f32(40) : f32(10))
        expect_dependency_full(t,&tab)
    }
    restyle_tab(&tab,400,300)
    testing.expect_value(t,tab.restyle_selector_checks,0)
}

@(test)
selector_dependencies_short_circuit_refresh_and_removed_witness :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><article id="card"><i id="first" class="on"></i><i id="second"></i></article><aside><b>keep</b></aside></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc,css_text=`article:has(.on){width:71px}article:not(:has(.on)){width:19px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab,400,300)
    // The second candidate was not read while the first one satisfied :has.
    sa(el(doc,"second"),"class","on")
    restyle_tab(&tab,400,300)
    testing.expect(t,tab.restyle_selector_checks <= 2)
    expect_dependency_full(t,&tab)
    first := el(doc,"first")
    remove_kid(first.parent,first)
    dom.free_tree(first)
    restyle_tab(&tab,400,300)
    testing.expect_value(t,tab.styles[el(doc,"card")].width,f32(71))
    expect_dependency_full(t,&tab)
    sa(el(doc,"second"),"class","")
    restyle_tab(&tab,400,300)
    testing.expect_value(t,tab.styles[el(doc,"card")].width,f32(19))
    expect_dependency_full(t,&tab)
}

@(test)
selector_dependencies_focused_subtree_moves_and_detaches :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><article id="left"><button id="focus"></button></article><article id="right"><i></i></article><aside><b>keep</b></aside></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc,css_text=`article:focus-within{opacity:.5}article:has(:hover:focus){width:60px}button:focus{height:20px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab,400,300)
    focus,left,right := el(doc,"focus"),el(doc,"left"),el(doc,"right")
    tab.interaction.focus,tab.interaction.hover = focus,focus
    restyle_tab(&tab,400,300)
    expect_dependency_full(t,&tab)
    remove_kid(left,focus)
    dom.append_child(right,focus)
    restyle_tab(&tab,400,300)
    testing.expect_value(t,tab.styles[left].opacity,f32(1))
    testing.expect_value(t,tab.styles[right].opacity,f32(.5))
    expect_dependency_full(t,&tab)
    remove_kid(right,focus)
    dom.free_tree(focus)
    restyle_tab(&tab,400,300)
    testing.expect_value(t,tab.interaction.focus,cast(^dom.Node)nil)
    testing.expect_value(t,tab.styles[right].opacity,f32(1))
    expect_dependency_full(t,&tab)
}

@(test)
selector_dependencies_memory_budget_fallback_and_rule_reset :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><article id="card"><i id="flag"></i></article><aside><b>keep</b></aside></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc,css_text=`article:has(.on){width:70px}article:has(:hover){height:30px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab,400,300)
    // Exercise the same overflow path with a deliberately tiny graph budget.
    tab.relational_ready = false
    selector_dependencies_update(&tab,1)
    tab.relational_ready = true
    testing.expect(t,tab.selector_dependencies.fallback)
    testing.expect_value(t,tab.selector_dependencies.edges,0)
    for cls in ([]string{"on",""}) {
        sa(el(doc,"flag"),"class",cls)
        tab.interaction.hover = cls=="on" ? el(doc,"flag") : nil
        restyle_tab(&tab,400,300)
        expect_dependency_full(t,&tab)
    }
    tab_drop_rules(&tab)
    testing.expect(t,!tab.selector_dependencies.fallback && tab.selector_dependencies.reads==nil)
    tab.css_text = `button:focus{width:80px}`
    restyle_tab(&tab,400,300)
    testing.expect(t,!tab.selector_dependencies.fallback)
}

@(test)
selector_dependencies_ignore_unreferenced_interaction :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><button id="a"></button><button id="b"></button></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc,css_text=`button{width:20px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab,400,300)
    layout := tab.layout
    tab.interaction.hover,tab.interaction.focus = el(doc,"a"),el(doc,"b")
    restyle_tab(&tab,400,300)
    testing.expect_value(t,tab.restyle_nodes,0)
    testing.expect_value(t,tab.restyle_selector_checks,0)
    testing.expect_value(t,tab.layout,layout)
    expect_dependency_full(t,&tab)
}

@(private="file")
expect_matches_full :: proc(t: ^testing.T, tab: ^Tab, vw: f32 = 400, vh: f32 = 300, loc := #caller_location) {
    ref, _ := compute_styles(tab.dom, &tab.rules, vw, vh, tab.kf[:])
    defer { free_styles(ref); svg_css_bind(tab.styles) }
    testing.expectf(t, len(tab.styles) == len(ref), "mapa incremental com %d entradas, cascata completa com %d", len(tab.styles), len(ref), loc = loc)
    for n, r in ref {
        g, ok := tab.styles[n]
        if !testing.expectf(t, ok, "nó <%s> sem estilo no mapa incremental", n.tag, loc = loc) do continue
        rr := r
        p := deep_diff(&g, &rr, type_info_of(Computed), "")
        testing.expectf(t, p == "", "nó <%s id=%q> diverge da cascata completa no campo %s", n.tag, n.attrs["id"] if n.kind == .Element else "", p, loc = loc)
    }
}

@(private="file")
el :: proc(doc: ^dom.Node, id: string) -> ^dom.Node {
    walk :: proc(n: ^dom.Node, id: string) -> ^dom.Node {
        if n.kind == .Element {
            if v, ok := n.attrs["id"]; ok && v == id do return n
        }
        for c in n.children do if r := walk(c, id); r != nil do return r
        return nil
    }
    return walk(doc, id)
}

// O DOM é DONO das strings (free_tree/set_attr as liberam): tudo clonado.
@(private="file")
new_el :: proc(tag, id: string) -> ^dom.Node {
    n := dom.make_node(.Element)
    n.tag = strings.clone(tag)
    dom.set_attr(n, strings.clone("id"), strings.clone(id))
    return n
}

@(private="file")
sa :: proc(n: ^dom.Node, k, v: string) { dom.set_attr(n, strings.clone(k), strings.clone(v)) }

@(private="file")
set_text :: proc(n: ^dom.Node, s: string) {
    if n.text != "" do delete(n.text)
    n.text = strings.clone(s)
}

@(private="file")
insert_first :: proc(parent, child: ^dom.Node) {
    child.parent = parent
    dom.kids_insert(parent, 0, child)
}

@(private="file")
remove_kid :: proc(parent, child: ^dom.Node) {
    for c, i in parent.children do if c == child { dom.kids_remove_at(parent, i); break }
}

// Inserir no INÍCIO da lista: `:first-child` muda de dono e o novo nó herda do pai.
@(test)
incremental_structure_insert_nth :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><ul id="u" style="color:#00ff00"><li id="a"></li><li id="b"></li></ul><section id="far"><p>longe</p></section></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom = doc, css_text = `li:first-child{width:7px} li:nth-child(2){height:5px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    ul := el(doc, "u")
    x := new_el("li", "x")
    insert_first(ul, x)
    restyle_tab(&tab, 400, 300)
    testing.expect(t, tab.restyle_nodes < len(tab.styles)) // a <section> ficou de fora
    testing.expect(t, tab.restyle_layout)
    testing.expect_value(t, tab.styles[x].width, f32(7))
    testing.expect(t, !tab.styles[el(doc, "a")].has_width)
    testing.expect_value(t, tab.styles[el(doc, "a")].height, f32(5))
    testing.expect_value(t, tab.styles[x].color, u32(0x00ff00))
    expect_matches_full(t, &tab)
}

// Remover: a entrada do nó morto sai do mapa (e é liberada).
@(test)
incremental_structure_remove_prunes :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><div id="d"><span id="s1"><b>x</b></span><span id="s2"></span></div><p>fica</p></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom = doc, css_text = `span{width:3px} span:last-child{height:9px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    before := len(tab.styles)
    s2 := el(doc, "s2")
    remove_kid(el(doc, "d"), s2)
    dom.free_tree(s2)
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, len(tab.styles), before - 1)
    testing.expect(t, tab.restyle_nodes < len(tab.styles))
    testing.expect_value(t, tab.styles[el(doc, "s1")].height, f32(9)) // virou o último
    expect_matches_full(t, &tab)
}

// `+`/`~` na folha: a mudança de classe chega aos irmãos SEGUINTES.
@(test)
incremental_sibling_combinator :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><main><div id="a"></div><section id="b"><i id="c"></i></section><aside id="d"></aside></main><footer id="f"><b>longe</b></footer></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom = doc, css_text = `.on + section{color:#ff0000} .on ~ aside{width:4px} .on + section i{height:2px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    sa(el(doc, "a"), "class", "on")
    restyle_tab(&tab, 400, 300)
    testing.expect(t, tab.restyle_nodes < len(tab.styles)) // o <footer> ficou de fora
    testing.expect_value(t, tab.styles[el(doc, "b")].color, u32(0xff0000))
    testing.expect_value(t, tab.styles[el(doc, "d")].width, f32(4))
    testing.expect_value(t, tab.styles[el(doc, "c")].height, f32(2))
    expect_matches_full(t, &tab)
    sa(el(doc, "a"), "class", "")
    restyle_tab(&tab, 400, 300)
    testing.expect(t, !tab.styles[el(doc, "d")].has_width)
    expect_matches_full(t, &tab)
}

// Texto: estilo igual, mas as caixas têm de ser refeitas. Com `:empty`, o
// texto novo vira o match do PAI (e, com `+`, do irmão do pai).
@(test)
incremental_text_and_empty :: proc(t: ^testing.T) {
    // com `:empty` + `+` a região de uma mudança de texto é o AVÔ do texto:
    // o <main> limita essa região, e o <footer> tem de ficar de fora
    doc := html.parse(`<html><body><main><div id="e"></div><p id="n"></p><div id="t">a</div></main><footer><b>longe</b></footer></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom = doc, css_text = `div:empty{width:6px} div:empty + p{height:8px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.styles[el(doc, "e")].width, f32(6))
    testing.expect_value(t, tab.styles[el(doc, "n")].height, f32(8))
    // texto num nó que já existia: só relayout
    set_text(el(doc, "t").children[0], "outro texto")
    restyle_tab(&tab, 400, 300)
    testing.expect(t, tab.restyle_layout)
    testing.expect(t, tab.restyle_nodes < len(tab.styles))
    expect_matches_full(t, &tab)
    // texto NOVO dentro do vazio: `:empty` deixa de casar no pai e no irmão
    txt := dom.make_node(.Text)
    set_text(txt, "cheio")
    dom.append_child(el(doc, "e"), txt)
    restyle_tab(&tab, 400, 300)
    testing.expect(t, !tab.styles[el(doc, "e")].has_width)
    testing.expect(t, !tab.styles[el(doc, "n")].has_height)
    testing.expect(t, tab.restyle_nodes < len(tab.styles))
    expect_matches_full(t, &tab)
}

// dir=auto: a direção vem do TEXTO, então mudar texto lá dentro vira a
// direção da subárvore inteira — inclusive de quem não foi tocado.
@(test)
incremental_dir_auto_text :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><div id="r" dir="auto"><p id="p">abc</p><span id="s"></span></div></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom = doc, css_text = `span{width:1px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.styles[el(doc, "s")].direction, Directionality.Ltr)
    set_text(el(doc, "p").children[0], "אבג") // hebraico: forte RTL
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.styles[el(doc, "s")].direction, Directionality.Rtl)
    expect_matches_full(t, &tab)
}

// :has() e counters continuam na cascata completa (o alcance deles não cabe
// numa subárvore) — e o resultado continua certo.
@(test)
incremental_has_and_counters_stay_full :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><div id="d"></div><ol id="o"><li id="l1"></li></ol></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom = doc, css_text = `body:has(.x){width:300px} ol{counter-reset:k} li::before{content:counter(k)}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    dom.append_child(el(doc, "o"), new_el("li", "l2"))
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.restyle_nodes, len(tab.styles))
    expect_matches_full(t, &tab)
    sa(el(doc, "d"), "class", "x")
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.restyle_nodes, len(tab.styles))
    body := dom.find_first(doc, "body")
    testing.expect_value(t, tab.styles[body].width, f32(300))
    expect_matches_full(t, &tab)
}

// The test runner rolls back each test's allocator. Global map headers must
// not retain buckets allocated by a previous test after that rollback.
@(private="file")
Container_Test_Inputs :: struct {
    widths, used, heights, heights_used: map[^dom.Node]f32,
    dirty: bool,
}

@(private="file")
container_test_inputs_begin :: proc() -> Container_Test_Inputs {
    saved := Container_Test_Inputs{g_container_w, g_container_used, g_container_h, g_container_h_used, g_container_dirty}
    g_container_w = nil
    g_container_used = nil
    g_container_h = nil; g_container_h_used = nil
    g_container_dirty = false
    return saved
}

@(private="file")
container_test_inputs_end :: proc(saved: Container_Test_Inputs) {
    delete(g_container_w)
    delete(g_container_used)
    delete(g_container_h); delete(g_container_h_used)
    g_container_h, g_container_h_used = saved.heights, saved.heights_used
    g_container_w, g_container_used, g_container_dirty = saved.widths, saved.used, saved.dirty
}

@(test)
container_invalidation_tracks_measured_inputs :: proc(t: ^testing.T) {
    saved_inputs := container_test_inputs_begin()
    defer container_test_inputs_end(saved_inputs)
    doc := html.parse(`<html><body><main id="c"><div id="target">text</div></main><section id="clean"><span>keep</span></section></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc, css_text=`main{container-type:inline-size;width:200px} div{width:20px} .paint{background:red;opacity:.5} @container(min-width:250px){div{width:80px}}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    c, target := el(doc, "c"), el(doc, "target")
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.styles[target].width, f32(20)) // no measurement: query is unknown
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.restyle_nodes, 0)
    container_w_record(c, 200)
    g_container_dirty = false // the UI consumes this flag before restyling
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.restyle_nodes, len(tab.styles))
    testing.expect_value(t, tab.styles[target].width, f32(20))
    expect_matches_full(t, &tab)
    root := tab.layout
    sa(target, "class", "paint")
    restyle_tab(&tab, 400, 300)
    testing.expect(t, tab.restyle_nodes < len(tab.styles))
    testing.expect(t, !tab.restyle_layout)
    testing.expect_value(t, tab.layout, root)
    expect_matches_full(t, &tab)
    // First measurement, subsequent threshold crossings and removal of the
    // measurement must all invalidate without any DOM mutation.
    container_w_record(c, 300)
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.restyle_nodes, len(tab.styles))
    testing.expect_value(t, tab.styles[target].width, f32(80))
    expect_matches_full(t, &tab)
    container_w_clear()
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.restyle_nodes, len(tab.styles))
    expect_matches_full(t, &tab)
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.restyle_nodes, 0)
    // Another document's measurements do not belong to this tab's snapshot.
    other_doc := dom.make_node(.Element)
    defer dom.free_tree(other_doc)
    container_w_record(other_doc, 42)
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.restyle_nodes, 0)
    // Viewport/font/zoom invalidations retain the full path.
    tab.zoom_applied = -1
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.restyle_nodes, len(tab.styles))
}

@(test)
container_invalidation_named_and_structural_changes :: proc(t: ^testing.T) {
    saved_inputs := container_test_inputs_begin()
    defer container_test_inputs_end(saved_inputs)
    doc := html.parse(`<html><body><main id="outer"><section id="inner"><div id="target">text</div></section></main><aside>clean</aside></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc, css_text=`main{container-type:inline-size;container-name:outer} section{container-type:inline-size;container-name:inner} .rename{container-name:outer} .off{container-type:normal} div{width:10px;height:10px} @container outer (min-width:300px){div{width:80px}} @container inner (min-width:150px){div{height:50px}}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    outer, inner, target := el(doc, "outer"), el(doc, "inner"), el(doc, "target")
    container_w_record(outer, 400)
    container_w_record(inner, 100)
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.styles[target].width, f32(80))
    testing.expect_value(t, tab.styles[target].height, f32(10))
    sa(inner, "class", "rename")
    restyle_tab(&tab, 400, 300)
    testing.expect(t, tab.restyle_nodes < len(tab.styles))
    testing.expect_value(t, tab.styles[target].width, f32(10))
    expect_matches_full(t, &tab)
    sa(inner, "class", "off")
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.styles[target].width, f32(80))
    expect_matches_full(t, &tab)
    set_text(target.children[0], "new text")
    restyle_tab(&tab, 400, 300)
    testing.expect(t, tab.restyle_layout && tab.restyle_nodes < len(tab.styles))
    expect_matches_full(t, &tab)
    added := new_el("div", "added")
    dom.append_child(inner, added)
    restyle_tab(&tab, 400, 300)
    testing.expect(t, tab.restyle_layout && tab.restyle_nodes < len(tab.styles))
    testing.expect_value(t, tab.styles[added].width, f32(80))
    expect_matches_full(t, &tab)
    remove_kid(inner, added)
    restyle_tab(&tab, 400, 300)
    dom.free_tree(added)
    expect_matches_full(t, &tab)
}

@(test)
container_invalidation_after_sibling_layout_change :: proc(t: ^testing.T) {
    saved_inputs := container_test_inputs_begin()
    defer container_test_inputs_end(saved_inputs)
    doc := html.parse(`<html><body><main><aside id="side"></aside><section id="c"><div id="target"></div></section></main><footer>keep</footer></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc, css_text=`main{display:flex;width:400px} aside{width:100px;flex-shrink:0} section{flex:1;container-type:inline-size} .wide{width:300px} div{width:10px} @container(min-width:200px){div{width:80px}}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    ensure_tab_geometry(tab.layout, 400, 300)
    restyle_tab(&tab, 400, 300)
    ensure_tab_geometry(tab.layout, 400, 300)
    c, target := el(doc, "c"), el(doc, "target")
    testing.expect_value(t, g_container_w[c], f32(300))
    testing.expect_value(t, tab.styles[target].width, f32(80))
    sa(el(doc, "side"), "class", "wide")
    restyle_tab(&tab, 400, 300)
    testing.expect(t, tab.restyle_nodes < len(tab.styles))
    ensure_tab_geometry(tab.layout, 400, 300)
    testing.expect_value(t, g_container_w[c], f32(100))
    // The container's own branch had no mutation; the measurement pass must
    // still force a full cascade and update its descendants.
    g_container_dirty = false
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.restyle_nodes, len(tab.styles))
    testing.expect_value(t, tab.styles[target].width, f32(10))
    expect_matches_full(t, &tab)
}

@(test)
container_invalidation_height_and_subpixel_changes :: proc(t: ^testing.T) {
    saved := container_test_inputs_begin()
    defer container_test_inputs_end(saved)
    doc := html.parse(`<html><body><section id="c"><div id="target"></div></section><aside>keep</aside></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc,css_text=`section{container-type:size;width:300px;height:100px} .inline{container-type:inline-size} div{width:10px;height:20px}
        @container(height > 150px){div{height:90px}} @container(width > 300px){div{width:80px}}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    c,target := el(doc,"c"),el(doc,"target")
    restyle_tab(&tab,800,600)
    container_size_record(c,300,100)
    restyle_tab(&tab,800,600)
    testing.expect_value(t,tab.styles[target].height,20)
    container_size_record(c,300,200)
    restyle_tab(&tab,800,600)
    testing.expect_value(t,tab.restyle_nodes,len(tab.styles))
    testing.expect_value(t,tab.styles[target].height,90)
    container_size_record(c,300.1,200)
    restyle_tab(&tab,800,600)
    testing.expect_value(t,tab.styles[target].width,80)
    restyle_tab(&tab,800,600)
    testing.expect_value(t,tab.restyle_nodes,0)
    sa(c,"class","inline")
    restyle_tab(&tab,800,600)
    testing.expect_value(t,tab.styles[target].height,20)
    container_size_record(c,300.1,250)
    restyle_tab(&tab,800,600)
    testing.expect_value(t,tab.restyle_nodes,0)
}

@(private="file")
expect_relational_geometry_full :: proc(t: ^testing.T, tab: ^Tab) {
    ref, _ := compute_styles(tab.dom, &tab.rules, 400, 300, tab.kf[:])
    layout := build_layout(tab.dom, ref, tab.url)
    defer { free_layout(layout); free_styles(ref); svg_css_bind(tab.styles) }
    ensure_tab_geometry(tab.layout, 400, 300)
    ensure_tab_geometry(layout, 400, 300)
    a := make(map[^dom.Node]^Box, context.temp_allocator)
    b := make(map[^dom.Node]^Box, context.temp_allocator)
    test_style_box_index(tab.layout, &a)
    test_style_box_index(layout, &b)
    testing.expect_value(t, len(a), len(b))
    for n, box in a {
        r, found := b[n]
        if !testing.expect(t, found) do continue
        testing.expect_value(t, box.x, r.x)
        testing.expect_value(t, box.y, r.y)
        testing.expect_value(t, box.w, r.w)
        testing.expect_value(t, box.h, r.h)
    }
}

@(test)
relational_invalidation_descendant_groups_and_inheritance :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><article id="card" class="card"><div id="trigger"><i></i></div><span id="label">text</span><b class="ready"></b></article><section id="far"><span>keep</span></section></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc, css_text=`.card{width:60px;--tone:red} .card:has(.on,.alt):has(.ready){width:180px;--tone:blue} .card:not(:has(.on,.alt)){opacity:.75} .card span{color:var(--tone)} section::before{content:'owned'}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    stable := tab.styles[el(doc, "far")].before
    cls_cases := [?]string{"on", "alt", "", "on", ""}
    for cls in cls_cases {
        sa(el(doc, "trigger"), "class", cls)
        restyle_tab(&tab, 400, 300)
        testing.expect(t, tab.restyle_nodes < len(tab.styles))
        testing.expect_value(t, tab.styles[el(doc, "far")].before, stable)
        testing.expect_value(t, tab.styles[el(doc, "card")].width, cls == "" ? f32(60) : f32(180))
        testing.expect_value(t, tab.styles[el(doc, "card")].opacity, cls == "" ? f32(.75) : f32(1))
        testing.expect_value(t, tab.styles[el(doc, "label")].color, cls == "" ? u32(0xff0000) : u32(0x0000ff))
        expect_matches_full(t, &tab)
        expect_relational_geometry_full(t, &tab)
    }
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.restyle_nodes, 0)
}

@(test)
relational_invalidation_reaches_siblings_and_nested_functions :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><aside id="anchor" class="anchor"><span id="inside"></span></aside><div class="panel" id="panel"><i class="label" id="label"></i></div><section id="trigger" class="trigger"><b id="flag"></b></section><footer id="far">keep</footer></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc, css_text=`.anchor:has(+ .panel .on){width:31px} .anchor:has(~ .trigger .on){--tone:blue} .anchor span{color:var(--tone,red)} :is(.anchor:has(.on),.unused) + .panel{width:101px} .panel:not(:has(.on)){height:42px} .panel .label{width:12px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    id_cases := [?]string{"label", "flag", "inside"}
    for id in id_cases {
        cls_cases := [?]string{"on", ""}
        for cls in cls_cases {
            sa(el(doc, id), "class", id == "label" ? (cls == "" ? "label" : "label on") : cls)
            restyle_tab(&tab, 400, 300)
            testing.expect(t, tab.restyle_nodes < len(tab.styles))
            expect_matches_full(t, &tab)
            expect_relational_geometry_full(t, &tab)
        }
    }
}

@(test)
relational_invalidation_structure_text_moves_and_freed_subjects :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><main><article id="left" class="card"><i id="moving" class="on">x</i></article><article id="right" class="card"><b id="empty"></b></article></main><aside id="far"><span>keep</span></aside></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc, css_text=`.card:has(>.on){width:80px} .card:not(:has(>.on)){width:20px} .card:has(:empty){height:31px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    left, right, moving := el(doc, "left"), el(doc, "right"), el(doc, "moving")
    text := dom.make_node(.Text)
    text.text = strings.clone("filled")
    dom.append_child(el(doc, "empty"), text)
    restyle_tab(&tab, 400, 300)
    testing.expect(t, tab.restyle_nodes < len(tab.styles))
    expect_matches_full(t, &tab)
    set_text(text, " ")
    restyle_tab(&tab, 400, 300)
    expect_matches_full(t, &tab)
    remove_kid(left, moving)
    dom.append_child(right, moving)
    restyle_tab(&tab, 400, 300)
    testing.expect(t, tab.restyle_nodes < len(tab.styles))
    testing.expect_value(t, tab.styles[left].width, f32(20))
    testing.expect_value(t, tab.styles[right].width, f32(80))
    expect_matches_full(t, &tab)
    expect_relational_geometry_full(t, &tab)
    // Free a matched subject before planning. Its cached pointer is a key only.
    remove_kid(right.parent, right)
    dom.free_tree(right)
    restyle_tab(&tab, 400, 300)
    testing.expect(t, tab.restyle_nodes < len(tab.styles))
    expect_matches_full(t, &tab)
}

@(test)
relational_invalidation_nth_filter_and_sheet_replacement :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><ul><li id="a"><i id="flag"></i></li><li id="b"><b class="on"></b></li><li id="c"><em class="on"></em></li></ul><aside>keep</aside></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc, css_text=`li:nth-child(2 of :has(.on)){width:77px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    cls_cases := [?]string{"on", ""}
    for cls in cls_cases {
        sa(el(doc, "flag"), "class", cls)
        restyle_tab(&tab, 400, 300)
        testing.expect(t, tab.restyle_nodes < len(tab.styles))
        expect_matches_full(t, &tab)
    }
    tab_drop_rules(&tab)
    testing.expect(t, !tab.relational_ready && tab.relational_matches == nil && len(tab.relational_selectors) == 0)
    tab.css_text = `li:has(.on){height:20px}`
    restyle_tab(&tab, 400, 300)
    expect_matches_full(t, &tab)
    // A tab transferred from a worker has no membership snapshot yet.
    tab.relational_ready = false
    sa(el(doc, "flag"), "class", "on")
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.restyle_nodes, len(tab.styles))
    expect_matches_full(t, &tab)
}

@(test)
selector_structural_conjunction_invalidation :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><ul><li id="a" class="x"><i id="flag"></i></li><li id="b" class="x y"><b class="on"></b></li><li id="c" class="x y"><em class="on"></em></li></ul><aside>keep</aside></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc, css_text=`li:nth-child(n):nth-child(2 of .y){width:77px} li:nth-child(n):nth-child(2 of :has(.on)){height:23px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    a, b, c := el(doc, "a"), el(doc, "b"), el(doc, "c")
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.styles[c].width, f32(77))
    testing.expect_value(t, tab.styles[c].height, f32(23))
    testing.expect(t, !tab.styles[b].has_width && !tab.styles[b].has_height)
    expect_reused_layout_full(t, &tab)
    for cls in ([]string{"x y", "x"}) {
        sa(a, "class", cls)
        restyle_tab(&tab, 400, 300)
        expected := cls == "x y" ? b : c
        other := expected == b ? c : b
        testing.expect_value(t, tab.styles[expected].width, f32(77))
        testing.expect(t, !tab.styles[other].has_width)
        testing.expect(t, tab.restyle_nodes < len(tab.styles))
        expect_matches_full(t, &tab)
        expect_reused_layout_full(t, &tab)
    }
    // The relational dependency exists only in the second structural filter.
    for cls in ([]string{"on", ""}) {
        sa(el(doc, "flag"), "class", cls)
        restyle_tab(&tab, 400, 300)
        expected := cls == "on" ? b : c
        other := expected == b ? c : b
        testing.expect_value(t, tab.styles[expected].height, f32(23))
        testing.expect(t, !tab.styles[other].has_height)
        testing.expect(t, tab.restyle_nodes < len(tab.styles))
        expect_matches_full(t, &tab)
        expect_reused_layout_full(t, &tab)
    }
    ul := a.parent
    remove_kid(ul, c)
    insert_first(ul, c)
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.styles[b].width, f32(77))
    testing.expect_value(t, tab.styles[b].height, f32(23))
    testing.expect(t, !tab.styles[c].has_width && !tab.styles[c].has_height)
    expect_matches_full(t, &tab)
    expect_reused_layout_full(t, &tab)
    remove_kid(ul, c)
    dom.free_tree(c)
    restyle_tab(&tab, 400, 300)
    testing.expect(t, !tab.styles[b].has_width && !tab.styles[b].has_height)
    testing.expect(t, c not_in tab.styles)
    expect_matches_full(t, &tab)
    expect_reused_layout_full(t, &tab)
}

@(test)
cascade_components_incremental_owned_inheritance :: proc(t: ^testing.T) {
    doc:=html.parse(`<html><body><main id="parent"><div id="child"></div></main><aside>keep</aside></body></html>`)
    defer dom.free_tree(doc)
    tab:=Tab{dom=doc,css_text=`main{font-size:10px;width:100px;animation-duration:2s;grid-column:2 / span 2}
        main.wide{font-size:20px;width:150px;animation-duration:4s;grid-column:3 / span 4}
        div{width:inherit;font:inherit;grid-column:inherit;animation-duration:inherit;animation-name:fade}
        @layer a,b;@layer a{div{padding:3px}}@layer b{div{padding:8px;padding-left:revert-layer}}
        @keyframes fade{from{opacity:0}to{opacity:1}}`}
    defer { free_layout(tab.layout);free_styles(tab.styles);tab_drop_rules(&tab);js_style_source_clear() }
    restyle_tab(&tab,400,300)
    parent,child:=el(doc,"parent"),el(doc,"child")
    for cls in ([]string{"wide","","wide",""}) {
        sa(parent,"class",cls)
        restyle_tab(&tab,400,300)
        wide:=cls=="wide"
        c:=tab.styles[child]
        testing.expect(t,c.width==(wide ? 150 : 100) && c.font_size==(wide ? 20 : 10))
        testing.expect(t,c.anim.active && c.anim.dur==(wide ? 4 : 2))
        testing.expect(t,c.grid_col_start==(wide ? 3 : 2) && c.grid_col_span==(wide ? 4 : 2))
        testing.expect_value(t,c.padding,([4]f32{8,8,8,3}))
        testing.expect(t,tab.restyle_nodes<len(tab.styles))
        expect_matches_full(t,&tab)
        expect_reused_layout_full(t,&tab)
    }
}

@(private="file")
expect_reused_box_tree :: proc(t: ^testing.T, a, b: ^Box) {
    if !testing.expect(t, (a == nil) == (b == nil)) || a == nil do return
    testing.expect_value(t, a.node, b.node)
    testing.expect_value(t, a.kind, b.kind)
    testing.expect_value(t, a.is_inline, b.is_inline)
    testing.expect_value(t, a.is_flex, b.is_flex)
    testing.expect_value(t, a.is_grid, b.is_grid)
    testing.expect_value(t, a.stacking_item, b.stacking_item)
    testing.expect_value(t, a.x, b.x); testing.expect_value(t, a.y, b.y)
    testing.expect_value(t, a.w, b.w); testing.expect_value(t, a.h, b.h)
    testing.expect_value(t, a.content_w, b.content_w)
    if testing.expect_value(t, len(a.children), len(b.children)) {
        for child, i in a.children do expect_reused_box_tree(t, child, b.children[i])
    }
    if testing.expect_value(t, len(a.inlines), len(b.inlines)) {
        for item, i in a.inlines {
            ref := b.inlines[i]
            testing.expect_value(t, item.kind, ref.kind)
            testing.expect_value(t, item.text, ref.text)
            testing.expect_value(t, item.x, ref.x); testing.expect_value(t, item.y, ref.y)
            testing.expect_value(t, item.w, ref.w); testing.expect_value(t, item.h, ref.h)
            expect_reused_box_tree(t, item.box, ref.box)
        }
    }
}

@(private="file")
expect_reused_layout_full :: proc(t: ^testing.T, tab: ^Tab) {
    styles, _ := compute_styles(tab.dom, &tab.rules, 400, 300, tab.kf[:])
    layout := build_layout(tab.dom, styles, tab.url)
    defer { free_layout(layout); free_styles(styles); svg_css_bind(tab.styles) }
    ensure_tab_geometry(tab.layout, 400, 300)
    ensure_tab_geometry(layout, 400, 300)
    expect_reused_box_tree(t, tab.layout, layout)
}

@(test)
layout_reuse_preserves_owned_boxes_animation_and_scroll :: proc(t: ^testing.T) {
    // The default runner only logs bad frees. Assert them with a local tracker
    // so a double-free caused by sharing old/new trees actually fails this test.
    tracker: mem.Tracking_Allocator
    mem.tracking_allocator_init(&tracker, context.allocator)
    defer mem.tracking_allocator_destroy(&tracker)
    context.allocator = mem.tracking_allocator(&tracker)
    defer testing.expect_value(t, len(tracker.bad_free_array), 0)
    doc := html.parse(`<html><body><div id="target">changed</div><section id="clean"><b>keep</b><span>more</span></section></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc, css_text=`div{width:80px} .wide{width:140px} section{overflow:auto;height:20px;animation:fade 1s linear infinite} section::before{content:'owned'} @keyframes fade{from{opacity:0}to{opacity:1}}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    ensure_tab_geometry(tab.layout, 400, 300)
    index := make(map[^dom.Node]^Box, context.temp_allocator)
    test_style_box_index(tab.layout, &index)
    clean := index[el(doc, "clean")]
    clean.scroll_y = 10
    clean.animations[0].elapsed = .4
    append(&clean.animations[0].pending, Animation_Event{"animationstart", 0})
    sa(el(doc, "target"), "class", "wide")
    restyle_tab(&tab, 400, 300)
    clear(&index)
    test_style_box_index(tab.layout, &index)
    testing.expect_value(t, index[el(doc, "clean")], clean)
    testing.expect(t, tab.restyle_reused_boxes > 0)
    testing.expect_value(t, clean.scroll_y, f32(10))
    testing.expect_value(t, clean.animations[0].elapsed, f32(.4))
    testing.expect_value(t, len(clean.animations[0].pending), 1)
    expect_reused_layout_full(t, &tab)
    set_text(el(doc, "target").children[0], "new text")
    restyle_tab(&tab, 400, 300)
    expect_reused_layout_full(t, &tab)
    // Global invalidation must not keep font/viewport-dependent boxes.
    tab.zoom_applied = -1
    restyle_tab(&tab, 400, 300)
    testing.expect_value(t, tab.restyle_reused_boxes, 0)
}

@(test)
layout_reuse_reflows_clean_flex_sibling_at_new_width :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><main><aside id="target"></aside><section id="clean">one two three four five six seven eight nine ten</section></main><footer>keep</footer></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc, css_text=`main{display:flex;width:300px} aside{width:80px;flex-shrink:0} .wide{width:190px} section{flex:1;min-width:0}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    ensure_tab_geometry(tab.layout, 400, 300)
    index := make(map[^dom.Node]^Box, context.temp_allocator)
    test_style_box_index(tab.layout, &index)
    clean := index[el(doc, "clean")]
    classes := [?]string{"wide", "", "wide", ""}
    for cls in classes {
        sa(el(doc, "target"), "class", cls)
        restyle_tab(&tab, 400, 300)
        clear(&index)
        test_style_box_index(tab.layout, &index)
        testing.expect_value(t, index[el(doc, "clean")], clean)
        expect_reused_layout_full(t, &tab)
    }
}

@(test)
layout_reuse_inline_context_changes_and_removed_nodes :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><main><span id="target">trigger</span><span style="opacity:.5"><b id="atom">inline box</b><i id="abs">positioned</i></span></main><section id="far">keep</section></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc, css_text=`main{position:relative;width:180px} .block{display:block} b{display:inline-block;width:45px} i{position:absolute;left:10px;top:15px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    ensure_tab_geometry(tab.layout, 400, 300)
    classes := [?]string{"block", "", "block", ""}
    for cls in classes {
        sa(el(doc, "target"), "class", cls)
        restyle_tab(&tab, 400, 300)
        testing.expect(t, tab.restyle_reused_boxes > 0)
        expect_reused_layout_full(t, &tab)
    }
    target := el(doc, "target")
    remove_kid(target.parent, target)
    dom.free_tree(target)
    restyle_tab(&tab, 400, 300)
    expect_reused_layout_full(t, &tab)
}

@(test)
layout_boxes_own_nested_transform_resources :: proc(t: ^testing.T) {
    tracker: mem.Tracking_Allocator
    mem.tracking_allocator_init(&tracker, context.allocator)
    defer mem.tracking_allocator_destroy(&tracker)
    context.allocator = mem.tracking_allocator(&tracker)
    defer testing.expect_value(t, len(tracker.bad_free_array), 0)
    doc := html.parse(`<html><body><div id="target"></div></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc, css_text=`div{width:100px;height:30px;transform:translateX(5px);animation:move 1s linear infinite} div:hover{transform:scale(2)} @keyframes move{from{transform:rotate(0deg)}to{transform:rotate(90deg)}}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    // Exercise the compatibility hover payload too. Live tabs now compute the
    // actual interaction in the ordinary cascade and intentionally clear it.
    tab.rules, tab.kf = css.parse(tab.css_text)
    tab.rules_ready = true
    saved := g_selector_interaction
    g_selector_interaction = {}
    defer g_selector_interaction = saved
    tab.styles, tab.page_bg = compute_styles(doc, &tab.rules, 400, 300, tab.kf[:])
    tab.layout = build_layout(doc, tab.styles, "")
    index := make(map[^dom.Node]^Box, context.temp_allocator)
    test_style_box_index(tab.layout, &index)
    box := index[el(doc, "target")]
    testing.expect(t, box.xform != tab.styles[box.node].xform)
    testing.expect(t, box.hover.xform != tab.styles[box.node].hover.xform)
    testing.expect(t, len(box.owned_xforms) >= 4)
    original := x_resolve(box.xform, 100, 30)
    animated := eval_anim(&box.animations[0].anim, .25, 100, 30)
    free_styles(tab.styles)
    tab.styles = nil
    // Geometry and animation must remain valid even after their Computed
    // entries and animation transform lists have been destroyed.
    testing.expect_value(t, x_resolve(box.xform, 100, 30), original)
    actual := eval_anim(&box.animations[0].anim, .25, 100, 30)
    testing.expect_value(t, actual.xform, animated.xform)
    x_geometry_tree(tab.layout, 0, 0, 0, 0)
}

@(test)
layout_reuse_shadow_slots_depend_on_dirty_light_dom :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><x-card id="host"><div id="assigned">first</div></x-card><section id="clean">keep</section></body></html>`)
    defer dom.free_tree(doc)
    host := el(doc, "host")
    shadow := new_el("#shadow", "shadow")
    wrapper := new_el("div", "wrapper")
    slot := new_el("slot", "slot")
    dom.append_child(wrapper, slot)
    dom.append_child(shadow, wrapper)
    dom.append_child(host, shadow)
    tab := Tab{dom=doc, css_text=`x-card,section{display:block;width:150px} div{display:block} .wide{width:80px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    expect_reused_layout_full(t, &tab)
    assigned := el(doc, "assigned")
    // Changing a projected child does not dirty the slot's DOM ancestors.
    set_text(assigned.children[0], "changed projected text")
    restyle_tab(&tab, 400, 300)
    expect_reused_layout_full(t, &tab)
    added := new_el("div", "added")
    dom.append_child(host, added)
    restyle_tab(&tab, 400, 300)
    expect_reused_layout_full(t, &tab)
    sa(assigned, "slot", "not-assigned")
    restyle_tab(&tab, 400, 300)
    expect_reused_layout_full(t, &tab)
    remove_kid(host, added)
    dom.free_tree(added)
    restyle_tab(&tab, 400, 300)
    expect_reused_layout_full(t, &tab)
}

@(test)
layout_reuse_rebuilds_hoisted_absolute_ownership_paths :: proc(t: ^testing.T) {
    doc := html.parse(`<html><body><main><article id="branch"><a id="overlay">overlay</a><p id="paragraph">unchanged content</p></article><section id="target">change</section></main><aside id="far">keep</aside></body></html>`)
    defer dom.free_tree(doc)
    tab := Tab{dom=doc, css_text=`main{position:relative;width:300px;height:200px} a{display:block;position:absolute;inset:0;margin-bottom:4px} .wide{width:80px}`}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab, 400, 300)
    ensure_tab_geometry(tab.layout, 400, 300)
    index := make(map[^dom.Node]^Box,context.temp_allocator)
    test_style_box_index(tab.layout,&index)
    old_overlay := index[el(doc,"overlay")]
    paragraph := index[el(doc,"paragraph")]
    sa(el(doc,"target"),"class","wide")
    restyle_tab(&tab,400,300)
    clear(&index)
    test_style_box_index(tab.layout,&index)
    testing.expect(t,index[el(doc,"overlay")] != old_overlay)
    testing.expect_value(t,index[el(doc,"paragraph")],paragraph)
    expect_reused_layout_full(t,&tab)
}
