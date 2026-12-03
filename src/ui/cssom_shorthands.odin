package ui

import "core:strings"
import css "../css"
import js "../js"

// CSSOM keeps logical properties logical: expansion is independent of the
// element's current writing mode and does not compute relative units.
cssom_expand :: proc(prop,value: string, out: ^[dynamic]CSS_Atom, depth:=0) {
    if depth>12 do return
    children:=cascade_children(prop)
    if children=="" { append(out,CSS_Atom{prop,value}); return }
    names:=strings.fields(children,context.temp_allocator)
    if css_value_keyword(value,"initial inherit unset revert revert-layer") || css_value_substitution(value) {
        for name in names do cssom_expand(name,value,out,depth+1)
        return
    }
    values:=cascade_shorthand(prop,value,names)
    for name,i in names do cssom_expand(name,values[i],out,depth+1)
}

cssom_values :: proc(source: string) -> map[string]string {
    order:[]css.Decl_Position
    decls:=css.parse_decls(source,context.temp_allocator,&order)
    result:=make(map[string]string,context.temp_allocator)
    for d in order {
        value,important:=css.split_important(decls[d.name])
        atoms:=make([dynamic]CSS_Atom,context.temp_allocator)
        cssom_expand(d.name,value,&atoms)
        for atom in atoms {
            _,previous_important:=css.split_important(result[atom.name])
            if previous_important && !important do continue
            result[atom.name]=important ? strings.concatenate({atom.value," !important"},context.temp_allocator) : atom.value
        }
    }
    return result
}

cssom_get :: proc(source,prop: string) -> (string,bool) {
    values:=cssom_values(source)
    if cascade_children(prop)=="" {
        value,important:=css.split_important(values[prop])
        if css_value_substitution(value) {
            declared:=css.parse_decls(source,context.temp_allocator)
            own,_:=css.split_important(declared[prop])
            if own!=value do return "",false
        }
        return value,important
    }
    atoms:=make([dynamic]CSS_Atom,context.temp_allocator)
    cssom_expand(prop,"initial",&atoms)
    parts:=make([dynamic]string,context.temp_allocator)
    important:=false
    for atom,i in atoms {
        raw,found:=values[atom.name]
        if !found do return "",false
        value,priority:=css.split_important(raw)
        if i==0 { important=priority } else if priority!=important { return "",false }
        append(&parts,value)
    }
    // Preserve an authored spelling only while all of its components agree.
    decls:=css.parse_decls(source,context.temp_allocator)
    original,_:=css.split_important(decls[prop])
    if original!="" {
        check:=make([dynamic]CSS_Atom,context.temp_allocator)
        cssom_expand(prop,original,&check)
        same:=len(check)==len(parts)
        for atom,i in check do if i>=len(parts) || atom.value!=parts[i] do same=false
        if same do return original,important
    }
    for p in parts do if css_value_substitution(p) do return "",false
    all_same:=true
    for p in parts do if p!=parts[0] do all_same=false
    if all_same && css_value_keyword(parts[0],"initial inherit unset revert revert-layer") do return parts[0],important
    for p in parts do if css_value_keyword(p,"initial inherit unset revert revert-layer") do return "",false
    switch prop {
    case "margin","padding","inset","scroll-margin","scroll-padding","border-width","border-style","border-color":
        count:=4
        if parts[3]==parts[1] { count=3; if parts[2]==parts[0] { count=2; if parts[1]==parts[0] do count=1 } }
        return strings.join(parts[:count]," ",context.temp_allocator),important
    case "gap","overflow": return strings.join(parts[:all_same ? 1 : 2]," ",context.temp_allocator),important
    case "grid-row","grid-column","grid-area": return strings.join(parts[:]," / ",context.temp_allocator),important
    case "border-image": return strings.concatenate({parts[0]," ",parts[1]," / ",parts[2]," / ",parts[3]," ",parts[4]},context.temp_allocator),important
    case "grid-template": return cssom_grid_template(parts[:]),important
    case "grid":
        if parts[3]=="row" && parts[4]=="auto" && parts[5]=="auto" do return cssom_grid_template(parts[:3]),important
        if parts[2]!="none" do return "",false
        dense:=strings.contains(parts[3],"dense") ? " dense" : ""
        if strings.has_prefix(parts[3],"row") && parts[0]=="none" && parts[5]=="auto" {
            return strings.concatenate({"auto-flow",dense," ",parts[4]," / ",parts[1]},context.temp_allocator),important
        }
        if strings.has_prefix(parts[3],"column") && parts[1]=="none" && parts[4]=="auto" {
            return strings.concatenate({parts[0]," / auto-flow",dense," ",parts[5]},context.temp_allocator),important
        }
    case "mask","background": return cssom_background(prop,parts[:]),important
    case "flex","flex-flow","columns","outline","column-rule","border-top","border-right","border-bottom","border-left": return strings.join(parts[:]," ",context.temp_allocator),important
    }
    return "",false
}

