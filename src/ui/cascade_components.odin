package ui

import "core:strings"
import css "../css"

// Text components retain relative units until apply_decls has the element's font.
// Every component, including an omitted one, participates in the same cascade.
CSS_Atom :: struct { name, value: string }
Cascade_Win :: struct { spec: Cascade_Priority, order: Cascade_Order, val: string }

CASCADE_PROPERTIES :: `
 color background-color background-image background background-size background-repeat background-position
background-position-x background-position-y object-fit overflow overflow-x overflow-y float clear visibility
direction font-weight font-style display font-size font-family font position top right bottom left line-height
border-radius text-align text-align-last text-decoration-line text-decoration text-decoration-color text-
decoration-style text-decoration-thickness quotes text-underline-offset text-underline-position text-
decoration-skip-ink counter-reset counter-increment cursor caret-color object-position vertical-align scroll-
behavior scroll-margin scroll-margin-top scroll-margin-right scroll-margin-bottom scroll-margin-left scroll-
margin-block scroll-margin-inline scroll-margin-block-start scroll-margin-block-end scroll-margin-inline-start
scroll-margin-inline-end scroll-padding scroll-padding-top scroll-padding-right scroll-padding-bottom scroll-
padding-left scroll-padding-block scroll-padding-inline scroll-padding-block-start scroll-padding-block-end
scroll-padding-inline-start scroll-padding-inline-end appearance resize pointer-events user-select transition
transition-duration transition-property transition-timing-function transition-delay animation animation-name
animation-duration animation-delay animation-iteration-count animation-direction animation-timing-function
animation-fill-mode animation-play-state margin margin-top margin-right margin-bottom margin-left padding
padding-top padding-right padding-bottom padding-left border border-width border-color border-style border-
top-width border-right-width border-bottom-width border-left-width border-top-color border-right-color border-
bottom-color border-left-color border-top-style border-right-style border-bottom-style border-left-style
border-top-left-radius border-top-right-radius border-bottom-right-radius border-bottom-left-radius outline
outline-width outline-color outline-style outline-offset border-top border-right border-bottom border-left
width max-width min-width height max-height min-height box-sizing aspect-ratio flex-direction flex-wrap
justify-content align-items align-self align-content justify-items justify-self place-items place-content
place-self gap row-gap column-gap column-count column-width columns column-rule column-rule-color column-rule-
width column-rule-style break-before break-after break-inside page-break-before page-break-after page-break-
inside grid-template-columns grid-template-rows grid-template-areas grid grid-template grid-auto-flow grid-
auto-rows grid-auto-columns container container-type container-name content-visibility contain-intrinsic-size
contain-intrinsic-width contain-intrinsic-height contain-intrinsic-block-size contain-intrinsic-inline-size
grid-column grid-row grid-area border-collapse border-spacing table-layout caption-side empty-cells border-
image border-image-source border-image-slice border-image-width border-image-outset border-image-repeat flex-
grow flex-shrink flex-basis flex order inset z-index opacity isolation mix-blend-mode filter backdrop-filter
transform transform-origin box-shadow text-shadow clip-path clip mask mask-image mask-size mask-position mask-
repeat mask-mode mask-clip mask-origin mask-composite mask-type translate rotate scale backface-visibility
transform-style counter-set accent-color all contain will-change offset-path offset-distance offset-rotate
background-clip background-origin background-attachment font-kerning letter-spacing word-spacing text-indent
text-transform white-space content overflow-wrap word-wrap word-break text-overflow line-clamp list-style
list-style-type list-style-position list-style-image image-rendering hyphens touch-action text-justify font-feature-settings font-variation-settings font-optical-sizing overscroll-behavior overscroll-behavior-x
overscroll-behavior-y overscroll-behavior-block overscroll-behavior-inline text-size-adjust color-scheme
print-color-adjust forced-color-adjust text-rendering perspective perspective-origin scroll-snap-type scroll-
snap-align scroll-snap-stop overflow-anchor tab-size hanging-punctuation text-emphasis text-emphasis-color
text-emphasis-style text-emphasis-position font-variant font-variant-caps font-variant-numeric font-variant-
ligatures font-stretch font-synthesis writing-mode text-orientation unicode-bidi fill stroke stroke-width
fill-opacity stroke-opacity stroke-linecap stroke-linejoin fill-rule stroke-dasharray stroke-dashoffset
stroke-miterlimit shape-rendering stop-color stop-opacity scrollbar-width scrollbar-color scrollbar-gutter
text-wrap text-wrap-mode text-wrap-style flex-flow grid-gap grid-column-gap grid-row-gap grid-column-start
grid-column-end grid-row-start grid-row-end
`

