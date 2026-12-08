package ui

import "core:strings"
import css "../css"
import js "../js"
import dom "../dom"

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

cssom_entries :: proc(node: ^dom.Node) -> []dom.Style_Declaration {
    if node.style_block_valid do return node.style_block[:]
    order:[]css.Decl_Position
    decls:=css.parse_decls(node.attrs["style"],context.temp_allocator,&order)
    result:=make([dynamic]dom.Style_Declaration,context.temp_allocator)
    positions:=make(map[string]int,context.temp_allocator)
    for d in order {
        value,important:=css.split_important(decls[d.name])
        atoms:=make([dynamic]CSS_Atom,context.temp_allocator)
        cssom_expand(d.name,value,&atoms)
        pending:=cascade_children(d.name)!="" && css_value_substitution(value)
        for atom in atoms {
            entry:=dom.Style_Declaration{atom.name,atom.value,pending ? d.name : "",important}
            if i,found:=positions[atom.name]; found {
                if result[i].important && !important do continue
                result[i].name=""
            }
            positions[atom.name]=len(result); append(&result,entry)
        }
    }
    for i:=len(result)-1;i>=0;i-=1 do if result[i].name=="" do ordered_remove(&result,i)
    return result[:]
}

cssom_get :: proc(node: ^dom.Node,prop: string) -> (string,bool) {
    values:=make(map[string]dom.Style_Declaration,context.temp_allocator)
    for d in cssom_entries(node) do values[d.name]=d
    if cascade_children(prop)=="" {
        d:=values[prop]
        return d.shorthand!="" ? "" : d.value,d.important
    }
    atoms:=make([dynamic]CSS_Atom,context.temp_allocator)
    cssom_expand(prop,"initial",&atoms)
    parts:=make([dynamic]string,context.temp_allocator)
    important:=false
    pending,origin:="",""
    same_pending:=true
    for atom,i in atoms {
        d,found:=values[atom.name]
        if !found do return "",false
        if i==0 { important=d.important; pending=d.value; origin=d.shorthand }
        else if d.important!=important { return "",false }
        if d.shorthand!=origin || (origin!="" && d.value!=pending) do same_pending=false
        append(&parts,d.value)
    }
    if !same_pending do return "",important
    if origin!="" { return origin==prop ? pending : "",important }
    authored:=css.parse_decls(node.attrs["style"],context.temp_allocator)
    original,_:=css.split_important(authored[prop])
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
    case "font":
        if parts[5]!="auto" || parts[8]!="normal" || parts[9]!="normal" do return "",false
        result:=strings.concatenate({parts[0]," ",parts[6]," ",parts[1]," ",parts[7]," ",parts[2]," / ",parts[3]," ",parts[4]},context.temp_allocator)
        if !css_declaration_valid(prop,result) do return "",false
        return result,important
    case "animation","transition": return cssom_motion(prop,parts[:]),important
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

cssom_motion :: proc(prop: string,parts: []string) -> string {
    lists:=make([][]string,len(parts),context.temp_allocator)
    count:=0
    for part,i in parts {
        lists[i]=css_value_commas(part)
        if i==0 { count=len(lists[i]) } else if len(lists[i])!=count { return "" }
    }
    result:=make([dynamic]string,context.temp_allocator)
    for i in 0..<count {
        // Name last; explicit defaults disambiguate names such as 'ease'.
        order:=prop=="animation" ? []int{1,3,2,4,5,6,7,0} : []int{0,1,3,2}
        words:=make([dynamic]string,context.temp_allocator)
        for j in order do append(&words,lists[j][i])
        append(&result,strings.join(words[:]," ",context.temp_allocator))
    }
    value:=strings.join(result[:],", ",context.temp_allocator)
    if !css_declaration_valid(prop,value) do return ""
    return value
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

// Always build a temporary, independent list: setAttribute invalidates the
// previous block before the JS bridge stores the newly edited declarations.
cssom_set :: proc(node: ^dom.Node,prop,value: string) -> (string,[]dom.Style_Declaration) {
    target:=make([dynamic]CSS_Atom,context.temp_allocator)
    raw,important:=css.split_important(value)
    cssom_expand(prop,value=="" ? "initial" : raw,&target)
    names:=make(map[string]bool,context.temp_allocator)
    for atom in target do names[atom.name]=true
    entries:=make([dynamic]dom.Style_Declaration,context.temp_allocator)
    for d in cssom_entries(node) {
        if names[d.name] do continue
        append(&entries,dom.Style_Declaration{strings.clone(d.name,context.temp_allocator),strings.clone(d.value,context.temp_allocator),strings.clone(d.shorthand,context.temp_allocator),d.important})
    }
    if value!="" {
        pending:=cascade_children(prop)!="" && css_value_substitution(raw)
        for atom in target do append(&entries,dom.Style_Declaration{atom.name,atom.value,pending ? prop : "",important})
    }
    b:=strings.builder_make(context.temp_allocator)
    emitted:=make(map[string]bool,context.temp_allocator)
    for d in entries {
        name,text:=d.name,d.value
        if d.shorthand!="" {
            // Serialize a complete pending group using its authored shorthand.
            temp:=dom.Node{style_block=entries,style_block_valid=true}
            combined,_:=cssom_get(&temp,d.shorthand)
            if combined!="" { name,text=d.shorthand,combined }
            else { text="" }
        }
        if emitted[name] do continue
        emitted[name]=true
        if strings.builder_len(b)>0 do strings.write_string(&b,"; ")
        strings.write_string(&b,strings.concatenate({name,": ",text,d.important ? " !important" : ""},context.temp_allocator))
    }
    return strings.to_string(b),entries[:]
}

@(init)
install_cssom_shorthands :: proc "contextless" () {
    js.g_cssom_get=cssom_get
    js.g_cssom_set=cssom_set
}
