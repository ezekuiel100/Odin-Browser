package css

import "core:strings"

// Lexical value tokens, with original spans and a separate numeric/unit
// boundary. Structural consumers retain next_token's delimiter contract.
Value_Token_Kind :: enum { EOF, Space, Comment, Ident, Function, String, Number, Percentage, Dimension, Hash, At_Keyword, URL, Delim, Bad }
Value_Token :: struct { kind: Value_Token_Kind, start,end,number_end: int }

// Split component values using lexical spans. Escaped commas, URL contents,
// strings, comments and nested blocks cannot become list separators.
value_components :: proc(source: string,separator: u8=0) -> []string {
    out:=make([dynamic]string,context.temp_allocator)
    l:=Tokenizer{source=source}
    start:=separator==0 ? -1 : 0
    for {
        t:=next_value_token(&l)
        if t.kind==.EOF do break
        space:=t.kind==.Space || t.kind==.Comment
        split:=separator==0 ? space : t.kind==.Delim && source[t.start]==separator
        if split {
            if start>=0 do append(&out,strings.trim_space(source[start:t.start]))
            start=separator==0 ? -1 : t.end
            continue
        }
        if start<0 do start=t.start
        open:=-1
        if t.kind==.Function { open=t.end-1 }
        else if t.kind==.Delim && token_close(source[t.start])!=0 { open=t.start }
        if open>=0 {
            end:=token_group_end(source,open)
            if end<0 do break
            l.pos=end+1
        }
    }
    if start>=0 do append(&out,strings.trim_space(source[start:]))
    return out[:]
}

value_number_end :: proc(s: string,start: int) -> int {
    i:=start
    if i<len(s) && (s[i]=='+' || s[i]=='-') do i+=1
    for i<len(s) && s[i]>='0' && s[i]<='9' do i+=1
    if i+1<len(s) && s[i]=='.' && s[i+1]>='0' && s[i+1]<='9' {
        i+=1
        for i<len(s) && s[i]>='0' && s[i]<='9' do i+=1
    }
    if i<len(s) && (s[i]=='e' || s[i]=='E') {
        j:=i+1
        if j<len(s) && (s[j]=='+' || s[j]=='-') do j+=1
        digits:=j
        for j<len(s) && s[j]>='0' && s[j]<='9' do j+=1
        if j>digits do i=j
    }
    return i
}

token_ident_start :: proc(s: string,i: int) -> bool {
    if i>=len(s) do return false
    c:=s[i]
    if c=='\\' { _,_,ok:=consume_escape(s,i); return ok }
    if c=='-' { return i+1<len(s) && (s[i+1]=='-' || token_ident_start(s,i+1)) }
    return c>=128 || c=='_' || (c>='a' && c<='z') || (c>='A' && c<='Z')
}

next_value_token :: proc(l: ^Tokenizer) -> Value_Token {
    s,start:=l.source,l.pos
    if start>=len(s) do return {kind=.EOF,start=start,end=start}
    c:=s[start]
    numeric:=c>='0' && c<='9'
    at:=start
    if c=='+' || c=='-' do at+=1
    if at<len(s) && s[at]>='0' && s[at]<='9' do numeric=true
    if at+1<len(s) && s[at]=='.' && s[at+1]>='0' && s[at+1]<='9' do numeric=true
    if numeric {
        end:=value_number_end(s,start)
        l.pos=end
        kind:=Value_Token_Kind.Number
        if end<len(s) && s[end]=='%' { kind=.Percentage; l.pos+=1 }
        else if token_ident_start(s,end) { kind=.Dimension; _=next_token(l) }
        return {kind,start,l.pos,end}
    }
    if (c=='#' || c=='@') && start+1<len(s) && (token_ident_start(s,start+1) || (c=='#' && token_name_byte(s[start+1]))) {
        l.pos+=1; _=next_token(l)
        return {kind=c=='#' ? .Hash : .At_Keyword,start=start,end=l.pos}
    }
    t:=next_token(l)
    kind:=Value_Token_Kind.Delim
    switch t.kind {
    case .EOF: kind=.EOF
    case .Space: kind=.Space
    case .Comment: kind=.Comment
    case .String: kind=.String
    case .Bad: kind=.Bad
    case .Name:
        if !token_ident_start(s,start) { kind=.Delim; l.pos=start+1; break }
        kind=.Ident
        if l.pos<len(s) && s[l.pos]=='(' {
            kind=.Function
            // Quoted url() remains a function followed by a string token.
            if strings.equal_fold(declaration_text(s[start:l.pos]),"url") {
                i:=l.pos+1
                for i<len(s) && is_space(s[i]) do i+=1
                if i>=len(s) || (s[i]!='"' && s[i]!='\'') {
                    kind=.Bad
                    for i<len(s) {
                        ch:=s[i]
                        if ch==')' { kind=.URL; i+=1; break }
                        if is_space(ch) {
                            for i<len(s) && is_space(s[i]) do i+=1
                            if i<len(s) && s[i]==')' { kind=.URL; i+=1 }
                            break
                        }
                        if ch=='"' || ch=='\'' || ch=='(' || ch<32 || ch==127 do break
                        if ch=='\\' { _,end,ok:=consume_escape(s,i); if !ok do break; i=end }
                        else { i+=1 }
                    }
                    l.pos=i
                    return {kind=kind,start=start,end=l.pos}
                }
            }
            l.pos+=1
        }
    case .Delim:
    }
    return {kind=kind,start=start,end=l.pos}
}

property_initial_independent :: proc(value: string) -> bool {
    l:=Tokenizer{source=value}
    for {
        t:=next_value_token(&l)
        if t.kind==.EOF do return true
        if t.kind==.Bad do return false
        if t.kind==.Dimension {
            unit:=strings.to_lower(declaration_text(value[t.number_end:t.end]),context.temp_allocator)
            for relative in ([]string{"em","rem","ex","rex","ch","rch","lh","rlh","cap","rcap","ic","ric"}) do if unit==relative do return false
        }
        if t.kind==.Ident && strings.equal_fold(declaration_text(value[t.start:t.end]),"currentcolor") do return false
        if t.kind==.Function {
            name:=strings.to_lower(declaration_text(value[t.start:t.end-1]),context.temp_allocator)
            if name=="var" || name=="env" || name=="attr" do return false
        }
    }
}