cascade_alias :: proc(prop, raw_value: string) -> (string, string) {
    value := strings.trim_space(raw_value)
    switch prop {
    case "word-wrap": return "overflow-wrap",value
    case "-webkit-box-align":
        switch strings.to_lower(value, context.temp_allocator) {
        case "start": value = "flex-start"
        case "end": value = "flex-end"
        case "justify": value = "space-between"
        case "distribute": value = "space-around"
        }
        return "align-items", value
    case "-ms-flex-align":
        switch strings.to_lower(value, context.temp_allocator) {
        case "start": value = "flex-start"
        case "end": value = "flex-end"
        case "justify": value = "space-between"
        case "distribute": value = "space-around"
        }
        return "align-items", value
    case "-webkit-box-pack":
        switch strings.to_lower(value, context.temp_allocator) {
        case "start": value = "flex-start"
        case "end": value = "flex-end"
        case "justify": value = "space-between"
        case "distribute": value = "space-around"
        }
        return "justify-content", value
    case "-ms-flex-pack":
        switch strings.to_lower(value, context.temp_allocator) {
        case "start": value = "flex-start"
        case "end": value = "flex-end"
        case "justify": value = "space-between"
        case "distribute": value = "space-around"
        }
        return "justify-content", value
    case "-ms-flex-item-align":
        switch strings.to_lower(value, context.temp_allocator) {
        case "start": value = "flex-start"
        case "end": value = "flex-end"
        case "justify": value = "space-between"
        case "distribute": value = "space-around"
        }
        return "align-self", value
    case "-ms-flex-line-pack":
        switch strings.to_lower(value, context.temp_allocator) {
        case "start": value = "flex-start"
        case "end": value = "flex-end"
        case "justify": value = "space-between"
        case "distribute": value = "space-around"
        }
        return "align-content", value
    case "-ms-flex-positive":
        return "flex-grow", value
    case "-ms-flex-negative":
        return "flex-shrink", value
    case "-ms-flex-preferred-size":
        return "flex-basis", value
    case "-ms-flex-order":
        return "order", value
    case "-webkit-box-ordinal-group":
        return "order", value
    case "-webkit-box-flex":
        return "flex-grow", value
    case "-moz-box-flex":
        return "flex-grow", value
    case "-webkit-padding-start":
        return "padding-inline-start", value
    case "-webkit-padding-end":
        return "padding-inline-end", value
    case "-moz-padding-start":
        return "padding-inline-start", value
    case "-moz-padding-end":
        return "padding-inline-end", value
    case "-webkit-margin-before":
        return "margin-block-start", value
    case "-webkit-margin-after":
        return "margin-block-end", value
    case "-moz-margin-before":
        return "margin-block-start", value
    case "-moz-margin-after":
        return "margin-block-end", value
    case "-webkit-padding-before":
        return "padding-block-start", value
    case "-webkit-padding-after":
        return "padding-block-end", value
    case "-webkit-margin-start":
        return "margin-inline-start", value
    case "-webkit-margin-end":
        return "margin-inline-end", value
    case "-moz-margin-start":
        return "margin-inline-start", value
    case "-moz-margin-end":
        return "margin-inline-end", value
    case "-webkit-column-break-inside":
        return "break-inside", value
    case "-moz-column-break-inside":
        return "break-inside", value
    case "-webkit-column-break-before":
        return "break-before", value
    case "-webkit-column-break-after":
        return "break-after", value
    case "grid-gap":
        return "gap", value
    case "grid-column-gap":
        return "column-gap", value
    case "grid-row-gap":
        return "row-gap", value
    }
    if strings.has_prefix(prop, "--") do return prop, value
    return css_value_property(prop), value
}

