package ui

import "core:testing"
import "core:strings"
import css "../css"
import html "../html"
import dom "../dom"
import js "../js"

@(test)
cssom_pending_edit_computes_original_shorthand :: proc(t:^testing.T) {
    root:=html.parse("<html><body><div id=\"x\" style=\"margin:var(--m) !important\"></div></body></html>")
    defer dom.free_tree(root)
    result:=js.run_with_dom("var s=document.getElementById('x').style;"+
        "var ok=s.margin==='var(--m)' && s.marginTop==='' && s.getPropertyPriority('margin-top')==='important';"+
        "s.marginLeft='9px';"+
        "ok=ok && s.margin==='' && s.marginRight==='' && s.marginLeft==='9px';"+
        "ok=ok && s.getPropertyPriority('margin-right')==='important';"+
        "s.setProperty('--m','1px 2px 3px 4px'); ok;",root)
    testing.expect(t,result==true)
    rules,_:=css.parse("div {margin:55px;--m:7px 8px}")
    defer css.free_rules(&rules)
    styles,_:=compute_styles(root,&rules,800,600)
    defer { free_styles(styles) }
    c:=styles[dom.find_first(root,"div")]
    testing.expect_value(t,c.margin[0],f32(1))
    testing.expect_value(t,c.margin[1],f32(2))
    testing.expect_value(t,c.margin[2],f32(3))
    testing.expect_value(t,c.margin[3],f32(9))
}

@(test)
cssom_pending_remove_invalid_and_attribute_reset :: proc(t:^testing.T) {
    root:=html.parse("<div id=\"x\"></div>"); defer dom.free_tree(root)
    testing.expect(t,js.run_with_dom("var e=document.getElementById('x'),s=e.style;"+
        "s.padding='var(--p)'; s.removeProperty('padding-top');"+
        "var ok=s.padding==='' && s.paddingLeft==='';"+
        "s.setProperty('--p','-1px'); s.paddingRight='6px';"+
        "ok && s.paddingRight==='6px';",root)==true)
    rules,_:=css.parse("div {padding:30px}"); defer css.free_rules(&rules)
    styles,_:=compute_styles(root,&rules)
    c:=styles[dom.find_first(root,"div")]
    testing.expect_value(t,c.padding[0],f32(30))
    testing.expect_value(t,c.padding[1],f32(6))
    testing.expect_value(t,c.padding[2],f32(0))
    testing.expect_value(t,c.padding[3],f32(0))
    free_styles(styles)
    testing.expect(t,js.run_with_dom("var e=document.getElementById('x');e.setAttribute('style','padding:4px');"+
        "e.style.paddingLeft==='4px';",root)==true)
    testing.expect(t,!dom.find_first(root,"div").style_block_valid)
}

@(test)
cssom_font_animation_inverse_serialization :: proc(t:^testing.T) {
    root:=html.parse("<div id=\"x\"></div>"); defer dom.free_tree(root)
    result:=js.run_with_dom("var s=document.getElementById('x').style;"+
        "s.font='italic small-caps bold condensed 16px/1.5 \"Test Family\", serif'; s.fontSize='20px';"+
        "var f=s.font,ok=f.indexOf('20px')>=0 && f.indexOf('Test Family')>=0;"+
        "s.font=f; ok=ok && s.fontWeight==='bold' && s.lineHeight==='1.5' && s.fontStretch==='condensed';"+
        "s.fontFeatureSettings='\"liga\" 0';ok=ok && s.font==='';"+
        "s.animation='1s ease ease, Slide 2s'; s.animationDelay='-1s, 0s';"+
        "var a=s.animation;ok=ok && a!=='';s.animation=a;"+
        "ok=ok && s.animationName==='ease, Slide' && s.animationDelay==='-1s, 0s';"+
        "s.animationDuration='1s';ok=ok && s.animation==='';"+
        "s.transition='opacity 1s linear';s.transitionDelay='2s';var tr=s.transition;s.transition=tr;"+
        "ok && s.transitionProperty==='opacity' && s.transitionDelay==='2s';",root)
    testing.expectf(t,result==true,"result: %v",result)
}

@(test)
css_register_property_document_cascade :: proc(t:^testing.T) {
    root:=html.parse("<html><body><div id=\"x\"><span></span></div></body></html>")
    defer dom.free_tree(root)
    result:=js.run_with_dom("CSS.registerProperty({name:'--n',syntax:'<number>',inherits:false,initialValue:'0.4'});"+
        "CSS.registerProperty({name:'--m',syntax:'<length>',inherits:true,initialValue:'3px'});"+
        "var duplicate=false,invalid=0;"+
        "try{CSS.registerProperty({name:'--n',inherits:true})}catch(e){duplicate=e.name==='InvalidModificationError'}"+
        "for(var definition of [{name:'bad',inherits:true},{name:'--bad',inherits:true,syntax:'<bogus>'},"+
          "{name:'--bad',inherits:true,syntax:'<length>',initialValue:'2em'},"+
          "{name:'--bad',inherits:true,syntax:'<length>',initialValue:'red'},"+
          "{name:'--bad',inherits:true,initialValue:'x; color:red'},"+
          "{name:'--bad',inherits:true,initialValue:'red !important'}]){"+
          "try{CSS.registerProperty(definition)}catch(e){if(e.name==='SyntaxError')invalid++}}"+
        "duplicate && invalid===6;",root)
    testing.expectf(t,result==true,"result: %v, registrations: %v",result,len(root.property_registrations))
    rules,_:=css.parse("@property --n {syntax:\"<number>\";inherits:true;initial-value:0.1}"+
        "div {--n:0.8;--m:8px} span {--n:red;opacity:var(--n);margin-left:var(--m)}")
    defer css.free_rules(&rules)
    styles,_:=compute_styles(root,&rules)
    defer { free_styles(styles) }
    c:=styles[dom.find_first(root,"span")]
    testing.expect(t,abs(c.opacity-0.4)<0.001)
    testing.expect_value(t,c.margin[3],f32(8))
    other:=html.parse("<div></div>"); defer dom.free_tree(other)
    testing.expect_value(t,len(other.property_registrations),0)
}

