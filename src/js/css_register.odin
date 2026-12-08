package js

import "core:strings"
import css "../css"
import dom "../dom"

// Document-owned registrations survive script turns, and disappear on navigation.
css_register_native :: proc(vm: ^Interp,this: Value,args: []Value) -> Value {
    definition:=arg(args,0)
    if is_primitive(definition) || is_nullish(definition) {
        throw_type_error(vm,"CSS.registerProperty requires a definition")
        return nil
    }
    // WebIDL dictionary members are read in lexicographic order, including getters.
    inherits:=get_member(vm,definition,"inherits")
    if vm.throwing do return nil
    if inherits==nil { throw_type_error(vm,"CSS.registerProperty requires inherits"); return nil }
    initial:=get_member(vm,definition,"initialValue")
    if vm.throwing do return nil
    value:=css.VARIABLE_INVALID
    if initial!=nil do value=css_str_registration(vm,initial)
    if vm.throwing do return nil
    name_value:=get_member(vm,definition,"name")
    if vm.throwing do return nil
    if name_value==nil { throw_type_error(vm,"CSS.registerProperty requires name"); return nil }
    name:=css_str_registration(vm,name_value)
    if vm.throwing do return nil
    syntax_value:=get_member(vm,definition,"syntax")
    if vm.throwing do return nil
    syntax:="*"
    if syntax_value!=nil do syntax=css_str_registration(vm,syntax_value)
    syntax=strings.trim_space(syntax)
    if vm.throwing do return nil
    root:=cast(^dom.Node)vm.document_node
    if !css.variable_name_valid(name) {
        vm.thrown=mk_error(vm,"SyntaxError","Invalid custom property name"); vm.throwing=true; return nil
    }
    if root!=nil {
        for r in root.property_registrations do if r.name==name {
            vm.thrown=mk_error(vm,"InvalidModificationError","Property is already registered"); vm.throwing=true; return nil
        }
    }
    if !css.property_syntax_valid(syntax) ||
       (syntax!="*" && (value==css.VARIABLE_INVALID || !css.property_value_matches(syntax,value) || !css.property_initial_independent(value))) ||
       (value!=css.VARIABLE_INVALID && (!css.tokens_balanced(value) ||
           css.token_index_top(value,';')>=0 || css.token_index_top(value,'!')>=0)) {
        vm.thrown=mk_error(vm,"SyntaxError","Invalid property syntax or initialValue"); vm.throwing=true; return nil
    }
    if root==nil { vm.thrown=mk_error(vm,"InvalidStateError","No associated document"); vm.throwing=true; return nil }
    append(&root.property_registrations,dom.Property_Registration{strings.clone(name),strings.clone(syntax),strings.clone(value),truthy(inherits)})
    return nil
}

css_str_registration :: proc(vm: ^Interp,value: Value) -> string {
    b:=strings.builder_make(context.temp_allocator)
    write_text_spec(&b,vm,value)
    return strings.to_string(b)
}
