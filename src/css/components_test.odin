package css

import "core:testing"

@(test)
value_component_consumers_preserve_lexical_boundaries :: proc(t:^testing.T) {
    for c in ([]struct {text:string,separator:u8,count:int}{
        {"a,func(b,c),url(data:image/a,b)",',',3},
        {"a\\,b,c",',',2},
        {"\"a,b\", c",',',2},
        {"a/*,*/b,c",',',2},
        {"1px/**/2px calc(3px + 4px)",0,3},
        {"url(a\\ b) no-repeat",0,2},
        {"20px / calc(2 / 1) / \"a/b\"",'/',3},
        {"a,",',',2},
        {"[a,b],{c,d},e",',',3},
    }) {
        values:=value_components(c.text,c.separator)
        testing.expectf(t,len(values)==c.count,"%s: %v",c.text,values)
    }
}