@(test)
registered_types_interpolation :: proc(t:^testing.T) {
    for c in ([][4]string{
        {"<number>","1","3","2"},{"<integer>","-2","1","0"},
        {"<angle>","0turn","180deg","90deg"},{"<time>","100ms","1s","0.55s"},
        {"<length>","1in","4px","50px"},{"<length>+","2px 4px","6px 8px","4px 6px"},
        {"<number> | auto","auto","3","3"},
    }) { testing.expect_value(t,registered_interpolate(c[0],c[1],c[2],0.5),c[3]) }
    mixed:=registered_interpolate("<length-percentage>","10px","50%",0.5)
    testing.expect(t,strings.contains(mixed,"5px") && strings.contains(mixed,"25%"))
}

@(test)
registered_animation_resolves_consumers_each_sample :: proc(t:^testing.T) {
    root:=html.parse("<div></div>"); defer dom.free_tree(root)
    rules,kf:=css.parse("@property --n {syntax:\"<number>\";inherits:false;initial-value:0.2}"+
        "@property --x {syntax:\"<length>\";inherits:false;initial-value:0px}"+
        "div {animation:A 2s linear both;opacity:var(--n);transform:translateX(var(--x))}"+
        "@keyframes A {from {--n:0;--x:0px} to {--n:1;--x:100px}}")
    defer { css.free_rules(&rules); css.free_keyframes(&kf) }
    styles,_:=compute_styles(root,&rules,800,600,kf[:]); defer { free_styles(styles) }
    c:=styles[dom.find_first(root,"div")]
    e:=eval_anim(&c.anim,1)
    testing.expectf(t,e.has_op && abs(e.op-0.5)<0.001,"anim=%v n=%v effect=%v eval=%v",c.anim.name,c.anim.n,c.anim.registered,e)
    testing.expect(t,e.has_xform && abs(e.xform[0,3]-50)<0.001)
    layout:=build_layout(root,styles,""); defer free_layout(layout)
    animation_step_tree(layout,1)
    free_styles(styles); styles=nil
    sampled:=false
    visit :: proc(b:^Box,out:^bool) {
        if b==nil do return
        for &p in b.animations { e:=eval_anim(&p.anim,p.elapsed); if e.has_op && abs(e.op-0.5)<0.001 do out^=true }
        for child in b.children do visit(child,out)
    }
    visit(layout,&sampled); testing.expect(t,sampled)
}

@(test)
css_register_dictionary_and_restyle :: proc(t:^testing.T) {
    root:=html.parse("<html><body><div></div></body></html>"); defer dom.free_tree(root)
    tab:=Tab{dom=root,css_text="div{opacity:var(--late,0.9)}"}
    defer { free_layout(tab.layout); free_styles(tab.styles); tab_drop_rules(&tab); js_style_source_clear() }
    restyle_tab(&tab,400,300)
    node:=dom.find_first(root,"div")
    testing.expect(t,abs(tab.styles[node].opacity-0.9)<0.001)
    before:=dom.fingerprint(root)
    result:=js.run_with_dom("var count=0;"+
        "for(var bad of [undefined,null,3,{}, {name:'--missing'}]){"+
        "try{CSS.registerProperty(bad)}catch(e){if(e instanceof TypeError)count++}}"+
        "var order='';CSS.registerProperty({get inherits(){order+='i';return false},"+
        "get initialValue(){order+='v';return '0.3'},get name(){order+='n';return '--late'},"+
        "get syntax(){order+='s';return '<number>'}});"+
        "CSS.registerProperty({name:'--universal',inherits:true});count===5&&order==='ivns';",root)
    testing.expectf(t,result==true,"%v",result)
    testing.expect(t,dom.fingerprint(root)!=before)
    restyle_tab(&tab,400,300)
    testing.expect(t,abs(tab.styles[node].opacity-0.3)<0.001)
}

@(test)
registered_animation_timing_and_explicit_consumer_priority :: proc(t:^testing.T) {
    root:=html.parse("<div></div>"); defer dom.free_tree(root)
    rules,kf:=css.parse("@property --n{syntax:\"<number>\";inherits:false;initial-value:0}"+
        "div{animation:A 2s linear both;opacity:var(--n)}"+
        "@keyframes A{from{--n:0;animation-timing-function:steps(2,end)}to{--n:1}}")
    defer { css.free_rules(&rules); css.free_keyframes(&kf) }
    styles,_:=compute_styles(root,&rules,800,600,kf[:]); defer free_styles(styles)
    c:=styles[dom.find_first(root,"div")]
    testing.expect_value(t,eval_anim(&c.anim,0.5).op,f32(0))
    testing.expect_value(t,eval_anim(&c.anim,1.5).op,f32(0.5))
    c.anim.stops[0].has_opacity=true; c.anim.stops[0].opacity=0.8
    c.anim.stops[1].has_opacity=true; c.anim.stops[1].opacity=0.8
    testing.expect_value(t,eval_anim(&c.anim,1).op,f32(0.8))
}
