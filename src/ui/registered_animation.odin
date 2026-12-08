package ui

import "core:strings"
import "core:fmt"
import "core:math"
import css "../css"

Registered_Stop :: struct { pct:f32, value:string, timing:Timing, has_timing:bool }
Registered_Track :: struct { name,syntax,base:string, stops:[dynamic]Registered_Stop }
Registered_Animation :: struct {
    tracks:[dynamic]Registered_Track,
    vars:map[string]string,
    targets:[dynamic]CSS_Atom,
    font,vw,vh:f32,
    color:u32,
}

// Interpolate compatible registered types before substituting their consumers.
// An unmatched alternative (or universal syntax) has discrete animation type.
registered_interpolate :: proc(syntax,a,b:string,t:f32,font:f32=16,vw:f32=1280,vh:f32=720) -> string {
    for raw in strings.split(syntax,"|",context.temp_allocator) {
        kind:=strings.trim_space(raw)
        if !css.property_value_matches(kind,a) || !css.property_value_matches(kind,b) do continue
        if strings.has_suffix(kind,"+") || strings.has_suffix(kind,"#") {
            comma:=strings.has_suffix(kind,"#")
            aa,bb:=split_top_level(a),split_top_level(b)
            if comma { aa=css_value_commas(a); bb=css_value_commas(b) }
            if len(aa)!=len(bb) do break
            values:=make([]string,len(aa),context.temp_allocator)
            for v,i in aa do values[i]=registered_interpolate(kind[:len(kind)-1],v,bb[i],t,font,vw,vh)
            return strings.join(values,comma ? ", " : " ",context.temp_allocator)
        }
        switch kind {
        case "<number>","<integer>":
            x,xok:=css_number(a); y,yok:=css_number(b)
            if xok && yok {
                n:=x+(y-x)*f64(t)
                if kind=="<integer>" do n=math.floor(n+0.5)
                return fmt.tprintf("%g",n)
            }
        case "<length>","<length-percentage>":
            x,xp,xok:=parse_len_linear(a,font,vw,vh); y,yp,yok:=parse_len_linear(b,font,vw,vh)
            if xok && yok {
                px,pct:=x+(y-x)*t,xp+(yp-xp)*t
                if pct==0 do return fmt.tprintf("%gpx",px/g_zoom)
                if px==0 do return fmt.tprintf("%g%%",pct*100)
                return fmt.tprintf("calc(%gpx + %g%%)",px/g_zoom,pct*100)
            }
        case "<color>":
            x,xok:=css.mix_input(strings.to_lower(a,context.temp_allocator),0)
            y,yok:=css.mix_input(strings.to_lower(b,context.temp_allocator),0)
            if xok && yok {
                left,right:=css.mix_to_space(x.v,"oklab"),css.mix_to_space(y.v,"oklab")
                alpha:=x.alpha+(y.alpha-x.alpha)*t
                value:[3]f32
                if alpha>0 do value=(left*x.alpha*(1-t)+right*y.alpha*t)/alpha
                return fmt.tprintf("oklab(%g %g %g / %g)",value[0],value[1],value[2],clamp(alpha,0,1))
            }
        case "<percentage>","<angle>","<time>","<resolution>":
            x,xok:=cq_typed_number(kind,a); y,yok:=cq_typed_number(kind,b)
            if xok && yok {
                unit:="%"
                switch kind { case "<angle>":unit="deg"; case "<time>":unit="s"; case "<resolution>":unit="dppx" }
                return fmt.tprintf("%g%s",x+(y-x)*f64(t),unit)
            }
        }
    }
    return t<0.5 ? a : b
}

