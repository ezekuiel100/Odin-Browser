package ui

import "core:strings"
import css "../css"
import dom "../dom"

Snap_Axis :: enum u8 { None, X, Y, Block, Inline, Both }
Snap_Strictness :: enum u8 { None, Proximity, Mandatory }
Snap_Align :: enum u8 { None, Start, Center, End }

css_value_snap :: proc(prop,value:string) -> (bool,bool) {
    parts:=split_top_level(value)
    switch prop {
    case "scroll-snap-type":
        if len(parts)==1 && parts[0]=="none" do return true,true
        if len(parts)<1 || len(parts)>2 || !css_value_keyword(parts[0],"x y block inline both") do return false,true
        return len(parts)==1 || css_value_keyword(parts[1],"mandatory proximity"),true
    case "scroll-snap-align":
        if len(parts)<1 || len(parts)>2 do return false,true
        for part in parts do if !css_value_keyword(part,"none start center end") do return false,true
        return true,true
    case "scroll-snap-stop": return css_value_keyword(value,"normal always"),true
    }
    return false,false
}

apply_scroll_snap :: proc(c:^Computed,decls:map[string]string,vars:map[string]string) {
    // Cascade expansion maps physical and logical scroll edges consistently.
    edges:=make([dynamic]CSS_Atom,context.temp_allocator)
    for prop,raw in decls {
        if !strings.has_prefix(prop,"scroll-margin") && !strings.has_prefix(prop,"scroll-padding") do continue
        value,_:=css.substitute_vars(raw,vars)
        cascade_expand(prop,value,c.writing_mode,c.direction,&edges)
    }
    for atom in edges {
        for side,i in ([4]string{"top","right","bottom","left"}) {
            padding:=atom.name==strings.concatenate({"scroll-padding-",side},context.temp_allocator)
            margin:=atom.name==strings.concatenate({"scroll-margin-",side},context.temp_allocator)
            if !padding && !margin do continue
            px,pct,ok:=parse_len_linear(atom.value,c.font_size,g_viewport_w,g_viewport_h)
            if !ok do continue
            if padding { c.snap_padding[i]=px; c.snap_padding_pct[i]=pct }
            else if pct==0 { c.snap_margin[i]=px }
        }
    }
    if raw,ok:=decls["scroll-snap-type"]; ok {
        value,_:=css.substitute_vars(raw,vars)
        parts:=split_top_level(strings.to_lower(value,context.temp_allocator))
        c.snap_axis=.None; c.snap_strictness=.None
        if len(parts)>0 {
            switch parts[0] { case "x":c.snap_axis=.X; case "y":c.snap_axis=.Y; case "block":c.snap_axis=.Block; case "inline":c.snap_axis=.Inline; case "both":c.snap_axis=.Both }
            if c.snap_axis!=.None { c.snap_strictness=.Proximity; if len(parts)>1 && parts[1]=="mandatory" do c.snap_strictness=.Mandatory }
        }
    }
    if raw,ok:=decls["scroll-snap-align"]; ok {
        value,_:=css.substitute_vars(raw,vars)
        parts:=split_top_level(strings.to_lower(value,context.temp_allocator))
        c.snap_align={}
        for part,i in parts {
            if i>=2 do break
            switch part { case "start":c.snap_align[i]=.Start; case "center":c.snap_align[i]=.Center; case "end":c.snap_align[i]=.End }
        }
        if len(parts)==1 do c.snap_align[1]=c.snap_align[0]
    }
    if raw,ok:=decls["scroll-snap-stop"]; ok {
        value,_:=css.substitute_vars(raw,vars); c.snap_stop=strings.equal_fold(strings.trim_space(value),"always")
    }
}

snap_axes :: proc(axis:Snap_Axis,mode:Writing_Mode) -> [2]bool {
    switch axis { case .X:return {true,false}; case .Y:return {false,true}; case .Both:return {true,true}; case .Block:return {mode!=.Horizontal,mode==.Horizontal}; case .Inline:return {mode==.Horizontal,mode!=.Horizontal}; case .None: }
    return {}
}

