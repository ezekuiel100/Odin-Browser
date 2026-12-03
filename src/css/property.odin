package css

import "core:strings"

// A syntax component is a supported data type or a literal identifier, with
// an optional list multiplier. Alternatives are separated by a single '|'.
g_property_type_valid: proc(kind,value: string) -> bool

property_syntax_valid :: proc(raw_syntax: string) -> bool {
    syntax:=strings.trim_space(raw_syntax)
    if syntax=="*" do return true
    if syntax=="" do return false
    for raw in strings.split(syntax,"|",context.temp_allocator) {
        part:=strings.trim_space(raw)
        if part=="" do return false
        multiplied:=part[len(part)-1]=='+' || part[len(part)-1]=='#'
        if multiplied {
            part=part[:len(part)-1]
            if part!=strings.trim_space(part) || part=="<transform-list>" do return false
        }
        if part=="" do return false
        if part[0]=='<' {
            known:=false
            for kind in ([]string{"<length>","<number>","<percentage>","<length-percentage>","<color>","<image>","<url>","<integer>","<angle>","<time>","<resolution>","<transform-function>","<transform-list>","<custom-ident>"}) do if part==kind do known=true
            if !known do return false
        } else {
            l:=Tokenizer{source=part}; t:=next_token(&l)
            if t.kind!=.Name || t.end!=len(part) || !token_ident_start(part,0) do return false
            decoded:=strings.to_lower(declaration_text(part),context.temp_allocator)
            for reserved in ([]string{"default","initial","inherit","unset","revert","revert-layer"}) do if decoded==reserved do return false
            if part[0]>='0' && part[0]<='9' do return false
        }
    }
    return true
}

property_value_matches :: proc(raw_syntax,raw_value: string) -> bool {
    syntax:=strings.trim_space(raw_syntax)
    if !property_syntax_valid(syntax) do return false
    if raw_value==VARIABLE_INVALID do return false
    if syntax=="*" do return tokens_balanced(raw_value)
    value:=strings.trim_space(declaration_text(raw_value))
    for raw in strings.split(syntax,"|",context.temp_allocator) {
        part:=strings.trim_space(raw)
        multiplier:u8
        if part[len(part)-1]=='+' || part[len(part)-1]=='#' { multiplier=part[len(part)-1]; part=strings.trim_space(part[:len(part)-1]) }
        items:=make([dynamic]string,context.temp_allocator)
        l:=Tokenizer{source=value}
        start:=0
        if multiplier!=0 {
            for {
                t:=next_token(&l)
                if t.kind==.EOF { append(&items,strings.trim_space(value[start:])); break }
                if t.kind==.Delim && token_close(t.delim)!=0 { end:=token_group_end(value,t.start); if end<0 do return false; l.pos=end+1; continue }
                if (multiplier=='#' && t.kind==.Delim && t.delim==',') || (multiplier=='+' && t.kind==.Space) {
                    item:=strings.trim_space(value[start:t.start])
                    if item!="" || multiplier=='#' do append(&items,item)
                    start=t.end
                }
            }
        } else { append(&items,strings.trim_space(value)) }
        matches:=len(items)>0
        for item in items {
            if item=="" { matches=false; break }
            if part[0]=='<' {
                if g_property_type_valid==nil || !g_property_type_valid(part,item) do matches=false
            } else if item!=declaration_text(part) { matches=false }
        }
        if matches do return true
    }
    return false
}
