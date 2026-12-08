package ui

import dom "../dom"

// Reads made by the real matcher, including failed/short-circuited matches.
// DOM and interaction reads are separate: hovering an ancestor must not wake
// every selector which only consulted that ancestor's attributes or child list.
Selector_Read_Kind :: enum { DOM, Interaction }
Selector_Read_Kinds :: bit_set[Selector_Read_Kind]
Selector_Read :: struct { node: ^dom.Node, kinds: Selector_Read_Kinds }
Selector_Node_State :: struct { fp, kids: u64, parent: ^dom.Node, interaction: u8 }
Selector_Dependencies :: struct {
    reads: map[Relational_Match][dynamic]Selector_Read,
    reverse: map[^dom.Node]map[Relational_Match]Selector_Read_Kinds,
    nodes: map[^dom.Node]Selector_Node_State,
    edges: int,
    fallback: bool,
}
Selector_Read_Collector :: struct {
    nodes: map[^dom.Node]Selector_Read_Kinds,
    overflow: bool,
    limit: int,
}

// Bound retained graph size; broad selectors can have quadratic dependencies.
SELECTOR_DEPENDENCY_LIMIT :: #config(SELECTOR_DEPENDENCY_LIMIT, 262144)
@(thread_local) g_selector_reads: ^Selector_Read_Collector

selector_read :: proc(n: ^dom.Node, kinds: Selector_Read_Kinds = {.DOM}) {
    if n == nil || g_selector_reads == nil || g_selector_reads.overflow do return
    if len(g_selector_reads.nodes) >= g_selector_reads.limit {
        g_selector_reads.overflow = true
        return
    }
    g_selector_reads.nodes[n] += kinds
}

selector_dependencies_free :: proc(d: ^Selector_Dependencies) {
    for _, list in d.reads do delete(list)
    for _, entries in d.reverse do delete(entries)
    delete(d.reads); delete(d.reverse); delete(d.nodes)
    d^ = {}
}

selector_watch_remove :: proc(d: ^Selector_Dependencies, key: Relational_Match) {
    list, exists := d.reads[key]
    if !exists do return
    for read in list {
        entries := d.reverse[read.node]
        delete_key(&entries, key)
        if len(entries) == 0 { delete(entries); delete_key(&d.reverse, read.node) }
        else do d.reverse[read.node] = entries
    }
    d.edges -= len(list)
    delete(list)
    delete_key(&d.reads, key)
}

selector_interaction_map :: proc(state: Selector_Interaction) -> map[^dom.Node]u8 {
    bits := make(map[^dom.Node]u8, context.temp_allocator)
    hover, active, focus := state.hover, state.active, state.focus
    visible := state.focus_visible
    #partial switch state.state {
    case .Hover: hover = state.node
    case .Active: active = state.node
    case .Focus, .Focus_Within: focus = state.node
    case .Focus_Visible: focus = state.node; visible = true
    }
    for n := hover; n != nil; n = n.parent do bits[n] |= 1
    for n := active; n != nil; n = n.parent do bits[n] |= 2
    for n := focus; n != nil; n = n.parent do bits[n] |= 4
    if focus != nil { bits[focus] |= 8; if visible do bits[focus] |= 16 }
    return bits
}