cascade_logical :: proc(prop: string, mode: Writing_Mode, dir: Directionality) -> string {
    switch prop {
    case "inline-size": return logical_physical("width", prop, mode, dir)
    case "block-size": return logical_physical("height", prop, mode, dir)
    case "min-inline-size": return logical_physical("min-width", prop, mode, dir)
    case "max-inline-size": return logical_physical("max-width", prop, mode, dir)
    case "min-block-size": return logical_physical("min-height", prop, mode, dir)
    case "max-block-size": return logical_physical("max-height", prop, mode, dir)
    case "margin-inline-start": return logical_physical("margin-left", prop, mode, dir)
    case "margin-inline-end": return logical_physical("margin-right", prop, mode, dir)
    case "margin-block-start": return logical_physical("margin-top", prop, mode, dir)
    case "margin-block-end": return logical_physical("margin-bottom", prop, mode, dir)
    case "padding-inline-start": return logical_physical("padding-left", prop, mode, dir)
    case "padding-inline-end": return logical_physical("padding-right", prop, mode, dir)
    case "padding-block-start": return logical_physical("padding-top", prop, mode, dir)
    case "padding-block-end": return logical_physical("padding-bottom", prop, mode, dir)
    case "inset-inline-start": return logical_physical("left", prop, mode, dir)
    case "inset-inline-end": return logical_physical("right", prop, mode, dir)
    case "inset-block-start": return logical_physical("top", prop, mode, dir)
    case "inset-block-end": return logical_physical("bottom", prop, mode, dir)
    case "border-inline-start-width": return logical_physical("border-left-width", prop, mode, dir)
    case "border-inline-end-width": return logical_physical("border-right-width", prop, mode, dir)
    case "border-block-start-width": return logical_physical("border-top-width", prop, mode, dir)
    case "border-block-end-width": return logical_physical("border-bottom-width", prop, mode, dir)
    case "border-inline-start-style": return logical_physical("border-left-style", prop, mode, dir)
    case "border-inline-end-style": return logical_physical("border-right-style", prop, mode, dir)
    case "border-block-start-style": return logical_physical("border-top-style", prop, mode, dir)
    case "border-block-end-style": return logical_physical("border-bottom-style", prop, mode, dir)
    case "border-inline-start-color": return logical_physical("border-left-color", prop, mode, dir)
    case "border-inline-end-color": return logical_physical("border-right-color", prop, mode, dir)
    case "border-block-start-color": return logical_physical("border-top-color", prop, mode, dir)
    case "border-block-end-color": return logical_physical("border-bottom-color", prop, mode, dir)
    case "border-inline-start": return logical_physical("border-left", prop, mode, dir)
    case "border-inline-end": return logical_physical("border-right", prop, mode, dir)
    case "border-block-start": return logical_physical("border-top", prop, mode, dir)
    case "border-block-end": return logical_physical("border-bottom", prop, mode, dir)
    case "border-start-start-radius": return logical_physical("border-top-left-radius", prop, mode, dir)
    case "border-start-end-radius": return logical_physical("border-top-right-radius", prop, mode, dir)
    case "border-end-start-radius": return logical_physical("border-bottom-left-radius", prop, mode, dir)
    case "border-end-end-radius": return logical_physical("border-bottom-right-radius", prop, mode, dir)
    case "overflow-block": return logical_physical("overflow-y", prop, mode, dir)
    case "overflow-inline": return logical_physical("overflow-x", prop, mode, dir)
    }
    return prop
}

cascade_logical_axis :: proc(prop: string) -> (a,b: string) {
    switch prop {
    case "margin-inline": return "margin-left", "margin-right"
    case "margin-block": return "margin-top", "margin-bottom"
    case "padding-inline": return "padding-left", "padding-right"
    case "padding-block": return "padding-top", "padding-bottom"
    case "inset-inline": return "left", "right"
    case "inset-block": return "top", "bottom"
    case "border-inline-width": return "border-left-width", "border-right-width"
    case "border-block-width": return "border-top-width", "border-bottom-width"
    case "border-inline-style": return "border-left-style", "border-right-style"
    case "border-block-style": return "border-top-style", "border-bottom-style"
    case "border-inline-color": return "border-left-color", "border-right-color"
    case "border-block-color": return "border-top-color", "border-bottom-color"
    case "border-inline": return "border-left", "border-right"
    case "border-block": return "border-top", "border-bottom"
    }
    return
}

// A single schema is used for explicit values, CSS-wide keywords and all.
cascade_children :: proc(prop: string) -> string {
    switch prop {
    case "margin": return "margin-top margin-right margin-bottom margin-left"
    case "padding": return "padding-top padding-right padding-bottom padding-left"
    case "inset": return "top right bottom left"
    case "scroll-margin": return "scroll-margin-top scroll-margin-right scroll-margin-bottom scroll-margin-left"
    case "scroll-padding": return "scroll-padding-top scroll-padding-right scroll-padding-bottom scroll-padding-left"
    case "border": return "border-top border-right border-bottom border-left border-image"
    case "border-top": return "border-top-width border-top-style border-top-color"
    case "border-right": return "border-right-width border-right-style border-right-color"
    case "border-bottom": return "border-bottom-width border-bottom-style border-bottom-color"
    case "border-left": return "border-left-width border-left-style border-left-color"
    case "border-width": return "border-top-width border-right-width border-bottom-width border-left-width"
    case "border-style": return "border-top-style border-right-style border-bottom-style border-left-style"
    case "border-color": return "border-top-color border-right-color border-bottom-color border-left-color"
    case "border-radius": return "border-top-left-radius border-top-right-radius border-bottom-right-radius border-bottom-left-radius"
    case "border-image": return "border-image-source border-image-slice border-image-width border-image-outset border-image-repeat"
    case "outline": return "outline-width outline-style outline-color"
    case "column-rule": return "column-rule-width column-rule-style column-rule-color"
    case "flex": return "flex-grow flex-shrink flex-basis"
    case "flex-flow": return "flex-direction flex-wrap"
    case "gap": return "row-gap column-gap"
    case "columns": return "column-count column-width"
    case "place-items": return "align-items justify-items"
    case "place-content": return "align-content justify-content"
    case "place-self": return "align-self justify-self"
    case "overflow": return "overflow-x overflow-y"
    case "container": return "container-name container-type"
    case "font": return "font-style font-weight font-size line-height font-family font-kerning font-variant font-stretch font-feature-settings font-variation-settings"
    case "list-style": return "list-style-type list-style-position list-style-image"
    case "text-decoration": return "text-decoration-line text-decoration-style text-decoration-color text-decoration-thickness"
    case "background": return "background-color background-image background-size background-position background-repeat background-origin background-clip background-attachment"
    case "background-position": return "background-position-x background-position-y"
    case "mask": return "mask-image mask-size mask-position mask-repeat mask-mode mask-origin mask-clip mask-composite"
    case "animation": return "animation-name animation-duration animation-delay animation-timing-function animation-iteration-count animation-direction animation-fill-mode animation-play-state"
    case "transition": return "transition-property transition-duration transition-delay transition-timing-function"
    case "grid": return "grid-template grid-auto-flow grid-auto-rows grid-auto-columns"
    case "grid-template": return "grid-template-rows grid-template-columns grid-template-areas"
    case "grid-area": return "grid-row-start grid-column-start grid-row-end grid-column-end"
    case "grid-row": return "grid-row-start grid-row-end"
    case "grid-column": return "grid-column-start grid-column-end"
    }
    return ""
}

