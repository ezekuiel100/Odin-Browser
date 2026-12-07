package ui

import "core:fmt"
import "core:math"
import "core:strings"

// Inline storage keeps computed styles and layout fragments independently owned.
FONT_SETTINGS_MAX :: 16
Font_Setting :: struct { tag: u32, value: f32 }
Font_Settings :: struct { entries: [FONT_SETTINGS_MAX]Font_Setting, n: int }

parse_font_settings :: proc(value: string, variation: bool) -> (Font_Settings, bool) {
    v := strings.trim_space(value)
    result: Font_Settings
    if strings.equal_fold(v,"normal") do return result,true
    parts := css_value_commas(v)
    if len(parts)==0 do return {},false
    for part in parts {
        fields:=split_top_level(part)
        if len(fields)<1 || len(fields)>2 do return {},false
        s:=fields[0]
        if len(s)!=6 || (s[0]!='"' && s[0]!='\'') || s[5]!=s[0] do return {},false
        tag:u32
        for c in s[1:5] {
            if c<0x20 || c>0x7e do return {},false
            tag=tag<<8|u32(c)
        }
        number:f32=1
        if len(fields)==2 {
            f:=fields[1]
            if !variation && strings.equal_fold(f,"on") do number=1
            else if !variation && strings.equal_fold(f,"off") do number=0
            else {
                n,ok:=css_number(f)
                if !ok || math.is_nan(n) || math.is_inf(n) || abs(n)>3.4028234e38 do return {},false
                if !variation && (n<0 || math.floor(n)!=n) do return {},false
                number=f32(n)
            }
        } else if variation do return {},false
        // Last occurrence wins, then sort by tag for a stable cache identity.
        found:=false
        for &e in result.entries[:result.n] do if e.tag==tag { e.value=number; found=true; break }
        if !found {
            if result.n==FONT_SETTINGS_MAX do return {},false
            result.entries[result.n]={tag,number}; result.n+=1
        }
    }
    for i in 1..<result.n {
        e:=result.entries[i]; j:=i
        for j>0 && result.entries[j-1].tag>e.tag { result.entries[j]=result.entries[j-1]; j-=1 }
        result.entries[j]=e
    }
    return result,true
}

font_settings_css :: proc(settings: Font_Settings) -> string {
    if settings.n==0 do return "normal"
    parts:=make([dynamic]string,context.temp_allocator)
    for i in 0..<settings.n {
        e := settings.entries[i]
        tag:=[4]u8{u8(e.tag>>24),u8(e.tag>>16),u8(e.tag>>8),u8(e.tag)}
        append(&parts,fmt.tprintf("%q %g",string(tag[:]),e.value))
    }
    return strings.join(parts[:],", ",context.temp_allocator)
}

font_effective_kerning :: proc(mode: Font_Kerning, features: Font_Settings) -> Font_Kerning {
    for i in 0..<features.n do if features.entries[i].tag==0x6b65726e do return features.entries[i].value==0 ? .None : .Normal
    return mode
}

Hyphens :: enum u8 { Manual, None, Auto }