// All candidates are considered on first use. Subsequent passes only run the
// matcher for new subjects or subjects whose recorded reads changed. The DOM
// fingerprint walk remains intentional: direct map writes must remain visible.
selector_dependencies_update :: proc(tab: ^Tab, limit: int = SELECTOR_DEPENDENCY_LIMIT) -> map[^dom.Node]bool {
    changed := make(map[^dom.Node]bool, context.temp_allocator)
    tab.restyle_selector_checks = 0
    if len(tab.relational_selectors) == 0 do return changed
    stamp_shadow_scopes(tab.dom)
    d := &tab.selector_dependencies
    if !tab.relational_ready { selector_dependencies_free(d); delete(tab.relational_matches); tab.relational_matches = nil }
    if d.fallback do return selector_dependencies_snapshot(tab)
    if d.reads == nil {
        d.reads = make(map[Relational_Match][dynamic]Selector_Read)
        d.reverse = make(map[^dom.Node]map[Relational_Match]Selector_Read_Kinds)
    }
    fresh := make(map[^dom.Node]Selector_Node_State)
    interaction := selector_interaction_map(tab.interaction)
    pending := make(map[Relational_Match]bool, context.temp_allocator)
    enqueue :: proc(d: ^Selector_Dependencies, n: ^dom.Node, kinds: Selector_Read_Kinds, pending: ^map[Relational_Match]bool) {
        entries, exists := d.reverse[n]
        if !exists do return
        for key, reads in entries do if reads & kinds != {} do pending[key] = true
    }
    walk :: proc(n: ^dom.Node, tab: ^Tab, fresh: ^map[^dom.Node]Selector_Node_State, pending: ^map[Relational_Match]bool, interaction: map[^dom.Node]u8) {
        d := &tab.selector_dependencies
        state := Selector_Node_State{dom.style_fingerprint(n), n.kids_ver, n.parent, interaction[n]}
        fresh[n] = state
        old, exists := d.nodes[n]
        if !exists {
            if n.kind == .Element do for _, i in tab.relational_selectors do pending[Relational_Match{n,i}] = true
        } else {
            if state.fp != old.fp || state.kids != old.kids || state.parent != old.parent {
                enqueue(d, n, {.DOM}, pending)
                // A formerly non-element node may become a subject too.
                if n.kind == .Element do for _, i in tab.relational_selectors do pending[Relational_Match{n,i}] = true
            }
            if state.interaction != old.interaction do enqueue(d, n, {.Interaction}, pending)
        }
        for child in n.children do walk(child, tab, fresh, pending, interaction)
    }
    walk(tab.dom, tab, &fresh, &pending, interaction)
    for n in d.nodes {
        if n in fresh do continue
        enqueue(d, n, {.DOM, .Interaction}, &pending)
        // Removed identities are keys only. Do not follow a saved parent.
        for _, i in tab.relational_selectors {
            key := Relational_Match{n,i}
            selector_watch_remove(d, key)
            delete_key(&tab.relational_matches, key)
        }
    }
    delete(d.nodes)
    d.nodes = fresh
    if tab.relational_matches == nil do tab.relational_matches = make(map[Relational_Match]bool)
    collector := Selector_Read_Collector{nodes = make(map[^dom.Node]Selector_Read_Kinds), limit = limit}
    defer delete(collector.nodes)
    saved := g_selector_reads
    defer g_selector_reads = saved
    for key in pending {
        if key.node not_in fresh do continue
        selector_watch_remove(d, key)
        clear(&collector.nodes)
        g_selector_reads = &collector
        matched := selector_observed_match(tab.relational_selectors[key.selector], key.node, tab.interaction)
        g_selector_reads = saved
        tab.restyle_selector_checks += 1
        if collector.overflow || d.edges + len(collector.nodes) > limit {
            selector_dependencies_free(d)
            d.fallback = true
            // Existing matches are still the old baseline for the remaining
            // subjects; keep the changes already discovered in this pass.
            for n in selector_dependencies_snapshot(tab) do changed[n] = true
            return changed
        }
        if matched != tab.relational_matches[key] do changed[key.node] = true
        if matched do tab.relational_matches[key] = true
        else do delete_key(&tab.relational_matches, key)
        list := make([dynamic]Selector_Read, 0, len(collector.nodes))
        for n, kinds in collector.nodes {
            append(&list, Selector_Read{n,kinds})
            entries, exists := d.reverse[n]
            if !exists do entries = make(map[Relational_Match]Selector_Read_Kinds)
            entries[key] = kinds
            d.reverse[n] = entries
        }
        d.edges += len(list)
        d.reads[key] = list
    }
    return changed
}

// Exact membership fallback avoids retaining the read graph when it would
// grow quadratically. Cleared when rules are replaced.
selector_dependencies_snapshot :: proc(tab: ^Tab) -> map[^dom.Node]bool {
    changed := make(map[^dom.Node]bool, context.temp_allocator)
    fresh := relational_matches(tab.dom, tab.relational_selectors[:], tab.interaction, &tab.restyle_selector_checks)
    for key in fresh do if key not_in tab.relational_matches do changed[key.node] = true
    // Only dereference current subjects later, during the live-tree walk.
    for key in tab.relational_matches do if key not_in fresh do changed[key.node] = true
    delete(tab.relational_matches)
    tab.relational_matches = fresh
    return changed
}