cascade_box_item :: proc(value: string, side: int) -> string {
    parts := split_top_level(value)
    if len(parts) == 0 do return "initial"
    table := [4][4]int{{0,0,0,0}, {0,1,0,1}, {0,1,2,1}, {0,1,2,3}}
    return parts[table[min(len(parts),4)-1][side]]
}

cascade_expand :: proc(raw_prop, raw_value: string, mode: Writing_Mode, dir: Directionality, out: ^[dynamic]CSS_Atom, depth := 0) {
    if depth > 12 do return
    prop, value := cascade_alias(raw_prop, raw_value)
    wide := strings.to_lower(strings.trim_space(value), context.temp_allocator)
    keyword := css_value_keyword(wide, "inherit initial unset revert revert-layer")
    if keyword do value = wide
    if prop == "all" {
        for name in strings.fields(CASCADE_PROPERTIES, context.temp_allocator) {
            if name == "all" || name == "direction" || name == "unicode-bidi" || css_prop_is_inert(name) do continue
            cascade_expand(name, value, mode, dir, out, depth+1)
        }
        // Dimensions are recognized separately from css_prop_is_known's switch.
        for name in ([]string{"width","height","min-width","max-width","min-height","max-height"}) do cascade_expand(name,value,mode,dir,out,depth+1)
        return
    }
    if a,b := cascade_logical_axis(prop); a != "" {
        av, bv := value, value
        if !keyword && prop != "border-inline" && prop != "border-block" {
            parts := split_top_level(value)
            if len(parts) > 0 { av = parts[0]; bv = parts[min(1,len(parts)-1)] }
        }
        cascade_expand(logical_physical(a,prop,mode,dir), av, mode, dir, out, depth+1)
        cascade_expand(logical_physical(b,prop,mode,dir), bv, mode, dir, out, depth+1)
        return
    }
    prop = cascade_logical(prop,mode,dir)
    children := cascade_children(prop)
    if children == "" { append(out,CSS_Atom{prop,value}); return }
    names := strings.fields(children,context.temp_allocator)
    if keyword {
        for name in names do cascade_expand(name,value,mode,dir,out,depth+1)
        return
    }
    values := cascade_shorthand(prop,value,names)
    for name, i in names do cascade_expand(name,values[i],mode,dir,out,depth+1)
}

