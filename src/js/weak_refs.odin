package js

// Targets and unregister tokens are weak. Held values and the callback are
// strong only while the registry is reachable. Collection never executes JS.
Weak_Cell :: struct { target, held, token: Value }
Weak_Data :: struct {
    registry: bool,
    target: Value,
    callback: ^Function,
    cells: [dynamic]Weak_Cell,
    queued: bool,
}

weak_keep :: proc(vm: ^Interp, target: Value) {
    key: rawptr
    #partial switch x in target {
    case ^Object: key = rawptr(x)
    case ^Array: key = rawptr(x)
    case ^Function: key = rawptr(x)
    case ^Regex: key = rawptr(x)
    case ^Collection: key = rawptr(x)
    case ^Symbol: key = rawptr(x)
    }
    if key == nil || vm.kept_alive_set[key] do return
    if vm.kept_alive_set == nil do vm.kept_alive_set = make(map[rawptr]bool)
    vm.kept_alive_set[key] = true
    append(&vm.kept_alive, target)
}

weak_destroy :: proc(o: ^Object) {
    if o.weak == nil do return
    delete(o.weak.cells)
    free(o.weak)
    o.weak = nil
}

weak_instance :: proc(vm: ^Interp, this: Value, proto: ^Object) -> ^Object {
    // super() supplies the derived receiver; ordinary native construction
    // supplies nil. Install private slots on the receiver, without aliasing them.
    if o, ok := this.(^Object); ok do return o
    o := new_object(vm)
    o.proto = proto
    return o
}

install_weak_refs :: proc(vm: ^Interp) {
    vm.weakref_proto = new_object(vm)
    vm.finreg_proto = new_object(vm)
    install :: proc(vm: ^Interp, name: string, native: Native_Fn, proto: ^Object) {
        f := mk_builtin_method(vm, native, name, 1)
        f.non_constructor = false
        f.props["prototype"] = proto
        proto.props["constructor"] = f
        mark_non_enumerable(proto, "constructor")
        proto.props[vm.sym_tostring_tag_key] = name
        set_prop_attrs(proto, vm.sym_tostring_tag_key, {.Configurable})
        env_define(vm.global, name, f)
    }
    install(vm, "WeakRef", weakref_ctor, vm.weakref_proto)
    install(vm, "FinalizationRegistry", finreg_ctor, vm.finreg_proto)
    vm.weakref_proto.props["deref"] = mk_builtin_method(vm, weakref_deref, "deref", 0)
    vm.finreg_proto.props["register"] = mk_builtin_method(vm, finreg_register, "register", 2)
    vm.finreg_proto.props["unregister"] = mk_builtin_method(vm, finreg_unregister, "unregister", 1)
    mark_non_enumerable(vm.weakref_proto, "deref")
    mark_non_enumerable(vm.finreg_proto, "register")
    mark_non_enumerable(vm.finreg_proto, "unregister")
}

weakref_ctor :: proc(vm: ^Interp, this: Value, a: []Value) -> Value {
    if !vm.native_new { throw_type_error(vm, "WeakRef constructor requires 'new'"); return nil }
    target := arg(a, 0)
    if !coll_can_hold_weak(vm, target) { throw_type_error(vm, "Invalid WeakRef target"); return nil }
    o := weak_instance(vm, this, vm.weakref_proto)
    o.weak = new(Weak_Data)
    o.weak.target = target
    weak_keep(vm, target)
    return o
}

weakref_deref :: proc(vm: ^Interp, this: Value, a: []Value) -> Value {
    o, ok := this.(^Object)
    if !ok || o.weak == nil || o.weak.registry {
        throw_type_error(vm, "WeakRef.deref called on incompatible receiver")
        return nil
    }
    target := o.weak.target
    if target != nil do weak_keep(vm, target)
    return target
}

