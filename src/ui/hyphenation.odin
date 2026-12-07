package ui

import "core:strings"

// A soft hyphen remains in source text for DOM range offsets. It contributes
// neither ink nor advance unless this fragment ends at a selected opportunity.
hyphen_display :: proc(text: string, hyphenated: bool) -> string {
    if !strings.contains(text,"\u00ad") && !hyphenated do return text
    result,_:=strings.replace_all(text,"\u00ad","",context.temp_allocator)
    if hyphenated do result=strings.concatenate({result,"-"},context.temp_allocator)
    return result
}

hyphen_prefix :: proc(item: Inline_Item, available: f32) -> (cut: int, width: f32) {
    if item.hyphens==.None || item.nowrap || item.break_all do return
    for r,i in item.text {
        if r!=0xad || i==0 || i+2>=len(item.text) do continue
        probe:=item; probe.text=item.text[:i+2]; probe.text_w=0; probe.hyphenated=true
        w:=word_width(&probe)
        if w<=available+WRAP_EPS { cut=i+2; width=w }
    }
    return
}

hyphen_min_width :: proc(item: Inline_Item) -> f32 {
    start:=0
    width:f32
    for r,i in item.text {
        if r!=0xad || i==0 || i+2>=len(item.text) do continue
        probe:=item; probe.text=item.text[start:i+2]; probe.text_w=0; probe.hyphenated=true
        width=max(width,word_width(&probe)); start=i+2
    }
    probe:=item; probe.text=item.text[start:]; probe.text_w=0; probe.hyphenated=false
    return max(width,word_width(&probe))
}
