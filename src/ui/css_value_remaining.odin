package ui

import "core:strings"
import css "../css"

css_value_filter :: proc(v: string) -> bool {
    if v == "none" do return true
    l := css.Tokenizer{source=v}
    count := 0
    for {
        t := css.next_token(&l)
        if t.kind == .EOF do return count > 0
        if t.kind == .Space || t.kind == .Comment do continue
        if t.kind != .Name || t.end >= len(v) || v[t.end] != '(' do return false
        end := css.token_group_end(v,t.end)
        if end < 0 do return false
        name, arg := v[t.start:t.end], strings.trim_space(v[t.end+1:end])
        switch name {
        case "url": if !css_value_image(v[t.start:end+1]) do return false
        case "blur": if arg != "" && !css_value_length(arg,false,false) do return false
        case "hue-rotate": if arg != "" && !css_value_angle(arg) do return false
        case "drop-shadow": if !css_value_shadow(arg,true) || len(css_value_commas(arg)) != 1 do return false
        case "brightness", "contrast", "grayscale", "invert", "opacity", "saturate", "sepia":
            if arg != "" {
                n := arg
                if strings.has_suffix(n,"%") do n = n[:len(n)-1]
                number, ok := css_number(n)
                if !ok || number < 0 do return false
            }
        case: return false
        }
        count += 1; l.pos = end+1
    }
}

css_value_border_image_part :: proc(prop,v: string) -> bool {
    parts := split_top_level(v)
    if len(parts) == 0 do return false
    if prop == "border-image-repeat" {
        if len(parts)>2 do return false
        for p in parts do if !css_value_keyword(p,"stretch repeat round space") do return false
        return true
    }
    count, fill := 0,false
    for p in parts {
        if p == "fill" && prop == "border-image-slice" {
            if fill do return false
            fill = true; continue
        }
        count += 1
        if prop == "border-image-width" && p == "auto" do continue
        n := p
        if strings.has_suffix(n,"%") && prop != "border-image-outset" do n = n[:len(n)-1]
        if number,ok := css_number(n); ok && number>=0 do continue
        if prop != "border-image-slice" && css_value_length(p,false,prop=="border-image-width") do continue
        return false
    }
    return count>=1 && count<=4
}

css_value_border_image :: proc(v: string) -> bool {
    groups := css_value_slashes(v)
    if len(groups)>3 do return false
    image, repeat := false,make([dynamic]string,context.temp_allocator)
    seen: [3]bool
    last := -1
    for group, i in groups {
        values := make([dynamic]string,context.temp_allocator)
        for p in split_top_level(group) {
            category:=css_value_image(p) ? 0 : (css_value_keyword(p,"stretch repeat round space") ? 1 : 2)
            if category!=last {
                if seen[category] do return false
                seen[category]=true; last=category
            }
            if css_value_image(p) {
                if image do return false
                image=true
            } else if css_value_keyword(p,"stretch repeat round space") { append(&repeat,p) }
            else { append(&values,p) }
        }
        if i==0 && len(values)==0 {
            if len(groups)>1 do return false
        } else if i==1 && len(values)==0 && len(groups)==3 {
            // The width may be omitted before the second slash.
        } else if !css_value_border_image_part(i==0 ? "border-image-slice" : (i==1 ? "border-image-width" : "border-image-outset"),strings.join(values[:]," ",context.temp_allocator)) { return false }
    }
    return len(repeat)==0 || css_value_border_image_part("border-image-repeat",strings.join(repeat[:]," ",context.temp_allocator))
}

css_value_mask :: proc(v: string) -> bool {
    for layer in css_value_commas(v) {
        groups := css_value_slashes(layer)
        if len(groups)>2 do return false
        image,mode,composite,clip := false,false,false,false
        boxes,repeats := 0,0
        repeat_single := false
        position := make([dynamic]string,context.temp_allocator)
        size := make([dynamic]string,context.temp_allocator)
        for group,gi in groups {
            reading_size := gi==1
            for p in split_top_level(group) {
                if reading_size && len(size)<2 && (p=="auto" || p=="cover" || p=="contain" || css_value_length(p)) { append(&size,p); continue }
                if reading_size && len(size)==0 do return false
                reading_size=false
                if css_value_image(p) { if image do return false; image=true }
                else if css_value_keyword(p,"match-source alpha luminance") { if mode do return false; mode=true }
                else if css_value_keyword(p,"add subtract intersect exclude") { if composite do return false; composite=true }
                else if p=="no-clip" { if clip do return false; clip=true }
                else if css_value_keyword(p,"border-box padding-box content-box fill-box stroke-box view-box") { boxes+=1; if boxes>2 do return false }
                else if css_value_keyword(p,"repeat no-repeat space round repeat-x repeat-y") {
                    single := p=="repeat-x" || p=="repeat-y"
                    if repeat_single || repeats>=2 || (single && repeats>0) do return false
                    repeats+=1; repeat_single=single
                } else { if gi==1 do return false; append(&position,p) }
            }
        }
        if layer=="" || (clip && boxes>1) do return false
        if len(position)>0 && !css_value_position(strings.join(position[:]," ",context.temp_allocator)) do return false
        if len(groups)==2 && (len(position)==0 || !css_value_bg_size(strings.join(size[:]," ",context.temp_allocator))) do return false
    }
    return true
}

css_value_remaining :: proc(prop,v: string) -> (bool,bool) {
    switch prop {
    case "filter","backdrop-filter": return css_value_filter(v),true
    case "border-image": return css_value_border_image(v),true
    case "border-image-source": return css_value_image(v),true
    case "border-image-slice","border-image-width","border-image-outset","border-image-repeat": return css_value_border_image_part(prop,v),true
    case "mask": return css_value_mask(v),true
    case "mask-origin","mask-clip","mask-mode","mask-composite","mask-type":
        choices := "border-box padding-box content-box fill-box stroke-box view-box"
        switch prop {
        case "mask-clip": choices="border-box padding-box content-box fill-box stroke-box view-box no-clip"
        case "mask-mode": choices="match-source alpha luminance"
        case "mask-type": choices="alpha luminance"
        case "mask-composite": choices="add subtract intersect exclude"
        }
        items:=css_value_commas(v)
        if prop=="mask-type" && len(items)!=1 do return false,true
        for p in items do if !css_value_keyword(p,choices) do return false,true
        return true,true
    case "grid":
        if css_value_grid_template(v) do return true,true
        groups:=css_value_slashes(v)
        if len(groups)!=2 do return false,true
        for side in 0..<2 {
            parts:=split_top_level(groups[side])
            tracks:=make([dynamic]string,context.temp_allocator)
            flow,dense:=false,false
            started_tracks:=false
            for p in parts {
                if p=="auto-flow" { if flow || started_tracks do return false,true; flow=true }
                else if p=="dense" { if dense || started_tracks do return false,true; dense=true }
                else { started_tracks=true; append(&tracks,p) }
            }
            if !flow do continue
            other:=groups[1-side]
            return css_value_grid_tracks(other) && (len(tracks)==0 || css_value_grid_tracks(strings.join(tracks[:]," ",context.temp_allocator),false,false)),true
        }
        return false,true
    }
    return true,false
}


