package ui

import "core:strings"
import "core:strconv"
import css "../css"

Registered_Value :: struct { syntax,initial: string, inherits: bool }
g_registered_values: map[string]Registered_Value
g_registered_parent: map[string]string

css_registered_type :: proc(kind,value: string) -> bool {
    v:=strings.to_lower(value,context.temp_allocator)
    switch kind {
    case "<length>": return css_value_length(v,true,false)
    case "<length-percentage>": return css_value_length(v,true,true)
    case "<number>": _,ok:=css_number(v); return ok
    case "<integer>": _,ok:=strconv.parse_int(v); return ok
    case "<percentage>":
        if !strings.has_suffix(v,"%") do return false
        _,ok:=css_number(v[:len(v)-1]); return ok
    case "<angle>": return css_value_angle(v)
    case "<color>": return !css_value_keyword(v,"initial inherit unset revert revert-layer") && css_declaration_valid("color",v)
    case "<image>": return v!="none" && css_value_image(v)
    case "<url>": return strings.has_prefix(v,"url(") && css_value_image(v)
    case "<custom-ident>": return css_value_ident(v)
    case "<transform-function>": return v!="none" && css_value_transform(v) && css.token_group_end(v,strings.index_byte(v,'('))==len(v)-1
    case "<transform-list>": return v!="none" && css_value_transform(v)
    case "<time>","<resolution>":
        units:=kind=="<time>" ? []string{"ms","s"} : []string{"dppx","dpi","dpcm","x"}
        for unit in units {
            if strings.has_suffix(v,unit) { n,ok:=css_number(v[:len(v)-len(unit)]); return ok && (kind=="<time>" || n>=0) }
        }
    }
    return false
}

css_registered_validate :: proc(name,value: string) -> string {
    reg,found:=g_registered_values[name]
    if !found do return value
    if css.property_value_matches(reg.syntax,value) do return value
    if reg.inherits {
        if inherited,ok:=g_registered_parent[name]; ok do return inherited
    }
    return reg.initial
}