registered_animation_make :: proc(a:^Anim,kf:[]css.Keyframe_Set,vars:map[string]string,decls:map[string]string,c:Computed,vw,vh:f32) {
    set:^css.Keyframe_Set
    for &s in kf do if s.name==a.name do set=&s
    if set==nil do return
    effect:=Registered_Animation{font=c.font_size,vw=vw,vh=vh,color=c.color}
    for name,reg in g_registered_values {
        if decls[strings.concatenate({"\x01important:",name},context.temp_allocator)]=="1" do continue
        track:=Registered_Track{name=name,syntax=reg.syntax,base=vars[name]}
        for st in set.stops {
            raw,found:=st.decls[name]; if !found do continue
            if _,important:=css.split_important(raw); important do continue
            value,ok:=css.substitute_vars(raw,vars)
            if !ok || !css.property_value_matches(reg.syntax,value) do continue
            value=cq_registered_canonical(reg.syntax,value,c)
            stop:=Registered_Stop{pct=st.pct,value=value}
            if tm,ok:=parse_timing(st.decls["animation-timing-function"]); ok { stop.timing=tm; stop.has_timing=true }
            if track.stops==nil do track.stops=make([dynamic]Registered_Stop,context.temp_allocator)
            append(&track.stops,stop)
        }
        if len(track.stops)>0 {
            if effect.tracks==nil do effect.tracks=make([dynamic]Registered_Track,context.temp_allocator)
            append(&effect.tracks,track)
        }
    }
    if len(effect.tracks)==0 do return
    effect.targets=make([dynamic]CSS_Atom,context.temp_allocator)
    for prop in ([]string{"opacity","color","background-color","transform"}) {
        if decls[strings.concatenate({"\x01important:",prop},context.temp_allocator)]=="1" do continue
        value:=decls[strings.concatenate({"\x01specified:",prop},context.temp_allocator)]
        if has,_:=css.variable_syntax(value); has do append(&effect.targets,CSS_Atom{prop,value})
    }
    if len(effect.targets)==0 do return
    effect.vars=vars
    a.registered=registered_animation_clone(&effect)
}

registered_animation_clone :: proc(src:^Registered_Animation) -> ^Registered_Animation {
    if src==nil do return nil
    result:=new(Registered_Animation); result^=src^
    result.tracks=nil; result.targets=nil; result.vars=make(map[string]string)
    for k,v in src.vars do result.vars[strings.clone(k)]=strings.clone(v)
    for t in src.tracks {
        track:=Registered_Track{strings.clone(t.name),strings.clone(t.syntax),strings.clone(t.base),nil}
        for s in t.stops { stop:=s; stop.value=strings.clone(s.value); append(&track.stops,stop) }
        append(&result.tracks,track)
    }
    for t in src.targets do append(&result.targets,CSS_Atom{strings.clone(t.name),strings.clone(t.value)})
    return result
}

registered_animation_free :: proc(e:^Registered_Animation) {
    if e==nil do return
    for k,v in e.vars { delete(k); delete(v) }; delete(e.vars)
    for t in e.tracks {
        delete(t.name); delete(t.syntax); delete(t.base)
        for s in t.stops do delete(s.value)
        delete(t.stops)
    }
    for t in e.targets { delete(t.name); delete(t.value) }
    delete(e.tracks); delete(e.targets); free(e)
}

registered_animation_sample :: proc(a:^Anim,progress:f32,out:^Anim_Eval,width,height:f32) {
    e:=a.registered; if e==nil do return
    vars:=make(map[string]string,len(e.vars),context.temp_allocator)
    for k,v in e.vars do vars[k]=v
    for track in e.tracks {
        left,right:=Registered_Stop{pct=0,value=track.base},Registered_Stop{pct=1,value=track.base}
        for s in track.stops {
            if s.pct<=progress do left=s
            if s.pct>progress && s.pct<=right.pct do right=s
            if s.pct==1 && right.pct==1 do right=s
        }
        t:=right.pct>left.pct ? (progress-left.pct)/(right.pct-left.pct) : 0
        t=timing_eval(left.has_timing ? left.timing : a.timing,t)
        vars[track.name]=registered_interpolate(track.syntax,left.value,right.value,t,e.font,e.vw,e.vh)
    }
    for target in e.targets {
        v,ok:=css.substitute_vars(target.value,vars)
        if !ok || !css_declaration_valid(target.name,v) do continue
        switch target.name {
        case "opacity":
            if out.has_op do continue
            n,ok:=css_number(v)
            if strings.has_suffix(v,"%") { n,ok=css_number(v[:len(v)-1]); n/=100 }
            if ok { out.has_op=true; out.op=clamp(f32(n),0,1) }
        case "color","background-color":
            if target.name=="color" && out.has_col || target.name=="background-color" && out.has_bg do continue
            color,ok:=parse_color_cc(v,e.color)
            if ok {
                if target.name=="color" { out.has_col=true; out.col=color }
                else { out.has_bg=true; out.bg=color }
            }
        case "transform":
            if out.has_xform do continue
            c:=Computed{transform_sx=1,transform_sy=1}
            parse_transform(&c,v,e.font,e.vw,e.vh)
            out.has_xform=true; out.xform=x_resolve(c.xform,width,height)
            if c.xform!=nil { delete(c.xform.ops); free(c.xform) }
        }
    }
}
