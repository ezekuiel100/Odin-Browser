package main

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:time"
import js "../../src/js"

// Build this same source against both revisions. observeMemory runs before the
// task returns: these counts measure retention during JS, not just destruction.
Sample :: struct { objects, strings, asts, scripts, string_bytes, source_bytes: int }
sample: Sample

observe :: proc(vm: ^js.Interp, this: js.Value, args: []js.Value) -> js.Value {
    sample = {objects = len(vm.all_objects), strings = len(vm.owned_strings),
        asts = len(vm.all_asts), scripts = len(vm.all_scripts)}
    for s in vm.owned_strings do sample.string_bytes += len(s)
    for s in vm.owned_sources do sample.source_bytes += len(s)
    return nil
}

main :: proc() {
    count := 20000
    scenario := "objects"
    if len(os.args) > 1 do scenario = os.args[1]
    if len(os.args) > 2 { count, _ = strconv.parse_int(os.args[2]) }
    if count < 1 || count > 1000000 { fmt.eprintln("count must be 1..1000000"); os.exit(2) }
    vm := js.vm_create()
    defer js.vm_free(vm)
    vm.time_budget_ms = 0
    js.env_define(vm.global, "benchmarkCount", f64(count))
    fn := js.new_function(vm)
    fn.native = observe
    js.env_define(vm.global, "observeMemory", fn)
    source := `var last; for(var i=0;i<benchmarkCount;i++){last={value:'temporary-'+i};} observeMemory();`
    if scenario == "eval" {
        source = `var last;for(var i=0;i<benchmarkCount;i++){last=eval("({value:'generated'})");}observeMemory();`
    } else if scenario != "objects" { fmt.eprintln("scenario must be objects or eval"); os.exit(2) }
    start := time.tick_now()
    js.vm_run(vm, source)
    elapsed := time.duration_milliseconds(time.tick_since(start))
    good := vm.uncaught_total == 0
    collected := js.vm_collect(vm)
    fmt.print("{")
    fmt.printf(`"scenario":"%s","count":%d,"ok":%t,"objectsDuringTask":%d,"stringsDuringTask":%d,"stringBytesDuringTask":%d,"sourceBytesDuringTask":%d,"astsDuringTask":%d,"scriptsDuringTask":%d,"collectedAtHost":%t,"objectsAfterHostCollection":%d,"stringsAfterHostCollection":%d,"astsAfterHostCollection":%d,"elapsedMs":%.3f`,
        scenario, count, good, sample.objects, sample.strings, sample.string_bytes,
        sample.source_bytes, sample.asts, sample.scripts, collected,
        len(vm.all_objects), len(vm.owned_strings), len(vm.all_asts), elapsed)
    fmt.println("}")
    if !good do os.exit(1)
}
