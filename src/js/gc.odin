package js

// Stop-the-world tracing at host boundaries and trampoline safepoints. Native
// reentry is conservative: allocations predating that trampoline remain roots.
GC_Ref :: union {^Object, ^Array, ^Function, ^Env, ^Array_Buffer, ^Collection, ^Regex, ^BigInt, ^Symbol, ^Module, ^Generator, ^Node, ^Script_Src}
GC_State :: struct {
    vm: ^Interp,
    seen: map[rawptr]bool,
    work: [dynamic]GC_Ref,
    strings: [dynamic]GC_String,
}
gc_push :: proc(g: ^GC_State, x: $T) {
    when T == Value {
        switch v in x {
        case ^Object: gc_push(g, v)
        case ^Array: gc_push(g, v)
        case ^Function: gc_push(g, v)
        case ^Collection: gc_push(g, v)
        case ^Regex: gc_push(g, v)
        case ^BigInt: gc_push(g, v)
        case ^Symbol: gc_push(g, v)
        case string: gc_string(g, v)
        case f64, bool, JS_Null:
        }
    } else when T == string {
        gc_string(g, x)
    } else {
        if x == nil || g.seen[rawptr(x)] do return
        g.seen[rawptr(x)] = true
        append(&g.work, GC_Ref(x))
    }
}
gc_live :: proc(g: ^GC_State, x: Value) -> bool {
    switch v in x {
    case ^Object: return g.seen[rawptr(v)]
    case ^Array: return g.seen[rawptr(v)]
    case ^Function: return g.seen[rawptr(v)]
    case ^Collection: return g.seen[rawptr(v)]
    case ^Regex: return g.seen[rawptr(v)]
    case ^BigInt: return g.seen[rawptr(v)]
    case ^Symbol: return g.seen[rawptr(v)]
    case f64, bool, string, JS_Null:
    }
    return true
}
gc_drain :: proc(gp: ^GC_State) {
    // The worklist avoids recursive marking on deeply nested object graphs.
    g := gp^
    for len(g.work) > 0 {
        ref := pop(&g.work)
        switch x in ref {
        case ^Object:
            for k, v in x.props {
                gc_key(&g, k)
                gc_push(&g, v)
            }
            for k, v in x.getters {
                gc_key(&g, k)
                gc_push(&g, v)
            }
            for k, v in x.setters {
                gc_key(&g, k)
                gc_push(&g, v)
            }
            for k in x.attrs do gc_key(&g, k)
            for k in x.korder do gc_key(&g, k)
            if x.weak != nil && x.weak.registry {
                gc_push(&g, x.weak.callback)
                for cell in x.weak.cells do gc_push(&g, cell.held)
            }
            gc_push(&g, x.proto)
            gc_push(&g, x.proto_x)
            gc_push(&g, x.gen)
            gc_push(&g, x.px_target)
            gc_push(&g, x.px_handler)
            gc_push(&g, x.px_self)
            gc_push(&g, x.ab)
            gc_push(&g, x.prim)
            if x.promise != nil {
                gc_push(&g, x.promise.value)
                for r in x.promise.reactions {
                    gc_push(&g, r.onf)
                    gc_push(&g, r.onr)
                    gc_push(&g, r.next)
                }
            }
            if x.coll_iter != nil {
                gc_push(&g, x.coll_iter.collection)
                gc_push(&g, x.coll_iter.source)
            }
        case ^Array:
            for v in x.items {
                gc_push(&g, v)
            }
            for k, v in x.props {
                gc_key(&g, k)
                gc_push(&g, v)
            }
            for k in x.korder do gc_key(&g, k)
            if x.args != nil { // objeto `arguments`: segura o callee e o escopo mapeado
                gc_push(&g, x.args.callee)
                gc_push(&g, x.args.env)
            }
        case ^Function:
            gc_push(&g, x.name)
            gc_push(&g, x.rest_param)
            for s in x.params do gc_push(&g, s)
            for s in x.class_keys do gc_key(&g, s)
            gc_push(&g, x.body)
            gc_push(&g, x.class_node)
            gc_push(&g, x.rest_pat)
            for n in x.param_pats do gc_push(&g, n)
            for n in x.param_defaults do gc_push(&g, n)
            gc_push(&g, x.script)
            gc_push(&g, x.closure)
            gc_push(&g, x.bound)
            for k, v in x.props {
                gc_key(&g, k)
                gc_push(&g, v)
            }
            for k in x.attrs do gc_key(&g, k)
            for k in x.korder do gc_key(&g, k)
            gc_push(&g, x.super_ctor)
            gc_push(&g, x.home_super)
            gc_push(&g, x.home_obj)
            gc_push(&g, x.home_static)
            for k, v in x.getters {
                gc_key(&g, k)
                gc_push(&g, v)
            }
            for k, v in x.setters {
                gc_key(&g, k)
                gc_push(&g, v)
            }
            gc_push(&g, x.proxy)
            gc_push(&g, x.bind_target)
            gc_push(&g, x.bind_this)
            for v in x.bind_args {
                gc_push(&g, v)
            }
        case ^Env:
            for k, v in x.vars {
                gc_push(&g, k)
                gc_push(&g, v)
            }
            gc_push(&g, x.parent)
            for k, v in x.aliases {
                gc_push(&g, k)
                gc_push(&g, v.local)
                gc_push(&g, v.src)
            }
            gc_push(&g, x.mapped_args)
            for k in x.consts do gc_push(&g, k)
            for k in x.uninitialized do gc_push(&g, k)
        case ^Array_Buffer:
        case ^Collection:
            gc_push(&g, x.own)
            if x.kind == .Map || x.kind == .Set {
                for e in x.entries {
                    if e.dead do continue
                    gc_push(&g, e.key); gc_push(&g, e.val)
                }
            }
        case ^Regex:
            gc_push(&g, x.own)
            gc_push(&g, x.source)
            gc_push(&g, x.flags)
        case ^BigInt:
        case ^Symbol:
            gc_push(&g, x.key)
            gc_push(&g, x.desc)
        case ^Module:
            gc_push(&g, x.program)
            for d in x.deferred { gc_push(&g, d.local); gc_push(&g, d.exported) }
            gc_push(&g, x.ns)
            gc_push(&g, x.env)
            gc_push(&g, x.evaluation)
            gc_push(&g, x.error)
            gc_push(&g, x.parent)
        case ^Generator:
            gc_push(&g, x.program)
            gc_push(&g, x.script)
            gc_push(&g, x.program_env)
            gc_push(&g, x.module)
            gc_push(&g, x.program_result)
            gc_push(&g, x.fn)
            gc_push(&g, x.this)
            for v in x.args {
                gc_push(&g, v)
            }
            gc_push(&g, x.obj)
            gc_push(&g, x.transfer)
            gc_push(&g, x.inject_val)
            for v in x.requests {
                gc_push(&g, v.value)
                gc_push(&g, v.promise)
            }
            gc_push(&g, x.async_promise)
            gc_push(&g, x.result)
            gc_push(&g, x.reference.obj)
            gc_push(&g, x.reference.key)
            gc_push(&g, x.reference.node)
            for f in x.frames {
                gc_push(&g, f.node)
                gc_push(&g, f.label)
                gc_key(&g, f.key)
                for k in f.keys do gc_key(&g, k)
                gc_push(&g, f.signal.break_label)
                gc_push(&g, f.signal.continue_label)
                if f.call != nil {
                    gc_push(&g, f.call.stack.fn)
                    gc_push(&g, f.call.stack.call_script)
                    gc_push(&g, f.call.this)
                    gc_push(&g, f.call.new_target)
                    for v in f.call.args do gc_push(&g, v)
                }
                gc_push(&g, f.env)
                gc_push(&g, f.scope)
                for v in f.values do gc_push(&g, v)
                for v in f.items do gc_push(&g, v)
                gc_push(&g, f.signal.thrown)
                gc_push(&g, f.signal.returned)
                gc_push(&g, f.ref.obj)
                gc_push(&g, f.ref.key)
                gc_push(&g, f.ref.node)
                gc_push(&g, f.ident.wobj)
                gc_push(&g, f.ident.holder)
                gc_push(&g, f.ident.root)
            }
        case ^Node:
            gc_push(&g, x.str)
            gc_push(&g, x.name)
            gc_push(&g, x.rest_param)
            for s in x.params do gc_push(&g, s)
            for child in gc_node_children(x) do gc_push(&g, child)
            for child in x.body do gc_push(&g, child)
            for child in x.param_pats do gc_push(&g, child)
            for child in x.param_defaults do gc_push(&g, child)
        case ^Script_Src:
            gc_push(&g, x.src)
        }
    }
    gp^ = g
}