cascade_shorthand :: proc(prop,value: string, names: []string) -> []string {
    values := make([]string,len(names),context.temp_allocator)
    for &v in values do v = "initial"
    parts := split_top_level(value)
    lo := strings.to_lower(value,context.temp_allocator)
    switch prop {
    case "margin","padding","inset","scroll-margin","scroll-padding","border-width","border-style","border-color":
        for &v,i in values do v = cascade_box_item(value,i)
    case "border":
        for i in 0..<4 do values[i] = value
    case "border-top","border-right","border-bottom","border-left","outline","column-rule":
        values[0],values[1],values[2] = "medium","none","currentcolor"
        for p in parts {
            lp := strings.to_lower(p,context.temp_allocator)
            if st,_ := is_border_style_kw(lp); st || lp == "auto" { values[1] = p }
            else if _,ok := border_width_token(lp,16,1280,720); ok { values[0] = p }
            else { values[2] = p }
        }
    case "border-radius":
        groups := css_value_slashes(value)
        for &v,i in values {
            a := cascade_box_item(groups[0],i)
            b := len(groups)>1 ? cascade_box_item(groups[1],i) : a
            v = strings.concatenate({a," ",b},context.temp_allocator)
        }
    case "gap","overflow":
        if len(parts)>0 { values[0] = parts[0]; values[1] = parts[min(1,len(parts)-1)] }
    case "place-items","place-content","place-self":
        tokens := place_tokens(value)
        if len(tokens)>0 { values[0]=tokens[0]; values[1]=tokens[min(1,len(tokens)-1)] }
        if len(tokens)==1 && strings.contains(tokens[0],"baseline") do values[1]="start"
    case "flex-flow":
        values[0],values[1] = "row","nowrap"
        for p in parts {
            lp:=strings.to_lower(p,context.temp_allocator)
            if css_value_keyword(lp,"row row-reverse column column-reverse") do values[0]=lp
            else do values[1]=lp
        }
    case "flex":
        values[0],values[1],values[2] = "1","1","0%"
        if lo == "none" { values[0],values[1],values[2] = "0","0","auto" }
        else if lo == "auto" { values[2] = "auto" }
        else {
            numbers := 0
            for p in parts {
                if _,ok:=css_number(p); ok && numbers<2 { values[numbers]=p; numbers+=1 }
                else { values[2]=p }
            }
        }
    case "columns":
        values[0],values[1] = "auto","auto"
        for p in parts {
            if strings.equal_fold(p,"auto") do continue
            if n,ok:=css_number(p); ok && n>0 { values[0]=p } else { values[1]=p }
        }
    case "container":
        groups:=css_value_slashes(value)
        values[0],values[1] = groups[0],"normal"
        if len(groups)>1 do values[1]=groups[1]
    case "font":
        values[8],values[9]="normal","normal"
        values[0],values[1],values[2],values[3],values[4],values[5],values[6],values[7] = "normal","normal","medium","normal","sans-serif","auto","normal","normal"
        groups:=css_value_slashes(value)
        head:=split_top_level(groups[0])
        for p,i in head {
            lp:=strings.to_lower(p,context.temp_allocator)
            if is_font_size_token(lp) {
                values[2]=p
                if len(groups)==1 { values[4]=strings.join(head[i+1:]," ",context.temp_allocator) }
                else {
                    tail:=split_top_level(groups[1])
                    if len(tail)>0 do values[3]=tail[0]
                    if len(tail)>1 do values[4]=strings.join(tail[1:]," ",context.temp_allocator)
                }
                break
            }
            if lp=="italic" || lp=="oblique" { values[0]=lp }
            else if lp=="small-caps" { values[6]=lp }
            else if _,ok:=font_weight_token(lp,FW_NORMAL); ok { values[1]=lp }
            else if lp!="normal" { values[7]=lp }
        }
    case "list-style":
        values[0],values[1],values[2] = "disc","outside","none"
        for p in parts {
            lp:=strings.to_lower(p,context.temp_allocator)
            if lp=="inside" || lp=="outside" { values[1]=lp }
            else if strings.has_prefix(lp,"url(") { values[2]=p }
            else { values[0]=p }
        }
    case "text-decoration":
        values[0],values[1],values[2],values[3] = "none","solid","currentcolor","auto"
        lines:=make([dynamic]string,context.temp_allocator)
        for p in parts {
            lp:=strings.to_lower(p,context.temp_allocator)
            if css_value_keyword(lp,"none underline overline line-through blink") { append(&lines,lp) }
            else if css_value_keyword(lp,"solid double dotted dashed wavy") { values[1]=lp }
            else if lp=="auto" || lp=="from-font" || css_value_length(lp) { values[3]=lp }
            else { values[2]=p }
        }
        if len(lines)>0 do values[0]=strings.join(lines[:]," ",context.temp_allocator)
    case "background", "mask": return cascade_background(prop,value,names)
    case "background-position":
        xs,ys:=make([dynamic]string,context.temp_allocator),make([dynamic]string,context.temp_allocator)
        for layer in css_value_commas(value) {
            tokens:=split_top_level(layer)
            x,y:="center","center"
            if len(tokens)>0 {
                x=tokens[0]
                if x=="top" || x=="bottom" { y=x; x="center" }
                if len(tokens)>1 {
                    if css_value_keyword(tokens[0],"top bottom") && css_value_keyword(tokens[1],"left right center") { x=tokens[1]; y=tokens[0] }
                    else { x=tokens[0]; y=tokens[1] }
                }
            }
            append(&xs,x); append(&ys,y)
        }
        values[0],values[1] = strings.join(xs[:],", ",context.temp_allocator),strings.join(ys[:],", ",context.temp_allocator)
    case "animation","transition": return cascade_motion(prop,value,names)
    case "border-image": return cascade_border_image(value)
    case "grid","grid-template": return cascade_grid_template(prop,value,names)
    case "grid-row","grid-column","grid-area":
        groups:=css_value_slashes(value)
        for &v,i in values {
            if i<len(groups) { v=groups[i] }
            else {
                from:=0
                if prop=="grid-area" && i==3 do from=1
                if from<i && css_value_ident(values[from]) && values[from]!="auto" { v=values[from] }
                else { v="auto" }
            }
        }
    }
    return values
}

