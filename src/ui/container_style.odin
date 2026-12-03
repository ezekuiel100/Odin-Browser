package ui

import "core:strings"
import "core:reflect"
import "core:fmt"
import "core:math"
import css "../css"
import dom "../dom"

cq_registered_equal :: proc(syntax, a, b: string, c: Computed) -> bool {
    if cq_tokens_equal(a,b) do return true
    for raw in strings.split(syntax,"|",context.temp_allocator) {
        kind := strings.trim_space(raw)
        if strings.has_suffix(kind,"+") || strings.has_suffix(kind,"#") {
            list_a, list_b: []string
            if strings.has_suffix(kind,"#") { list_a=css_value_commas(a); list_b=css_value_commas(b) }
            else { list_a=split_top_level(a); list_b=split_top_level(b) }
            if len(list_a)!=len(list_b) do continue
            equal:=true
            for value,i in list_a do if !cq_registered_equal(kind[:len(kind)-1],value,list_b[i],c) { equal=false; break }
            if equal do return true
            continue
        }
        if !css_registered_type(kind,a) || !css_registered_type(kind,b) do continue
        switch kind {
        case "<length>","<length-percentage>":
            old:=g_length_font; metrics:=c; g_length_font=&metrics
            x,xp,xok:=parse_len_linear(a,c.font_size,g_viewport_w,g_viewport_h)
            y,yp,yok:=parse_len_linear(b,c.font_size,g_viewport_w,g_viewport_h)
            g_length_font=old
            if xok && yok && cq_number_equal(f64(x),f64(y)) && cq_number_equal(f64(xp),f64(yp)) do return true
        case "<color>":
            x,xok:=css.parse_color(a); y,yok:=css.parse_color(b)
            if xok && yok && x==y do return true
        case "<number>","<integer>":
            x,xok:=css_number(a); y,yok:=css_number(b)
            if xok && yok && x==y do return true
        case "<angle>","<time>","<resolution>","<percentage>":
            x,xok:=cq_typed_number(kind,a); y,yok:=cq_typed_number(kind,b)
            if xok && yok && cq_number_equal(x,y) do return true
        }
    }
    return false
}

cq_number_equal :: proc(a,b:f64) -> bool { return math.abs(a-b)<=1e-6*max(1,math.abs(a),math.abs(b)) }

cq_typed_number :: proc(kind,value:string) -> (f64,bool) {
    v:=strings.to_lower(strings.trim_space(value),context.temp_allocator)
    end:=css.scan_number_end(v,0,true)
    if end==0 do return 0,false
    number,ok:=css_number(v[:end]); if !ok do return 0,false
    unit:=v[end:]
    switch kind {
    case "<percentage>": return number,unit=="%"
    case "<time>":
        if unit=="s" do return number,true
        return number/1000,unit=="ms"
    case "<angle>":
        switch unit { case "deg":return number,true; case "grad":return number*0.9,true; case "turn":return number*360,true; case "rad":return number*180/math.PI,true }
    case "<resolution>":
        switch unit { case "dppx","x":return number,true; case "dpi":return number/96,true; case "dpcm":return number*2.54/96,true }
    }
    return 0,false
}

cq_property_equal :: proc(a,b: ^Computed, prop:string) -> (bool,bool) {
    left,right: Computed
    if !css_wide_copy(&left,a,prop) || !css_wide_copy(&right,b,prop) do return false,false
    // Author-presence flags do not change computed color/font values.
    left.has_color=false; right.has_color=false
    if prop=="background-color" {
        if !left.has_bg do left.bg=COLOR_TRANSPARENT
        if !right.has_bg do right.bg=COLOR_TRANSPARENT
        left.has_bg=false; right.has_bg=false
    }
    left.has_font_size=false; right.has_font_size=false
    left.has_font_family=false; right.has_font_family=false
    left.deco_set=false; right.deco_set=false
    return reflect.equal(left,right,true),true
}