// Hosts holding Values across a collection must pass them as explicit roots.
// Returns false when execution is active and no collection was attempted.
vm_collect :: proc(vm: ^Interp, roots: []Value = nil) -> bool {
    if vm == nil || vm.call_depth != 0 || vm.pump_depth != 0 ||
       vm.mo_task_depth != 0 || vm.draining || vm.current_gen != nil || vm.exec_run_depth != 0 { return false }
    return gc_collect(vm, roots)
}

gc_collect :: proc(vm: ^Interp, roots: []Value = nil, active: ^Generator = nil, boundary: GC_Boundary = {}) -> bool {
    g := GC_State{vm = vm}
    g.seen = make(map[rawptr]bool)
    defer delete(g.seen)
    defer delete(g.work)
    defer delete(g.strings)
    gc_strings_init(&g)
    if active != nil { gc_boundary_roots(&g, boundary); gc_push(&g, active); env_escaped(vm) }
    for v in vm.kept_alive do gc_push(&g, v)
    for v in vm.finalization_queue do gc_push(&g, v)
    for s in vm.host_strings do gc_push(&g, s)
    for k, v in vm.module_stubs { gc_push(&g, k); gc_push(&g, v) }
    gc_push(&g, vm.weakref_proto)
    gc_push(&g, vm.finreg_proto)
    gc_push(&g, vm.error_ctor)
    gc_push(&g, vm.string_proto)
    gc_push(&g, vm.number_proto)
    gc_push(&g, vm.boolean_proto)
    gc_push(&g, vm.cur_script)
    gc_push(&g, vm.nav_request)
    gc_push(&g, vm.break_label)
    gc_push(&g, vm.continue_label)
    gc_push(&g, vm.pending_label)
    for note in vm.parse_notes { gc_push(&g, note.text); gc_push(&g, note.what) }
    for frame := vm.frame; frame != nil; frame = frame.parent {
        gc_push(&g, frame.fn); gc_push(&g, frame.call_script)
    }
    for v in roots do gc_push(&g, v)
    for _, c in vm.canvases {
        gc_push(&g, c.obj)
        for cmd in c.cmds do gc_push(&g, cmd.text)
    }
    // Native side tables retain their wrapper identities until VM destruction.
    for key in vm.dom_colls do gc_push(&g, cast(^Object)key)
    gc_push(&g, vm.global)
    for v in vm.ta_protos {
        gc_push(&g, v)
    }
    gc_push(&g, vm.array_buffer_proto)
    gc_push(&g, vm.dataview_proto)
    gc_push(&g, vm.text_encoder_proto)
    gc_push(&g, vm.text_decoder_proto)
    gc_push(&g, vm.blob_proto)
    gc_push(&g, vm.idle_deadline)
    gc_push(&g, vm.bigint_proto)
    for _, v in vm.symbol_registry {
        gc_push(&g, v)
    }
    // Intrinsics keep their well-known Symbols even when globals are replaced.
    for key in ([]string{vm.sym_species_key, vm.sym_concat_spreadable_key, vm.sym_replace_key,
        vm.sym_match_key, vm.sym_match_all_key, vm.sym_search_key, vm.sym_split_key,
        vm.sym_iterator_key, vm.sym_async_iterator_key, vm.sym_toprimitive_key,
        vm.sym_has_instance_key, vm.sym_tostring_tag_key, vm.sym_unscopables_key}) { gc_key(&g, key) }
    for _, v in vm.custom_elements {
        gc_push(&g, v)
    }
    for _, v in vm.listeners {
        for listener in v {
            gc_push(&g, listener.type)
            gc_push(&g, listener.fn)
        }
    }
    gc_push(&g, vm.console_log_fn)
    gc_push(&g, vm.fn_call_fn)
    gc_push(&g, vm.fn_tostring_fn)
    gc_push(&g, vm.fn_apply_fn)
    gc_push(&g, vm.fn_bind_fn)
    gc_push(&g, vm.eval_fn)
    gc_push(&g, vm.iter_next_fn)
    for _, v in vm.array_methods {
        gc_push(&g, v)
    }
    gc_push(&g, vm.array_ctor)
    for _, v in vm.string_methods {
        gc_push(&g, v)
    }
    for _, v in vm.number_methods {
        gc_push(&g, v)
    }
    for _, v in vm.boolean_methods {
        gc_push(&g, v)
    }
    gc_push(&g, vm.function_proto)
    gc_push(&g, vm.global_this)
    gc_push(&g, vm.date_proto)
    for _, v in vm.error_protos {
        gc_push(&g, v)
    }
    for _, v in vm.object_methods {
        gc_push(&g, v)
    }
    for _, v in vm.collection_methods {
        gc_push(&g, v)
    }
    for proto in vm.collection_protos do gc_push(&g, proto)
    for proto in vm.collection_iter_protos do gc_push(&g, proto)
    gc_push(&g, vm.regex_test_fn)
    gc_push(&g, vm.regex_exec_fn)
    gc_push(&g, vm.regex_proto)
    gc_push(&g, vm.regex_tostring_fn)
    gc_push(&g, vm.dom_element_ctor)
    gc_push(&g, vm.dom_element_proto)
    gc_push(&g, vm.dom_htmlcollection_proto)
    gc_push(&g, vm.dom_nodelist_proto)
    gc_push(&g, vm.dom_namednodemap_proto)
    gc_push(&g, vm.dom_attr_proto)
    gc_push(&g, vm.dom_fragment_proto)
    gc_push(&g, vm.dom_shadowroot_proto)
    for _, v in vm.dom_tag_protos {
        gc_push(&g, v)
    }
    for _, v in vm.dom_element_methods {
        gc_push(&g, v)
    }
    for _, v in vm.dom_classlist_methods {
        gc_push(&g, v)
    }
    for _, v in vm.dom_style_methods {
        gc_push(&g, v)
    }
    for _, v in vm.node_wrappers {
        gc_push(&g, v)
    }
    for v in vm.mo_pending {
        gc_push(&g, v)
    }
    for v in vm.mut_observers {
        gc_push(&g, v)
    }
    for v in vm.int_observers {
        gc_push(&g, v)
    }
    for v in vm.media_lists {
        gc_push(&g, v)
    }
    gc_push(&g, vm.dommatrix_proto)
    gc_push(&g, vm.dommatrix_ro_proto)
    gc_push(&g, vm.dompoint_proto)
    for v in vm.size_observers {
        gc_push(&g, v)
    }
    for v in vm.timers {
        gc_push(&g, v.fn)
    }
    gc_push(&g, vm.native_bound)
    gc_push(&g, vm.pending_new_target)
    gc_push(&g, vm.promise_then_fn)
    gc_push(&g, vm.promise_catch_fn)
    gc_push(&g, vm.promise_finally_fn)
    gc_push(&g, vm.promise_proto)
    gc_push(&g, vm.resp_text_fn)
    gc_push(&g, vm.resp_json_fn)
    gc_push(&g, vm.web_headers_proto)
    gc_push(&g, vm.web_request_proto)
    gc_push(&g, vm.web_response_proto)
    gc_push(&g, vm.web_usp_proto)
    gc_push(&g, vm.web_formdata_proto)
    gc_push(&g, vm.web_url_proto)
    gc_push(&g, vm.web_signal_proto)
    gc_push(&g, vm.web_rstream_proto)
    gc_push(&g, vm.web_wstream_proto)
    gc_push(&g, vm.event_proto)
    gc_push(&g, vm.focus_event_proto)
    for v in vm.pending_fetches {
        gc_push(&g, v.promise)
    }
    for _, v in vm.modules {
        gc_push(&g, v)
    }
    for v in vm.all_modules {
        gc_push(&g, v)
    }
    gc_push(&g, vm.current_module)
    gc_push(&g, vm.event_prevent_fn)
    gc_push(&g, vm.event_stop_fn)
    gc_push(&g, vm.ret_val)
    gc_push(&g, vm.thrown)
    for v in vm.reaction_queue {
        gc_push(&g, v.microtask)
        gc_push(&g, v.onf)
        gc_push(&g, v.onr)
        gc_push(&g, v.next)
        gc_push(&g, v.val)
    }
    // all_generators is an allocation index, not a root. Iterator objects and
    // Promise reaction holders retain live continuations through Object.gen.
    gc_push(&g, vm.current_gen)
    gc_push(&g, vm.gen_next_fn)
    gc_push(&g, vm.gen_return_fn)
    gc_push(&g, vm.gen_throw_fn)
    gc_push(&g, vm.gen_iter_fn)
    gc_push(&g, vm.async_gen_next_fn)
    gc_push(&g, vm.async_gen_return_fn)
    gc_push(&g, vm.async_gen_throw_fn)
    gc_push(&g, vm.object_proto)
    gc_push(&g, vm.iter_proto)
    gc_push(&g, vm.array_iter_proto)
    gc_push(&g, vm.symbol_proto)
    gc_drain(&g)
    // Ephemeron fixed point: only a live weak key keeps its value alive.
    for {
        before := len(g.seen)
        for c in vm.all_collections {
            if !g.seen[rawptr(c)] || c.kind != .Weak_Map do continue
            for e in c.entries {
                if !e.dead && gc_live(&g, e.key) do gc_push(&g, e.val)
            }
        }
        gc_drain(&g)
        if len(g.seen) == before do break
    }
    for c in vm.all_collections {
        if !g.seen[rawptr(c)] || (c.kind != .Weak_Map && c.kind != .Weak_Set) do continue
        gc_prune_weak(c, &g)
    }
    weak_sweep(vm, &g)
    gc_sweep_programs(&g)
    live_generators := 0
    for gen in vm.all_generators {
        if g.seen[rawptr(gen)] {
            vm.all_generators[live_generators] = gen
            live_generators += 1
        } else {
            exec_dispose(gen)
            delete(gen.requests)
            free(gen)
        }
    }
    resize(&vm.all_generators, live_generators)
    live_all_envs := 0
    for e in vm.all_envs {
        if g.seen[rawptr(e)] { vm.all_envs[live_all_envs] = e; live_all_envs += 1; continue }

        delete(e.vars)
        if e.aliases != nil do delete(e.aliases)
        if e.uninitialized != nil do delete(e.uninitialized)
        if e.consts != nil do delete(e.consts)
        free(e)
        }
    resize(&vm.all_envs, live_all_envs)
    live_all_funcs := 0
    for f in vm.all_funcs {
        if g.seen[rawptr(f)] { vm.all_funcs[live_all_funcs] = f; live_all_funcs += 1; continue }

        delete(f.attrs)
        delete(f.props)
        delete(f.korder)
        if f.class_keys != nil do delete(f.class_keys)
        if f.bind_args != nil do delete(f.bind_args)
        if f.getters != nil do delete(f.getters)
        if f.setters != nil do delete(f.setters)
        free(f)
        }
    resize(&vm.all_funcs, live_all_funcs)
    live_all_objects := 0
    for o in vm.all_objects {
        if g.seen[rawptr(o)] { vm.all_objects[live_all_objects] = o; live_all_objects += 1; continue }

        coll_iterator_destroy(o)
        promise_destroy(o)
        weak_destroy(o)
        delete(o.props)
        delete(o.korder)
        if o.getters != nil do delete(o.getters)
        if o.setters != nil do delete(o.setters)
        if o.attrs != nil do delete(o.attrs)
        free(o)
        }
    resize(&vm.all_objects, live_all_objects)
    live_all_arrays := 0
    for a in vm.all_arrays {
        if g.seen[rawptr(a)] { vm.all_arrays[live_all_arrays] = a; live_all_arrays += 1; continue }

        delete(a.items)
        if a.props != nil do delete(a.props)
        delete(a.korder)
        delete(a.holes)
        if a.args != nil do free(a.args)
        free(a)
        }
    resize(&vm.all_arrays, live_all_arrays)
    n_all_buffers := 0
    for x in vm.all_buffers {
        if g.seen[rawptr(x)] { vm.all_buffers[n_all_buffers] = x; n_all_buffers += 1 } else { delete(x.data); free(x) }
    }
    resize(&vm.all_buffers, n_all_buffers)
    n_all_regexes := 0
    for x in vm.all_regexes {
        if g.seen[rawptr(x)] { vm.all_regexes[n_all_regexes] = x; n_all_regexes += 1 } else { regex_destroy(x) }
    }
    resize(&vm.all_regexes, n_all_regexes)
    n_all_bigints := 0
    for x in vm.all_bigints {
        if g.seen[rawptr(x)] { vm.all_bigints[n_all_bigints] = x; n_all_bigints += 1 } else { bigint_destroy(x) }
    }
    resize(&vm.all_bigints, n_all_bigints)
    n_all_collections := 0
    for x in vm.all_collections {
        if g.seen[rawptr(x)] { vm.all_collections[n_all_collections] = x; n_all_collections += 1 } else { delete(x.entries); delete(x.index); free(x) }
    }
    resize(&vm.all_collections, n_all_collections)
    n_symbols := 0
    for sym in vm.all_symbols {
        if g.seen[rawptr(sym)] { vm.all_symbols[n_symbols] = sym; n_symbols += 1; continue }
        if sym.key != "" do delete_key(&vm.symbol_keys, sym.key)
        free(sym)
    }
    resize(&vm.all_symbols, n_symbols)
    gc_sweep_strings(&g)
    vm.gc_runs += 1
    vm.gc_host_pending = active != nil
    vm.gc_threshold = max(4096, 2 * gc_heap_count(vm))
    vm.gc_string_threshold = max(GC_STRING_MIN_BYTES, 2 * vm.gc_string_bytes)
    return true
}
gc_heap_count :: proc(vm: ^Interp) -> int {
    return len(vm.all_objects) + len(vm.all_arrays) + len(vm.all_funcs) + len(vm.all_envs) + len(vm.all_collections) + len(vm.all_buffers) + len(vm.all_regexes) + len(vm.all_bigints) + len(vm.all_symbols) + len(vm.owned_strings) + len(vm.all_asts)
}

