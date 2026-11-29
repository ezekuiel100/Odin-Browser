package js

import "core:sort"

GC_STRING_MIN_BYTES :: 4 * 1024 * 1024

gc_due :: #force_inline proc(vm: ^Interp) -> bool {
    return gc_heap_count(vm) >= max(4096, vm.gc_threshold) ||
        vm.gc_string_bytes >= max(GC_STRING_MIN_BYTES, vm.gc_string_threshold)
}

gc_track_string :: proc(vm: ^Interp, s: string, source := false) {
    if source { append(&vm.owned_sources, s) }
    else { append(&vm.owned_strings, s) }
    vm.gc_string_bytes += len(s)
}

// A live string can be a slice into an allocation. Mark its containing range,
// rather than assuming that its data pointer is the allocation's first byte.
GC_String :: struct { first, end: uintptr, live: bool }

gc_strings_init :: proc(g: ^GC_State) {
    for s in g.vm.owned_strings {
        if len(s) > 0 do append(&g.strings, GC_String{first = uintptr(raw_data(s)), end = uintptr(raw_data(s))+uintptr(len(s))})
    }
    for s in g.vm.owned_sources {
        if len(s) > 0 do append(&g.strings, GC_String{first = uintptr(raw_data(s)), end = uintptr(raw_data(s))+uintptr(len(s))})
    }
    sort.quick_sort_proc(g.strings[:], proc(a, b: GC_String) -> int {
        return -1 if a.first < b.first else 1 if a.first > b.first else 0
    })
}

gc_string_index :: proc(g: ^GC_State, s: string) -> int {
    if len(s) == 0 || len(g.strings) == 0 do return -1
    p := uintptr(raw_data(s))
    lo, hi := 0, len(g.strings)
    for lo < hi {
        mid := lo + (hi-lo)/2
        if g.strings[mid].first <= p { lo = mid+1 } else { hi = mid }
    }
    i := lo-1
    if i >= 0 && p < g.strings[i].end do return i
    return -1
}

gc_string :: proc(g: ^GC_State, s: string) {
    if i := gc_string_index(g, s); i >= 0 do g.strings[i].live = true
}

gc_key :: proc(g: ^GC_State, s: string) {
    gc_string(g, s)
    // The reverse Symbol table is an index, not a root. Only a property that
    // actually retains this key keeps its Symbol identity alive.
    if is_symbol_key(s) { if sym := g.vm.symbol_keys[s]; sym != nil do gc_push(g, sym) }
}

gc_node_children :: proc(n: ^Node) -> [5]^Node {
    if n.kind == .Captured do return {} // stack-only node: left is a ^Value
    return {n.left, n.right, n.third, n.callee, n.rest_pat}
}

gc_sweep_programs :: proc(g: ^GC_State) {
    vm := g.vm
    nodes: [dynamic]^Node
    defer delete(nodes)
    n_asts := 0
    for ast in vm.all_asts {
        clear(&nodes)
        if ast != nil do append(&nodes, ast)
        live := false
        for i := 0; i < len(nodes); i += 1 {
            n := nodes[i]
            live = live || g.seen[rawptr(n)]
            for c in gc_node_children(n) do if c != nil do append(&nodes, c)
            for c in n.body do if c != nil do append(&nodes, c)
            for c in n.param_pats do if c != nil do append(&nodes, c)
            for c in n.param_defaults do if c != nil do append(&nodes, c)
        }
        if live {
            // Function parameters borrow storage from their parent tree. Retain
            // the whole program whenever any node in that program is reachable.
            gc_push(g, ast)
            gc_drain(g)
            vm.all_asts[n_asts] = ast
            n_asts += 1
        } else {
            for n in nodes do delete_key(&vm.exec_suspend_cache, n)
            free_ast(ast)
        }
    }
    resize(&vm.all_asts, n_asts)
    n_scripts := 0
    for script in vm.all_scripts {
        if g.seen[rawptr(script)] {
            vm.all_scripts[n_scripts] = script
            n_scripts += 1
        } else { script_free(vm, script) }
    }
    resize(&vm.all_scripts, n_scripts)
}

gc_sweep_strings :: proc(g: ^GC_State) {
    vm := g.vm
    vm.gc_string_bytes = 0
    n := 0
    for s in vm.owned_strings {
        i := gc_string_index(g, s)
        if i >= 0 && g.strings[i].live { vm.owned_strings[n] = s; n += 1; vm.gc_string_bytes += len(s) }
        else { delete(s) }
    }
    resize(&vm.owned_strings, n)
    n = 0
    for s in vm.owned_sources {
        i := gc_string_index(g, s)
        if i >= 0 && g.strings[i].live { vm.owned_sources[n] = s; n += 1; vm.gc_string_bytes += len(s) }
        else { delete(s) }
    }
    resize(&vm.owned_sources, n)
}

// Native callers can still hold unregistered local Values. Keep every allocation
// that predates this trampoline entry alive until it returns. New garbage from
// the trampoline itself can be collected while a long synchronous task runs.
GC_Boundary :: struct {
    objects, arrays, funcs, envs, buffers, collections, regexes, bigints, symbols, generators: int,
    strings, sources, asts, scripts: int,
}

gc_boundary :: proc(vm: ^Interp) -> GC_Boundary {
    return {len(vm.all_objects), len(vm.all_arrays), len(vm.all_funcs), len(vm.all_envs),
        len(vm.all_buffers), len(vm.all_collections), len(vm.all_regexes), len(vm.all_bigints),
        len(vm.all_symbols), len(vm.all_generators), len(vm.owned_strings),
        len(vm.owned_sources), len(vm.all_asts), len(vm.all_scripts)}
}

gc_boundary_roots :: proc(g: ^GC_State, b: GC_Boundary) {
    vm := g.vm
    for x in vm.all_objects[:min(b.objects, len(vm.all_objects))] do gc_push(g, x)
    for x in vm.all_arrays[:min(b.arrays, len(vm.all_arrays))] do gc_push(g, x)
    for x in vm.all_funcs[:min(b.funcs, len(vm.all_funcs))] do gc_push(g, x)
    for x in vm.all_envs[:min(b.envs, len(vm.all_envs))] do gc_push(g, x)
    for x in vm.all_buffers[:min(b.buffers, len(vm.all_buffers))] do gc_push(g, x)
    for x in vm.all_collections[:min(b.collections, len(vm.all_collections))] do gc_push(g, x)
    for x in vm.all_regexes[:min(b.regexes, len(vm.all_regexes))] do gc_push(g, x)
    for x in vm.all_bigints[:min(b.bigints, len(vm.all_bigints))] do gc_push(g, x)
    for x in vm.all_symbols[:min(b.symbols, len(vm.all_symbols))] do gc_push(g, x)
    for x in vm.all_generators[:min(b.generators, len(vm.all_generators))] do gc_push(g, x)
    for x in vm.owned_strings[:min(b.strings, len(vm.owned_strings))] do gc_push(g, x)
    for x in vm.owned_sources[:min(b.sources, len(vm.owned_sources))] do gc_push(g, x)
    for x in vm.all_asts[:min(b.asts, len(vm.all_asts))] do gc_push(g, x)
    for x in vm.all_scripts[:min(b.scripts, len(vm.all_scripts))] do gc_push(g, x)
}