cq_property_test :: proc(n:css.Container_Node,node:^dom.Node,vars:map[string]string) -> CQ_Truth {
    if node==nil || g_cq_styles==nil do return .Unknown
    prop:=strings.to_lower(n.value,context.temp_allocator)
    if !css_prop_is_known(prop) || css_prop_is_inert(prop) do return .Unknown
    actual,found:=g_cq_styles[node]; if !found do return .Unknown
    expected:=computed_initial()
    boolean:=n.cmp==.Boolean
    value:=n.value2
    if !boolean {
        substituted,ok:=css.substitute_vars(value,vars)
        if !ok || css_value_keyword(strings.to_lower(substituted,context.temp_allocator),"revert revert-layer") do return .False
        if !css_supports_decl(prop,substituted) do return .False
        // Probe through the same shorthand expansion and computed-value path.
        // Allocations belong to this style pass, never to a retained Computed.
        expected=actual
        saved_allocator:=context.allocator; context.allocator=context.temp_allocator
        saved_lh:=g_cur_lh_px
        decls:=make(map[string]string,context.temp_allocator)
        atoms:=make([dynamic]CSS_Atom,context.temp_allocator)
        cascade_expand(prop,substituted,actual.writing_mode,actual.direction,&atoms)
        for atom in atoms do decls[atom.name]=atom.value
        parent:=computed_initial()
        if inherited,ok:=g_cq_styles[node.parent]; ok do parent=inherited
        initial:=computed_initial()
        apply_decls(&expected,decls,vars,g_viewport_w,g_viewport_h,node,&parent,&initial)
        g_cur_lh_px=saved_lh; context.allocator=saved_allocator
    }
    atoms:=make([dynamic]CSS_Atom,context.temp_allocator)
    cascade_expand(prop,"initial",actual.writing_mode,actual.direction,&atoms)
    all_equal:=true
    for atom in atoms {
        equal,known:=cq_property_equal(&actual,&expected,atom.name)
        if !known do return .Unknown
        if !equal do all_equal=false
    }
    if boolean do all_equal=!all_equal
    return all_equal ? .True : .False
}

// Registered lengths inherit computed pixels, rather than re-evaluating em/rem
// against every descendant's font. Copy only when canonicalization changes it.
cq_compute_registered_env :: proc(vars:map[string]string,c:Computed) -> map[string]string {
    out:=vars; copied:=false
    for name,reg in g_registered_values {
        value,exists:=vars[name]
        if !exists || value==css.VARIABLE_INVALID || !css.property_value_matches(reg.syntax,value) do continue
        canonical:=cq_registered_canonical(reg.syntax,value,c)
        if canonical==value do continue
        if !copied {
            out=make(map[string]string,len(vars),context.temp_allocator)
            for key,val in vars do out[key]=val
            copied=true
        }
        out[name]=canonical
    }
    return out
}

cq_registered_canonical :: proc(syntax,value:string,c:Computed) -> string {
    for raw in strings.split(syntax,"|",context.temp_allocator) {
        kind:=strings.trim_space(raw)
        if !css.property_value_matches(kind,value) do continue
        if strings.has_suffix(kind,"+") || strings.has_suffix(kind,"#") {
            parts:[]string
            if strings.has_suffix(kind,"#") { parts=css_value_commas(value) } else { parts=split_top_level(value) }
            converted:=make([]string,len(parts),context.temp_allocator)
            for part,i in parts do converted[i]=cq_registered_canonical(kind[:len(kind)-1],part,c)
            return strings.join(converted,strings.has_suffix(kind,"#") ? ", " : " ",context.temp_allocator)
        }
        if kind=="<length>" && css_registered_type(kind,value) {
            px,ok:=container_length_parse(value,c)
            if ok do return fmt.tprintf("%.9gpx",px/f64(g_zoom))
        }
        if kind=="<length-percentage>" && css_registered_type(kind,value) {
            px,pct,ok:=parse_len_linear(value,c.font_size,g_viewport_w,g_viewport_h)
            if ok {
                if pct==0 do return fmt.tprintf("%.9gpx",px/g_zoom)
                if px==0 do return fmt.tprintf("%.9g%%",pct*100)
                return fmt.tprintf("calc(%.9gpx + %.9g%%)",px/g_zoom,pct*100)
            }
        }
    }
    return value
}