Snap_Candidate :: struct { box:^Box, pos,start:[2]f32, valid:[2]bool, extent:[2]f32 }

snap_candidates :: proc(b,scroller:^Box,out:^[dynamic]Snap_Candidate,ox:f32=0,oy:f32=0) {
    if b==nil do return
    offset:=[2]f32{ox+b.rel_dx,oy+b.rel_dy}
    candidate:=Snap_Candidate{box=b}
    vertical:=scroller.writing_mode!=.Horizontal
    for axis in 0..<2 {
        logical:=vertical ? axis : 1-axis
        alignment:=b.snap_align[logical]
        if alignment==.None do continue
        start:=axis==0 ? b.x+offset[0]-scroller.content_x : b.y+offset[1]-scroller.content_y
        extent:=axis==0 ? b.w : b.h
        port:=axis==0 ? scroller.w-scroller.border_w[1]-scroller.border_w[3] : scroller.h-scroller.border_w[0]-scroller.border_w[2]
        reversed:=axis==0 ? (vertical ? scroller.writing_mode==.Vertical_Rl : scroller.direction==.Rtl) : (vertical && scroller.direction==.Rtl)
        if reversed { if alignment==.Start { alignment=.End } else if alignment==.End { alignment=.Start } }
        leading:=axis==0 ? 3 : 0
        trailing:=axis==0 ? 1 : 2
        low:=scroller.snap_padding[leading]+scroller.snap_padding_pct[leading]*port
        high:=scroller.snap_padding[trailing]+scroller.snap_padding_pct[trailing]*port
        start-=b.snap_margin[leading]
        extent+=b.snap_margin[leading]+b.snap_margin[trailing]
        target:=start-low
        switch alignment { case .Start:; case .Center:target=start+(extent-port+high-low)/2; case .End:target=start+extent-port+high; case .None: }
        candidate.start[axis]=start
        candidate.pos[axis]=clamp(target,0,axis==0 ? scroller.scroll_max_x : scroller.scroll_max)
        candidate.extent[axis]=extent
        candidate.valid[axis]=true
    }
    if candidate.valid[0] || candidate.valid[1] do append(out,candidate)
    // Descendants of a nearer scroll container cannot snap to this ancestor.
    if b.overflow_scroll do return
    for child in b.children do snap_candidates(child,scroller,out,offset[0],offset[1])
    for it in b.inlines do if it.box!=nil do snap_candidates(it.box,scroller,out,offset[0]+b.content_x+it.x,offset[1]+b.content_y+it.y)
}

