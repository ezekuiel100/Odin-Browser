package js

import "core:strings"
import "core:testing"

@(test)
gc_memory_reclaims_strings_and_borrowed_slices :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    vm_collect(vm)
    baseline := len(vm.owned_strings)
    for i in 0..<2000 { own_str(vm, "discard this temporary string") }
    backing := own_str_raw(vm, "prefix:keep this slice:suffix")
    slice := backing[7:22]
    testing.expect(t, vm_collect(vm, []Value{slice}))
    testing.expect_value(t, slice, "keep this slice")
    testing.expect_value(t, len(vm.owned_strings), baseline+1)
    testing.expect(t, vm_collect(vm))
    testing.expect_value(t, len(vm.owned_strings), baseline)
}

@(test)
gc_memory_preserves_closures_keys_and_descriptors :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    vm_run(vm, `
        var keep=(function(){let k=['computed',42].join('-'); let v=['hello','world'].join(':');
            return function(a='escaped\ntext'){return {[k]:v, a:a};};})();
        var frozen={}; Object.defineProperty(frozen, ['hidden','key'].join('-'), {value:'ok'});
        var headers=new Headers(); headers.set(['X','Custom'].join('-'), 'retained');
    `)
    testing.expect(t, vm_collect(vm))
    // Reset and reuse temporary storage: header keys must not borrow it.
    testing.expect_value(t, vm_run(vm, `keep()['computed-42']+'|'+keep().a+'|'+frozen['hidden-key']+'|'+headers.get('X-Custom')`).(string),
        "hello:world|escaped\ntext|ok|retained")
    testing.expect_value(t, vm.uncaught_total, 0)
}

@(test)
gc_memory_reclaims_programs_sources_and_parse_caches :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    vm_collect(vm)
    baseline := len(vm.owned_strings)
    for i in 0..<40 {
        vm_run(vm, `(function(){return 'escaped\nvalue'.slice(1);})();`, "memory.js")
        testing.expect(t, vm_collect(vm))
        testing.expect_value(t, len(vm.all_asts), 0)
        testing.expect_value(t, len(vm.all_scripts), 0)
        testing.expect_value(t, len(vm.owned_sources), 0)
        testing.expect_value(t, len(vm.exec_suspend_cache), 0)
    }
    testing.expect_value(t, len(vm.owned_strings), baseline)
}

@(test)
gc_memory_live_function_keeps_defaults_and_stack_source :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    vm_run(vm, `var kept=function withDefault(a='saved\nvalue'){return a+'|'+new Error('trace').stack;};`, "retained.js")
    testing.expect(t, vm_collect(vm))
    testing.expect_value(t, len(vm.all_asts), 1)
    testing.expect_value(t, len(vm.all_scripts), 1)
    result := vm_run(vm, `kept()`).(string)
    testing.expect(t, strings.has_prefix(result, "saved\nvalue|Error: trace"))
    testing.expect(t, strings.contains(result, "retained.js:1:"))
    vm_run(vm, `kept=null`)
    testing.expect(t, vm_collect(vm))
    testing.expect_value(t, len(vm.all_asts), 0)
    testing.expect_value(t, len(vm.all_scripts), 0)
}

@(test)
gc_memory_symbol_keys_are_weak_indices :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    vm_collect(vm)
    baseline := len(vm.all_symbols)
    vm_run(vm, `var dict={}; (function(){var s=Symbol('kept');dict[s]='symbol value';})();
        (function(){var s=Symbol('dead'), o={};o[s]=1;})();`)
    testing.expect(t, vm_collect(vm))
    testing.expect_value(t, len(vm.all_symbols), baseline+1)
    testing.expect_value(t, vm_run(vm, `dict[Object.getOwnPropertySymbols(dict)[0]]`).(string), "symbol value")
    vm_run(vm, `dict=null`)
    testing.expect(t, vm_collect(vm))
    testing.expect_value(t, len(vm.all_symbols), baseline)
    testing.expect_value(t, len(vm.symbol_keys), baseline)
}

@(test)
gc_memory_collects_during_call_free_top_level_loop :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    before := vm.gc_runs
    vm_run(vm, `var last; for(var i=0;i<20000;i++){last={value:'temporary-'+i};} var answer=last.value;`)
    testing.expect_value(t, vm.uncaught_total, 0)
    testing.expect(t, vm.gc_runs > before+2, "a synchronous task must collect before returning")
    testing.expect(t, len(vm.all_objects) < 6000, "discarded objects must remain bounded during the task")
    testing.expect(t, len(vm.owned_strings) < 6000, "discarded strings must remain bounded during the task")
    testing.expect_value(t, vm.global.vars["answer"].(string), "temporary-19999")
}