finreg_ctor :: proc(vm: ^Interp, this: Value, a: []Value) -> Value {
    if !vm.native_new { throw_type_error(vm, "FinalizationRegistry constructor requires 'new'"); return nil }
    cb, ok := arg(a, 0).(^Function)
    if !ok { throw_type_error(vm, "FinalizationRegistry cleanup callback is not callable"); return nil }
    o := weak_instance(vm, this, vm.finreg_proto)
    o.weak = new(Weak_Data)
    o.weak.registry, o.weak.callback = true, cb
    return o
}

finreg_receiver :: proc(vm: ^Interp, this: Value) -> ^Weak_Data {
    o, ok := this.(^Object)
    if !ok || o.weak == nil || !o.weak.registry {
        throw_type_error(vm, "FinalizationRegistry method called on incompatible receiver")
        return nil
    }
    return o.weak
}

finreg_register :: proc(vm: ^Interp, this: Value, a: []Value) -> Value {
    w := finreg_receiver(vm, this)
    if w == nil do return nil
    target, held, token := arg(a, 0), arg(a, 1), arg(a, 2)
    if !coll_can_hold_weak(vm, target) { throw_type_error(vm, "Invalid FinalizationRegistry target"); return nil }
    if target == held { throw_type_error(vm, "Target and holdings must differ"); return nil }
    if token != nil && !coll_can_hold_weak(vm, token) { throw_type_error(vm, "Invalid unregister token"); return nil }
    append(&w.cells, Weak_Cell{target, held, token})
    return nil
}

finreg_unregister :: proc(vm: ^Interp, this: Value, a: []Value) -> Value {
    w := finreg_receiver(vm, this)
    if w == nil do return nil
    token := arg(a, 0)
    if !coll_can_hold_weak(vm, token) { throw_type_error(vm, "Invalid unregister token"); return nil }
    n := 0
    removed := false
    for cell in w.cells {
        if cell.token == token { removed = true; continue }
        w.cells[n] = cell
        n += 1
    }
    for &cell in w.cells[n:] do cell = {}
    resize(&w.cells, n)
    return removed
}

weak_sweep :: proc(vm: ^Interp, g: ^GC_State) {
    for o in vm.all_objects {
        if o.weak == nil || !g.seen[rawptr(o)] do continue
        w := o.weak
        if !w.registry {
            if w.target != nil && !gc_live(g, w.target) do w.target = nil
            continue
        }
        pending := false
        for &cell in w.cells {
            if cell.target != nil && !gc_live(g, cell.target) do cell.target = nil
            if cell.token != nil && !gc_live(g, cell.token) do cell.token = nil
            pending = pending || cell.target == nil
        }
        if pending && !w.queued {
            w.queued = true
            append(&vm.finalization_queue, o)
        }
    }
}

weak_run_cleanup_tasks :: proc(vm: ^Interp) {
    if vm.call_depth != 0 || vm.mo_task_depth != 0 || vm.draining do return
    // A cleanup scheduled by callbacks belongs to a subsequent host turn.
    remaining := len(vm.finalization_queue)
    for remaining > 0 && len(vm.finalization_queue) > 0 && !vm_host_turn_expired(vm) {
        o := vm.finalization_queue[0]
        w := o.weak
        // Keep the registry in the queue until its callback finishes.
        vm.steps = 0
        reset_task_clock(vm)
        mo_task_enter(vm)
        for i := 0; i < len(w.cells); {
            if w.cells[i].target != nil { i += 1; continue }
            held := w.cells[i].held
            ordered_remove(&w.cells, i)
            call_function(vm, w.callback, nil, []Value{held})
            failed := vm.throwing
            vm_clear_uncaught(vm)
            if failed || vm_host_turn_expired(vm) do break
            // unregister/register from a callback may change the whole list.
            i = 0
        }
        mo_task_exit(vm)
        ordered_remove(&vm.finalization_queue, 0)
        w.queued = false
        for cell in w.cells {
            if cell.target == nil {
                w.queued = true
                append(&vm.finalization_queue, o)
                break
            }
        }
        remaining -= 1
    }
}