cascade_background :: proc(prop,value: string,names: []string) -> []string {
    lists:=make([][dynamic]string,len(names),context.temp_allocator)
    for &list in lists do list=make([dynamic]string,context.temp_allocator)
    mask:=prop=="mask"
    for layer in css_value_commas(value) {
        vals:=make([]string,len(names),context.temp_allocator)
        if mask { copy(vals,[]string{"none","auto","0% 0%","repeat","match-source","border-box","border-box","add"}) }
        else { copy(vals,[]string{"transparent","none","auto","0% 0%","repeat","padding-box","border-box","scroll"}) }
        position,size,repeat,boxes:=make([dynamic]string,context.temp_allocator),make([dynamic]string,context.temp_allocator),make([dynamic]string,context.temp_allocator),make([dynamic]string,context.temp_allocator)
        groups:=css_value_slashes(layer)
        for group, gi in groups {
            reading_size:=gi==1
            for p in split_top_level(group) {
                lp:=strings.to_lower(p,context.temp_allocator)
                if reading_size && len(size)<2 && (css_value_keyword(lp,"auto cover contain") || css_value_length(lp)) { append(&size,p); continue }
                reading_size=false
                if css_value_image(lp) { vals[mask ? 0 : 1]=p }
                else if css_value_keyword(lp,"repeat no-repeat space round repeat-x repeat-y") { append(&repeat,p) }
                else if css_value_keyword(lp,"border-box padding-box content-box fill-box stroke-box view-box no-clip") { append(&boxes,p) }
                else if mask && css_value_keyword(lp,"alpha luminance match-source") { vals[4]=p }
                else if mask && css_value_keyword(lp,"add subtract intersect exclude") { vals[7]=p }
                else if !mask && css_value_keyword(lp,"scroll fixed local") { vals[7]=p }
                else if !mask {
                    if ok,_:=css_value_valid("color",lp); ok { vals[0]=p }
                    else { append(&position,p) }
                } else { append(&position,p) }
            }
        }
        if len(size)>0 do vals[mask ? 1 : 2]=strings.join(size[:]," ",context.temp_allocator)
        if len(position)>0 do vals[mask ? 2 : 3]=strings.join(position[:]," ",context.temp_allocator)
        if len(repeat)>0 do vals[mask ? 3 : 4]=strings.join(repeat[:]," ",context.temp_allocator)
        if len(boxes)>0 {
            if mask && boxes[0]=="no-clip" { vals[6]="no-clip"; if len(boxes)>1 do vals[5]=boxes[1] }
            else { vals[5]=boxes[0]; vals[6]=boxes[min(1,len(boxes)-1)] }
        }
        for val,i in vals {
            // Background color belongs only to the last layer.
            if !mask && i==0 do clear(&lists[i])
            append(&lists[i],val)
        }
    }
    result:=make([]string,len(names),context.temp_allocator)
    for list,i in lists do result[i]=strings.join(list[:],", ",context.temp_allocator)
    return result
}

cascade_motion :: proc(prop,value: string,names: []string) -> []string {
    animation:=prop=="animation"
    lists:=make([][dynamic]string,len(names),context.temp_allocator)
    for &list in lists do list=make([dynamic]string,context.temp_allocator)
    for item in css_value_commas(value) {
        vals:=make([]string,len(names),context.temp_allocator)
        if animation { copy(vals,[]string{"none","0s","0s","ease","1","normal","none","running"}) }
        else { copy(vals,[]string{"all","0s","0s","ease"}) }
        seen: [8]bool
        times:=0
        for p in split_top_level(item) {
            lp:=strings.to_lower(p,context.temp_allocator)
            slot:=-1
            if strings.has_suffix(lp,"s") {
                unit:=strings.has_suffix(lp,"ms") ? 2 : 1
                if _,ok:=css_number(lp[:len(lp)-unit]); ok && times<2 { slot=1+times; times+=1 }
            }
            if slot<0 && !seen[3] && css_value_timing(lp) { slot=3 }
            if slot<0 && animation {
                if !seen[5] && css_value_keyword(lp,"normal reverse alternate alternate-reverse") { slot=5 }
                else if !seen[6] && css_value_keyword(lp,"none forwards backwards both") { slot=6 }
                else if !seen[7] && css_value_keyword(lp,"running paused") { slot=7 }
                else if !seen[4] {
                    if n,ok:=css_number(lp); lp=="infinite" || (ok && n>=0) do slot=4
                }
            }
            if slot<0 do slot=0
            seen[slot]=true; vals[slot]=slot==0 ? p : lp
        }
        for v,i in vals do append(&lists[i],v)
    }
    result:=make([]string,len(names),context.temp_allocator)
    for list,i in lists do result[i]=strings.join(list[:],", ",context.temp_allocator)
    return result
}

