package css

import "core:testing"
import "core:strings"

mix_near :: proc(a,b: u32, tolerance: int) -> bool {
    for shift in ([]u32{0,8,16}) do if abs(int(a>>shift&255)-int(b>>shift&255))>tolerance do return false
    return true
}

@(test)
test_mix_interpolation_spaces :: proc(t: ^testing.T) {
    cases:=[]struct { text: string, rgb: u32 }{
        {"color-mix(in srgb, black, white)",0x808080},
        {"color-mix(in srgb-linear, black, white)",0xbcbcbc},
        {"color-mix(in oklab, black, white)",0x636363},
        {"color-mix(in lab, black, white)",0x777777},
        {"color-mix(in oklab, red, blue)",0x8c53a2},
        {"color-mix(in hsl shorter hue, red, blue)",0xff00ff},
        {"color-mix(in hsl longer hue, red, blue)",0x00ff00},
        {"color-mix(in hsl increasing hue, red, blue)",0x00ff00},
        {"color-mix(in hsl decreasing hue, red, blue)",0xff00ff},
        {"color-mix(in xyz-d65, black, white)",0xbcbcbc},
        {"color-mix(in xyz-d50, black, white)",0xbcbcbc},
        {"color-mix(in oklch, oklch(0.6 0.1 20), oklch(0.6 0.1 80))",0xb06d47},
    }
    for c in cases {
        rgb,ok:=parse_color(c.text)
        testing.expectf(t,ok && mix_near(rgb,c.rgb,2),"%s: got %x expected %x",c.text,rgb,c.rgb)
    }
}

@(test)
test_mix_precision_alpha_and_percentages :: proc(t: ^testing.T) {
    cases:=[]struct { text: string, rgb: u32, alpha: u32 }{
        {"color-mix(in srgb, red 25%, blue)",0x4000bf,0},
        {"color-mix(in srgb, 25% red, blue)",0x4000bf,0},
        {"color-mix(in srgb, red 20%, blue 20%)",0x800080,102},
        {"color-mix(in srgb, red 80%, blue 80%)",0x800080,0},
        {"color-mix(in srgb, rgb(255 0 0 / 0), blue)",0x0000ff,128},
        {"color-mix(in srgb, #f000, blue)",0x0000ff,128},
        {"color-mix(in srgb, color-mix(in srgb, red 0%, transparent), blue)",0x0000ff,128},
        {"color-mix(in srgb, color(srgb 0.001 0 0), color(srgb 0.009 0 0))",0x010000,0},
        {"color-mix(in hsl, hsl(0.5turn 100% 50%), hsl(180deg 100% 50%))",0x00ffff,0},
    }
    for c in cases {
        rgb,ok:=parse_color(c.text)
        testing.expectf(t,ok && mix_near(rgb,c.rgb,1) && (rgb>>24)==c.alpha,"%s: got %x",c.text,rgb)
    }
}

@(test)
test_mix_reject_invalid_method_weights_and_recursion :: proc(t: ^testing.T) {
    for value in ([]string{
        "color-mix(in madeup, red, blue)","color-mix(srgb, red, blue)",
        "color-mix(in srgb longer hue, red, blue)","color-mix(in hsl bogus hue, red, blue)",
        "color-mix(in srgb, red 0%, blue 0%)","color-mix(in srgb, red -10%, blue)",
        "color-mix(in srgb, red 101%, blue)","color-mix(in srgb, red 2x%, blue)",
        "color-mix(in srgb, red, blue, green)","color-mix(in srgb, red, blue) garbage",
    }) {
        _,ok:=parse_color(value)
        testing.expectf(t,!ok,"accepted invalid mix: %s",value)
    }
    nested := "red"
    for _ in 0..<40 do nested = strings.concatenate({"color-mix(in srgb,", nested, ",blue)"},context.temp_allocator)
    _,ok:=parse_color(nested)
    testing.expect(t,!ok,"bound recursive mixtures")
}
