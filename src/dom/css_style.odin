package dom

import "core:strings"

// Pending longhands retain the original shorthand until computed-value time.
// These strings are owned by the node, independently of the style attribute.
Style_Declaration :: struct { name, value, shorthand: string, important: bool }
Property_Registration :: struct { name, syntax, initial: string, inherits: bool }

clear_style_block :: proc(n: ^Node) {
    for d in n.style_block { delete(d.name); delete(d.value); delete(d.shorthand) }
    delete(n.style_block)
    n.style_block=nil; n.style_block_valid=false
}

store_style_block :: proc(n: ^Node, entries: []Style_Declaration) {
    clear_style_block(n)
    for d in entries do append(&n.style_block, Style_Declaration{
        strings.clone(d.name),strings.clone(d.value),strings.clone(d.shorthand),d.important})
    n.style_block_valid=true
}

free_registrations :: proc(n: ^Node) {
    for d in n.property_registrations { delete(d.name); delete(d.syntax); delete(d.initial) }
    delete(n.property_registrations)
}

style_state_fingerprint :: proc(n: ^Node) -> u64 {
    h:u64
    for d in n.style_block {
        h=(h ~ fp_str(d.name) ~ fp_str(d.value) ~ fp_str(d.shorthand) ~ u64(d.important))*FP_PRIME
    }
    for r in n.property_registrations {
        h=(h ~ fp_str(r.name) ~ fp_str(r.syntax) ~ fp_str(r.initial) ~ u64(r.inherits))*FP_PRIME
    }
    return h
}