cssom_grid_template :: proc(parts: []string) -> string {
    if parts[2]=="none" {
        if parts[0]=="none" && parts[1]=="none" do return "none"
        return strings.concatenate({parts[0]," / ",parts[1]},context.temp_allocator)
    }
    areas:=split_top_level(parts[2])
    tracks:=split_top_level(parts[0])
    if len(areas)!=len(tracks) do return ""
    rows:=make([dynamic]string,context.temp_allocator)
    for area,i in areas do append(&rows,strings.concatenate({area," ",tracks[i]},context.temp_allocator))
    return strings.concatenate({strings.join(rows[:]," ",context.temp_allocator)," / ",parts[1]},context.temp_allocator)
}

cssom_background :: proc(prop: string,parts: []string) -> string {
    mask:=prop=="mask"
    lists:=make([][]string,len(parts),context.temp_allocator)
    count:=0
    for part,i in parts {
        lists[i]=css_value_commas(part)
        if !mask && i==0 do continue
        if count==0 { count=len(lists[i]) } else if len(lists[i])!=count { return "" }
    }
    layers:=make([dynamic]string,context.temp_allocator)
    for i in 0..<count {
        image:=lists[mask ? 0 : 1][i]
        size:=lists[mask ? 1 : 2][i]
        position:=lists[mask ? 2 : 3][i]
        repeat:=lists[mask ? 3 : 4][i]
        extras:=mask ? strings.concatenate({lists[4][i]," ",lists[7][i]},context.temp_allocator) : lists[7][i]
        color:=!mask && i==count-1 ? strings.concatenate({" ",parts[0]},context.temp_allocator) : ""
        append(&layers,strings.concatenate({image," ",position," / ",size," ",repeat," ",lists[5][i]," ",lists[6][i]," ",extras,color},context.temp_allocator))
    }
    result:=strings.join(layers[:],", ",context.temp_allocator)
    if !css_declaration_valid(prop,result) do return ""
    return result
}

cssom_set :: proc(source,prop,value: string) -> (string,bool) {
    target:=make([dynamic]CSS_Atom,context.temp_allocator)
    cssom_expand(prop,"initial",&target)
    names:=make(map[string]bool,context.temp_allocator)
    for atom in target do names[atom.name]=true
    order:[]css.Decl_Position
    decls:=css.parse_decls(source,context.temp_allocator,&order)
    result:=strings.builder_make(context.temp_allocator)
    changed:=false
    for d in order {
        raw,important:=css.split_important(decls[d.name])
        atoms:=make([dynamic]CSS_Atom,context.temp_allocator)
        cssom_expand(d.name,raw,&atoms)
        overlap:=false
        for atom in atoms do if names[atom.name] do overlap=true
        if !overlap {
            if strings.builder_len(result)>0 do strings.write_string(&result,"; ")
            strings.write_string(&result,strings.concatenate({d.name,": ",decls[d.name]},context.temp_allocator))
            continue
        }
        if d.name!=prop do changed=true
        for atom in atoms {
            if names[atom.name] do continue
            if strings.builder_len(result)>0 do strings.write_string(&result,"; ")
            strings.write_string(&result,strings.concatenate({atom.name,": ",atom.value,important ? " !important" : ""},context.temp_allocator))
        }
    }
    if !changed do return "",false
    if value!="" {
        if strings.builder_len(result)>0 do strings.write_string(&result,"; ")
        strings.write_string(&result,strings.concatenate({prop,": ",value},context.temp_allocator))
    }
    return strings.to_string(result),true
}

@(init)
install_cssom_shorthands :: proc "contextless" () {
    js.g_cssom_get=cssom_get
    js.g_cssom_set=cssom_set
}