@(test)
gc_memory_reentry_preserves_native_operands_and_partial_results :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    vm_run(vm, `
        function churn(n){var last;for(var i=0;i<7000;i++){last={value:'churn-'+i};}return n;}
        var out=[3,4,5].map(function(n){churn(n);return {n:n};});
        var val=({value:'left operand'}).value + churn('-right');
        var answer=out[0].n+out[1].n+out[2].n;
    `)
    testing.expect_value(t, vm.uncaught_total, 0)
    testing.expect(t, vm.gc_runs >= 3)
    testing.expect_value(t, as_number(vm.global.vars["answer"]), f64(12))
    testing.expect_value(t, vm.global.vars["val"].(string), "left operand-right")
}

@(test)
gc_memory_eval_churn_reclaims_generated_code :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    vm_run(vm, `var v;for(var i=0;i<5000;i++){v=eval("({value:'generated'})");}var answer=v.value;`)
    testing.expect_value(t, vm.uncaught_total, 0)
    testing.expect(t, vm.gc_runs > 1)
    testing.expect(t, len(vm.all_asts) < 2000)
    testing.expect(t, len(vm.all_scripts) < 2000)
    testing.expect_value(t, vm.global.vars["answer"].(string), "generated")
    testing.expect(t, vm_collect(vm))
    testing.expect_value(t, len(vm.all_asts), 0)
}

@(test)
gc_memory_weakref_keeps_target_until_job_checkpoint :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    vm_run(vm, `var target={},wr=new WeakRef(target);target=null;`)
    wr := vm.global.vars["wr"].(^Object)
    method := vm.weakref_proto.props["deref"].(^Function)
    value := call_function(vm, method, wr, nil)
    testing.expect(t, value != nil)
    for _ in 0..<5000 { call_function(vm, method, wr, nil) }
    testing.expect(t, len(vm.kept_alive) == 1, "kept objects form a set")
    testing.expect(t, vm_collect(vm))
    testing.expect(t, wr.weak.target != nil, "deref keeps the target alive for the job")
    promise_checkpoint(vm)
    testing.expect(t, vm_collect(vm))
    testing.expect(t, wr.weak.target == nil)
    testing.expect(t, vm_run(vm, `wr.deref() === undefined`).(bool))
}

@(test)
gc_memory_finalizers_are_deferred_host_tasks :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    vm_run(vm, `var result='';var reg=new FinalizationRegistry(function(v){result+=v.value;});
        (function(){var key={};reg.register(key,{value:'cleaned'});})();`)
    testing.expect(t, vm_collect(vm))
    testing.expect_value(t, vm.global.vars["result"].(string), "")
    testing.expect_value(t, len(vm.finalization_queue), 1)
    // A second collection must preserve holdings queued by the first.
    testing.expect(t, vm_collect(vm))
    vm_pump_timers(vm, 0)
    testing.expect_value(t, vm.global.vars["result"].(string), "cleaned")
    testing.expect_value(t, len(vm.finalization_queue), 0)
    testing.expect_value(t, vm.uncaught_total, 0)
}

@(test)
gc_memory_unregister_tokens_are_weak_and_remove_all_cells :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    vm_run(vm, `var count=0,reg=new FinalizationRegistry(function(){count++;});
        var target={}, token={}, weakToken=new WeakRef(token);
        reg.register(target,'kept',token);token=null;
        var other={};reg.register({},'a',other);reg.register({},'b',other);
        var removed=reg.unregister(other);var absent=reg.unregister(other);other=null;`)
    testing.expect_value(t, vm.global.vars["removed"], Value(true))
    testing.expect_value(t, vm.global.vars["absent"], Value(false))
    testing.expect(t, vm_collect(vm))
    testing.expect(t, vm_run(vm, `weakToken.deref() === undefined`).(bool))
    vm_pump_timers(vm, 0)
    testing.expect_value(t, as_number(vm.global.vars["count"]), f64(0))
    vm_run(vm, `target=null`)
    testing.expect(t, vm_collect(vm))
    vm_pump_timers(vm, 0)
    testing.expect_value(t, as_number(vm.global.vars["count"]), f64(1))
}