cascade_border_image :: proc(value: string) -> []string {
    vals:=make([]string,5,context.temp_allocator)
    copy(vals,[]string{"none","100%","1","0","stretch"})
    groups:=css_value_slashes(value)
    repeat:=make([dynamic]string,context.temp_allocator)
    for group, i in groups {
        keep:=make([dynamic]string,context.temp_allocator)
        for p in split_top_level(group) {
            lp:=strings.to_lower(p,context.temp_allocator)
            if css_value_keyword(lp,"stretch repeat round space") { append(&repeat,lp) }
            else if css_value_image(lp) { vals[0]=p }
            else { append(&keep,p) }
        }
        if len(keep)>0 && i<3 do vals[1+i]=strings.join(keep[:]," ",context.temp_allocator)
    }
    if len(repeat)>0 do vals[4]=strings.join(repeat[:]," ",context.temp_allocator)
    return vals
}

cascade_grid_template :: proc(prop,value: string,names: []string) -> []string {
    vals:=make([]string,len(names),context.temp_allocator)
    if prop=="grid" {
        copy(vals,[]string{value,"row","auto","auto"})
        groups:=css_value_slashes(value)
        for group,i in groups {
            tokens:=split_top_level(group)
            flow:=false
            for tok in tokens do if strings.equal_fold(tok,"auto-flow") { flow=true; break }
            if !flow do continue
            vals[0]="none"
            vals[1]=i==0 ? "row" : "column"
            implicit:=make([dynamic]string,context.temp_allocator)
            for tok in tokens {
                if strings.equal_fold(tok,"dense") { vals[1]=strings.concatenate({vals[1]," dense"},context.temp_allocator) }
                else if !strings.equal_fold(tok,"auto-flow") { append(&implicit,tok) }
            }
            if len(implicit)>0 do vals[i==0 ? 2 : 3]=strings.join(implicit[:]," ",context.temp_allocator)
            // Expand the opposite explicit axis independently of the template.
            other:=len(groups)>1 ? groups[1-i] : "none"
            vals[0]=i==0 ? strings.concatenate({"none / ",other},context.temp_allocator) : strings.concatenate({other," / none"},context.temp_allocator)
            break
        }
        return vals
    }
    copy(vals,[]string{"none","none","none"})
    if strings.equal_fold(value,"none") do return vals
    groups:=css_value_slashes(value)
    if len(groups)>1 do vals[1]=groups[1]
    tokens:=split_top_level(groups[0])
    areas,rows:=make([dynamic]string,context.temp_allocator),make([dynamic]string,context.temp_allocator)
    pending:=false
    for tok in tokens {
        if css_value_string(tok) {
            if pending do append(&rows,"auto")
            append(&areas,tok); pending=true
        } else {
            append(&rows,tok)
            if len(tok)>0 && tok[0]!='[' do pending=false
        }
    }
    if len(areas)>0 {
        if pending do append(&rows,"auto")
        vals[2]=strings.join(areas[:]," ",context.temp_allocator)
    }
    if len(rows)>0 do vals[0]=strings.join(rows[:]," ",context.temp_allocator)
    return vals
}

cascade_winner :: proc(list: []Cascade_Win) -> (Cascade_Win,bool) {
    if len(list)==0 do return Cascade_Win{},false
    if len(list)==1 {
        if strings.equal_fold(strings.trim_space(list[0].val),"revert-layer") do return Cascade_Win{},false
        return list[0],true
    }
    removed:=make([]bool,len(list),context.temp_allocator)
    for {
        best:=-1
        for w,i in list {
            if removed[i] do continue
            if best<0 { best=i; continue }
            cmp:=cascade_priority_compare(w.spec,list[best].spec)
            if cmp>0 || (cmp==0 && cascade_order_compare(w.order,list[best].order)>=0) do best=i
        }
        if best<0 do return Cascade_Win{},false
        w:=list[best]
        if !strings.equal_fold(strings.trim_space(w.val),"revert-layer") do return w,true
        for other,i in list {
            p:=other.spec
            if p.layer==css.LAYER_REGISTERED && w.spec.layer!=css.LAYER_REGISTERED do continue
            if w.spec.inline {
                if p.inline do removed[i]=true
            } else if w.spec.important && !p.important {
                if p.inline || css.layer_compare(css.Rule{layer_rank=p.layer},css.Rule{layer_rank=w.spec.layer},false)>=0 do removed[i]=true
            } else if p.inline==w.spec.inline && p.layer==w.spec.layer { removed[i]=true }
        }
        removed[best]=true
    }
}