scroll_snap_resolve :: proc(b:^Box) {
    if b==nil || b.snap_viewport do return
    b.snap_targets={}
    if !b.overflow_scroll || b.snap_strictness==.None do return
    candidates:=make([dynamic]Snap_Candidate,context.temp_allocator)
    for child in b.children do snap_candidates(child,b,&candidates)
    for it in b.inlines do if it.box!=nil do snap_candidates(it.box,b,&candidates,b.content_x+it.x,b.content_y+it.y)
    axes:=snap_axes(b.snap_axis,b.writing_mode)
    for axis in 0..<2 {
        if !axes[axis] do continue
        current:=axis==0 ? b.scroll_x : b.scroll_y
        intended:=b.wheel[axis].on ? b.wheel[axis].target : current
        port:=axis==0 ? b.w-b.border_w[1]-b.border_w[3] : b.h-b.border_w[0]-b.border_w[2]
        best:=-1; distance:f32=3.402823e38; target:f32
        preserve:=-1
        stop_distance:f32=3.402823e38; stop_index:=-1
        for candidate,i in candidates {
            if !candidate.valid[axis] do continue
            if b.snap_initialized && intended==b.snap_last[axis] && b.snap_previous[axis]!=nil && candidate.box.node==b.snap_previous[axis] do preserve=i
            pos:=candidate.pos[axis]
            delta:=abs(pos-intended)
            if delta<distance { best=i; distance=delta; target=pos }
            if b.snap_initialized && candidate.box.snap_stop &&
                ((pos>b.snap_last[axis] && pos<intended) || (pos<b.snap_last[axis] && pos>intended)) {
                d:=abs(pos-b.snap_last[axis])
                if d<stop_distance { stop_distance=d; stop_index=i }
            }
        }
        if preserve>=0 { best=preserve; target=candidates[best].pos[axis]; distance=abs(target-intended) }
        if stop_index>=0 { best=stop_index; target=candidates[best].pos[axis]; distance=abs(target-intended) }
        if best<0 || (b.snap_strictness==.Proximity && distance>port*0.3) do continue
        candidate:=candidates[best]
        // An oversized snap area permits free scrolling through its interior.
        if candidate.extent[axis]>port {
            start:=candidate.start[axis]
            if intended>=start && intended<=start+candidate.extent[axis]-port do target=intended
        }
        b.snap_targets[axis]=candidate.box
        b.snap_previous[axis]=candidate.box.node
        if !b.wheel[axis].on {
            if axis==0 { b.scroll_x=target } else { b.scroll_y=target }
            b.snap_last[axis]=target
        }
    }
    b.snap_initialized=true
}

scroll_snap_tree :: proc(b:^Box) {
    if b==nil do return
    scroll_snap_resolve(b)
    for child in b.children do scroll_snap_tree(child)
    for it in b.inlines do if it.box!=nil do scroll_snap_tree(it.box)
}

// Root scroll-snap-type applies to the viewport. Keep its target identities on
// the layout root while the UI owns the actual page scroll position.
scroll_snap_viewport :: proc(root:^Box,styles:map[^dom.Node]Computed,w,h:f32,pos,limits:[2]f32,wheel:[2]Wheel_Axis={}) -> [2]f32 {
    if root==nil do return pos
    html:=snap_html_box(root)
    if html==nil do return pos
    c:=styles[html.node]
    html.viewport_owner=true; html.viewport_scroll=pos; html.viewport_limit=limits
    root.snap_viewport=false
    if c.snap_strictness==.None { root.snap_targets={}; return pos }
    // A virtual scrollport uses document coordinates; root overflow itself is
    // propagated to the viewport, so it must not cut off the candidate walk.
    content:=html^
    content.overflow_scroll=false; content.snap_align={}
    virtual:=Box{w=w,h=h,content_w=w,overflow_scroll=true,scroll_x=pos[0],scroll_y=pos[1],
        scroll_max_x=limits[0],scroll_max=limits[1],snap_axis=c.snap_axis,snap_strictness=c.snap_strictness,
        writing_mode=c.writing_mode,direction=c.direction,scroll_padding_top=c.scroll_padding_top,
        snap_padding=c.snap_padding,snap_padding_pct=c.snap_padding_pct,
        wheel=wheel,snap_last=root.snap_last,snap_previous=root.snap_previous,snap_initialized=root.snap_initialized}
    virtual.children=make([dynamic]^Box,context.temp_allocator);append(&virtual.children,&content)
    scroll_snap_resolve(&virtual)
    root.snap_viewport=true; root.snap_targets=virtual.snap_targets
    root.snap_last=virtual.snap_last; root.snap_previous=virtual.snap_previous; root.snap_initialized=virtual.snap_initialized
    html.viewport_scroll={virtual.scroll_x,virtual.scroll_y}
    return html.viewport_scroll
}

snap_html_box :: proc(b:^Box) -> ^Box {
    if b==nil do return nil
    if b.node!=nil && b.node.tag=="html" do return b
    for child in b.children do if found:=snap_html_box(child); found!=nil do return found
    return nil
}