@(test)
gc_memory_weak_slots_validate_receivers_and_arguments :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    result := vm_run(vm, `var errors=0;function bad(f){try{f();}catch(e){if(e instanceof TypeError)errors++;}}
        var r=new FinalizationRegistry(function(){}), o={};
        bad(function(){WeakRef(o);});bad(function(){new WeakRef(1);});
        bad(function(){WeakRef.prototype.deref.call({});});
        bad(function(){r.register(o,o);});bad(function(){r.register(o,1,3);});
        bad(function(){r.unregister(1);});bad(function(){r.register.call({},o,1);});
        bad(function(){new FinalizationRegistry(1);});errors;`)
    testing.expect_value(t, as_number(result), f64(8))
    testing.expect_value(t, vm.uncaught_total, 0)
}

@(test)
gc_memory_large_strings_trigger_byte_pressure :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    vm_run(vm, `var last;for(var i=0;i<100;i++){last='x'.repeat(65536)+i;}`)
    testing.expect_value(t, vm.uncaught_total, 0)
    testing.expect(t, vm.gc_runs > 0, "byte pressure must collect below the object-count threshold")
    testing.expect(t, vm.gc_string_bytes < 2*GC_STRING_MIN_BYTES)
    testing.expect_value(t, len(vm.global.vars["last"].(string)), 65538)
}

@(test)
gc_memory_conservative_passes_finish_at_host_boundary :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    for _ in 0..<16 {
        vm_run(vm, `for(var i=0;i<3000;i++){({value:'discard-'+i});}`)
        vm_end_host_turn(vm)
        testing.expect(t, !vm.gc_host_pending)
        testing.expect(t, len(vm.all_objects) < 6000, "conservative roots must not accumulate between tasks")
    }
    testing.expect_value(t, vm.uncaught_total, 0)
}

@(test)
gc_memory_sparse_syntax_and_weak_symbol_targets :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    vm_run(vm, `var sparse=[,1,,3];var wr=new WeakRef(Symbol('weak'));`)
    testing.expect(t, vm_collect(vm))
    testing.expect_value(t, len(vm.all_asts), 0)
    testing.expect(t, vm_run(vm, `wr.deref()===undefined && !(0 in sparse) && sparse[3]===3`).(bool))
}

@(test)
gc_memory_finalizer_throw_preserves_remaining_cleanup :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    vm_run(vm, `var sum=0;var reg=new FinalizationRegistry(function(v){sum+=v;if(v===1)throw new Error('cleanup');});
        reg.register({},1);reg.register({},2);`)
    testing.expect(t, vm_collect(vm))
    vm_pump_timers(vm, 0)
    testing.expect_value(t, as_number(vm.global.vars["sum"]), f64(1))
    testing.expect_value(t, vm.uncaught_total, 1)
    testing.expect_value(t, len(vm.finalization_queue), 1)
    testing.expect(t, vm_collect(vm))
    vm_pump_timers(vm, 0)
    testing.expect_value(t, as_number(vm.global.vars["sum"]), f64(3))
    testing.expect_value(t, len(vm.finalization_queue), 0)
}

@(test)
gc_memory_destructuring_retains_uncoerced_reference_keys :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    result := vm_run(vm, `
        var log=[];
        function target(){log.push('target');return {set x(v){log.push('set:'+v);}};}
        function key(){log.push('key');return {toString:function(){log.push('coerce');return 'x';}};}
        function churn(){log.push('default');for(var i=0;i<7000;i++){({temporary:i});}return 42;}
        var source={get p(){log.push('read');}};
        ({p:target()[key()]=churn()}=source);
        log.join(',');
    `)
    testing.expect_value(t, vm.uncaught_total, 0)
    testing.expect(t, vm.gc_runs > 0)
    testing.expect_value(t, result.(string), "target,key,read,default,coerce,set:42")
}

@(test)
gc_memory_weak_subclasses_own_their_private_slots :: proc(t: ^testing.T) {
    vm := vm_create()
    defer vm_free(vm)
    result := vm_run(vm, `class W extends WeakRef{};class F extends FinalizationRegistry{};
        var target={},w=new W(target),total=0,f=new F(function(v){total+=v;});
        f.register(target,7);var ok=w instanceof W && w.deref()===target && f instanceof F;
        target=null;ok;`)
    testing.expect_value(t, result, Value(true))
    testing.expect(t, vm_collect(vm))
    vm_pump_timers(vm, 0)
    testing.expect_value(t, as_number(vm.global.vars["total"]), f64(7))
    testing.expect(t, vm_run(vm, `w.deref()===undefined`).(bool))
    testing.expect_value(t, vm.uncaught_total, 0)
}
