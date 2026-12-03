package ui

import "core:testing"
import "core:fmt"
import css "../css"
import html "../html"
import dom "../dom"
import js "../js"

@(test)
css_completion_rejects_invalid_values :: proc(t: ^testing.T) {
    for c in ([][2]string{
        {"filter","blur(-1px)"},{"filter","blur(1%)"},{"filter","blur(1px, 2px)"},
        {"filter","unknown(1)"},{"filter","opacity(-1)"},{"filter","hue-rotate(3px)"},
        {"filter","drop-shadow(0 0 1px 2px)"},{"filter","drop-shadow(0 0, 1px 2px)"},
        {"backdrop-filter","none blur(1px)"},{"filter","url(a b)"},
        {"border-image","url(a) -1"},{"border-image","10 / -2 / 1"},
        {"border-image","10 / 1 / 2%"},{"border-image","url(a) / 2"},
        {"border-image-slice","fill"},{"border-image-slice","1 fill fill"},
        {"border-image-width","1 2 3 4 5"},{"border-image-outset","auto"},
        {"border-image-repeat","stretch repeat round"},{"border-image-source","red"},
        {"mask","red"},{"mask","url(a) url(b)"},{"mask","alpha luminance"},
        {"mask","left / -1px"},{"mask","left / cover auto"},{"mask","none,"},
        {"mask","repeat-x repeat"},{"mask","no-clip no-clip"},{"mask-composite","add exclude"},
        {"grid","auto-flow / auto-flow"},{"grid","dense / 1fr"},
        {"grid","auto-flow auto-flow / 1fr"},{"grid","auto-flow / 1fr / 2fr"},
        {"grid","auto-flow 20px dense / 1fr"},{"border-image","10 round 20"},
        {"border-image","10 round / 2"},{"border-image","10 / 2 round / 1"},
    }) {
        valid,checked:=css_value_valid(c[0],c[1])
        testing.expectf(t,checked && !valid,"accepted %v",c)
        testing.expectf(t,!css_supports_decl(c[0],c[1]),"support false positive %v",c)
        testing.expectf(t,!css.supports_condition(fmt.tprintf("(%s:%s)",c[0],c[1])),"@supports false positive %v",c)
        d:=css.parse_decls(fmt.tprintf("%s:initial; %s:%s !important",c[0],c[0],c[1]),context.temp_allocator)
        testing.expectf(t,d[c[0]]=="initial","invalid duplicate won %v",c)
    }
}

@(test)
css_completion_accepts_valid_values :: proc(t: ^testing.T) {
    for c in ([][2]string{
        {"filter","blur()brightness(120%) hue-rotate(-1turn) drop-shadow(red 1px 2px 3px)"},
        {"filter","url(\"a b\") contrast(2)"},{"backdrop-filter","none"},
        {"border-image","url(a) 20% fill / auto 2 / 1px 0 round"},
        {"border-image","10 / / 2"},{"border-image","round"},
        {"border-image","10 / 2 url(a) round"},{"border-image","10 / / 2 round url(a)"},
        {"border-image-slice","fill 10 20%"},{"mask","url(a) left top / cover no-repeat alpha subtract border-box no-clip"},
        {"mask","none, url(b) center / 20px auto"},{"mask-clip","no-clip, content-box"},
        {"grid","auto-flow dense 20px / repeat(2, 1fr)"},
        {"grid","100px / dense auto-flow 10px"},{"grid","none"},
        {"grid","\"a a\" 20px / 1fr 2fr"},
    }) {
        valid,checked:=css_value_valid(c[0],c[1])
        testing.expectf(t,valid && checked,"rejected %v",c)
        testing.expectf(t,css_supports_decl(c[0],c[1]),"support false negative %v",c)
    }
}