cascade_resolve_components :: proc(originals: map[string][dynamic]Cascade_Win, inherited_vars: map[string]string, noinh: []Noinherit_Prop, inherited_mode: Writing_Mode, inherited_dir: Directionality) -> map[string]Cascade_Win {
    wins:=make(map[string]Cascade_Win,context.temp_allocator)
    custom:=make(map[string]string,context.temp_allocator)
    for prop,list in originals {
        if !strings.has_prefix(prop,"--") do continue
        if w,ok:=cascade_winner(list[:]); ok { wins[prop]=w; custom[prop]=w.val }
    }
    vars:=vars_with_decls(inherited_vars,custom,noinh)
    // Determine the element's logical axes before mapping any declaration.
    axes:=make(map[string][dynamic]Cascade_Win,context.temp_allocator)
    for prop,list in originals {
        if prop!="writing-mode" && prop!="direction" do continue
        for w in list {
            value,ok:=css.substitute_vars(w.val,vars)
            if !ok || !css_declaration_valid(prop,value) do value="unset"
            vals,exists:=axes[prop]
            if !exists do vals=make([dynamic]Cascade_Win,context.temp_allocator)
            append(&vals,Cascade_Win{w.spec,w.order,strings.trim_space(value)}); axes[prop]=vals
        }
    }
    if list,ok:=originals["all"]; ok {
        vals,exists:=axes["writing-mode"]
        if !exists do vals=make([dynamic]Cascade_Win,context.temp_allocator)
        for w in list {
            value,valid:=css.substitute_vars(w.val,vars)
            if !valid || !css_declaration_valid("all",value) do value="unset"
            append(&vals,Cascade_Win{w.spec,w.order,strings.trim_space(value)})
        }
        axes["writing-mode"]=vals
    }
    mode,dir:=inherited_mode,inherited_dir
    if w,ok:=cascade_winner(axes["writing-mode"][:]); ok {
        switch strings.to_lower(w.val,context.temp_allocator) {
        case "vertical-rl": mode=.Vertical_Rl
        case "vertical-lr": mode=.Vertical_Lr
        case "horizontal-tb","initial": mode=.Horizontal
        }
    }
    if w,ok:=cascade_winner(axes["direction"][:]); ok {
        if strings.equal_fold(w.val,"rtl") { dir=.Rtl }
        else if strings.equal_fold(w.val,"ltr") || strings.equal_fold(w.val,"initial") { dir=.Ltr }
    }
    atoms:=make(map[string][dynamic]Cascade_Win,context.temp_allocator)
    for prop,list in originals {
        if strings.has_prefix(prop,"--") do continue
        for w in list {
            resolved_prop:=prop
            pending_longhand:=""
            if strings.has_prefix(prop,"\x01pending:") {
                rest:=prop[len("\x01pending:"):]; colon:=strings.index_byte(rest,':')
                resolved_prop,pending_longhand=rest[:colon],rest[colon+1:]
            }
            value:=w.val
            if has_var,_:=css.variable_syntax(value); has_var {
                ok:bool
                value,ok=css.substitute_vars(value,vars)
                if !ok || !css_declaration_valid(resolved_prop,value) do value="unset"
            }
            if prop=="-webkit-box-direction" && strings.equal_fold(value,"reverse") {
                vertical:=false
                if orient,ok:=cascade_winner(originals["-webkit-box-orient"][:]); ok do vertical=orient.val=="vertical" || orient.val=="block-axis"
                candidates,exists:=atoms["flex-direction"]
                if !exists do candidates=make([dynamic]Cascade_Win,context.temp_allocator)
                append(&candidates,Cascade_Win{w.spec,w.order,vertical ? "column-reverse" : "row-reverse"})
                atoms["flex-direction"]=candidates
                continue
            }
            expanded:=make([dynamic]CSS_Atom,context.temp_allocator)
            cascade_expand(resolved_prop,value,mode,dir,&expanded)
            if pending_longhand!="" {
                physical:=cascade_logical(pending_longhand,mode,dir)
                for i:=len(expanded)-1;i>=0;i-=1 do if expanded[i].name!=physical do ordered_remove(&expanded,i)
            }
            for atom in expanded {
                candidates,exists:=atoms[atom.name]
                if !exists do candidates=make([dynamic]Cascade_Win,context.temp_allocator)
                append(&candidates,Cascade_Win{w.spec,w.order,atom.value})
                atoms[atom.name]=candidates
            }
        }
    }
    for prop,list in atoms do if w,ok:=cascade_winner(list[:]); ok { wins[prop]=w }
    // Retain variable-bearing paint consumers for registered animation samples.
    // Their resolved value still wins the ordinary cascade and is applied above.
    for prop in ([]string{"opacity","color","background-color","transform"}) {
        winner,found:=wins[prop]; if !found do continue
        candidates,exists:=originals[prop]; if !exists do continue
        for candidate in candidates {
            if cascade_priority_compare(candidate.spec,winner.spec)!=0 || cascade_order_compare(candidate.order,winner.order)!=0 do continue
            if has,_:=css.variable_syntax(candidate.val); has {
                wins[strings.concatenate({"\x01specified:",prop},context.temp_allocator)]=candidate
            }
        }
    }
    return wins
}