@(test)
css_completion_property_registration :: proc(t: ^testing.T) {
    for descriptors in ([]string{
        `syntax:"<bogus>"; inherits:false; initial-value:2px`,
        `syntax:"<length>"; initial-value:2px`,
        `syntax:"<length>"; inherits:maybe; initial-value:2px`,
        `syntax:"<length>"; inherits:false; initial-value:red`,
        `syntax:"<length>"; inherits:false; initial-value:2em`,
        `syntax:"<length>"; inherits:false; initial-value:calc(1px + 2rem)`,
        `syntax:"<color>"; inherits:false; initial-value:currentColor`,
        `syntax:"<number> || <length>"; inherits:false; initial-value:2`,
        `syntax:"<transform-list>+"; inherits:false; initial-value:translateX(1px)`,
        `syntax:"<length> +"; inherits:false; initial-value:2px`,
        `syntax:"INITIAL"; inherits:false; initial-value:INITIAL`,
        `syntax:"<color>"; inherits:false; initial-value:current\43 olor`,
    }) {
        rules,_:=css.parse(fmt.tprintf("@property --x {%s}",descriptors))
        testing.expectf(t,len(rules)==0,"invalid registration %s",descriptors)
        css.free_rules(&rules)
    }
    for syntax in ([]string{`<number> | auto`,`<length>+`,`<color>#`,`*`}) do testing.expect(t,css.property_syntax_valid(syntax))
    testing.expect(t,css.property_value_matches("<length>+","1px 2px"))
    testing.expect(t,css.property_value_matches("<color>#","red, rgb(0 0 0)"))
    testing.expect(t,!css.property_value_matches("<color>#","red,"))
    testing.expect(t,css.property_value_matches("<length>+","1px/**/2px"))
    testing.expect(t,!css.property_value_matches("<length>+","1/**/px"))
    testing.expect(t,!css.property_value_matches("","1px"))
    c:=completion_computed(`@property --x {syntax:"<length>"; inherits:false; initial-value:3px}
        .a { --bad:red; --x:var(--bad); --dependent:var(--x); translate:var(--dependent) 0px }`,"p")
    testing.expect_value(t,c.transform_tx,3)
    inherited:=completion_computed(`@property --x {syntax:"<length>"; inherits:true; initial-value:3px}
        body {--x:8px} .a {--x:red; translate:var(--x) 0px}`,"p")
    testing.expect_value(t,inherited.transform_tx,8)
    initial:=completion_computed(`@property --x {syntax:"<length>"; inherits:true; initial-value:3px}
        body {--x:8px} .a {--x:initial; translate:var(--x) 0px}`,"p")
    testing.expect_value(t,initial.transform_tx,3)
}

@(test)
css_completion_cssom_components :: proc(t: ^testing.T) {
    root:=html.parse(`<div id="x"></div>`)
    defer dom.free_tree(root)
    result:=js.run_with_dom(`var s=document.getElementById('x').style;
        s.margin='1px 2px';
        var ok=s.marginLeft==='2px';
        s.marginLeft='3px';
        ok=ok && s.margin==='1px 2px 1px 3px';
        s.removeProperty('margin-top');
        ok=ok && s.margin==='' && s.marginRight==='2px';
        s.setProperty('border-image','url(a) 10 / 2 / 0 round','important');
        ok=ok && s.getPropertyPriority('border-image-slice')==='important' && s.borderImageSlice==='10';
        s.borderImageSlice='20';
        ok=ok && s.borderImage==='' && s.borderImageWidth==='2';
        s.grid='auto-flow 20px / 1fr 2fr';
        ok=ok && s.gridAutoRows==='20px' && s.gridTemplateColumns==='1fr 2fr';
        s.gridAutoRows='30px';
        ok=ok && s.grid==='auto-flow 30px / 1fr 2fr';
        s.mask='url(a) center / cover alpha';
        s.maskMode='luminance';
        ok=ok && s.mask.indexOf('luminance')>=0 && s.maskImage==='url(a)';
        s.width='var(--width)';
        ok=ok && s.width==='var(--width)';
        s.filter='blur(2px)'; s.filter='blur(-1px)';
        s.borderImage='10 / 2 url(a) round';
        ok=ok && s.borderImageSource==='url(a)' && s.borderImageWidth==='2';
        ok && s.filter==='blur(2px)' && !CSS.supports('mask','red');`,root)
    testing.expect(t,result==true)
}

completion_computed :: proc(source,tag: string) -> Computed {
    root:=html.parse(`<html><body><p class="a">x</p></body></html>`)
    defer dom.free_tree(root)
    rules,_:=css.parse(source)
    defer css.free_rules(&rules)
    styles,_:=compute_styles(root,&rules,800,600)
    return styles[dom.find_first(root,tag)]
}
