package css

import "core:math"
import "core:strconv"
import "core:strings"

// Keep mixing in floating point until the final conversion to the renderer's
// sRGB format. In particular, nested mixes must not quantize their operands.
Mix_Color :: struct { v: [3]f32, alpha: f32 }

mix_encode :: proc(c: Mix_Color) -> u32 {
    rgb := encode_srgb(c.v[0], c.v[1], c.v[2])
    a := c.alpha >= 0.999 ? u32(0) : u32(clamp(c.alpha*255+0.5, 1, 255))
    return rgb | a<<24
}

parse_color_mix :: proc(v: string) -> (u32, bool) {
    c, ok := color_mix_value(v, 0)
    return mix_encode(c), ok
}

mix_number :: proc(s: string, scale: f32) -> (f32, bool) {
    pct := strings.has_suffix(s, "%")
    n := pct ? s[:len(s)-1] : s
    x, ok := strconv.parse_f64(n)
    if !ok || math.is_nan(x) || math.is_inf(x) do return 0, false
    return f32(x)*(pct ? scale/100 : 1), true
}

mix_operand :: proc(part: string, depth: int) -> (Mix_Color, f32, bool) {
    fields := fields_top(strings.trim_space(part))
    p: f32 = -1
    if len(fields) == 0 do return {}, p, false
    if strings.has_suffix(fields[len(fields)-1], "%") {
        n, ok := mix_number(fields[len(fields)-1], 1)
        if !ok || n < 0 || n > 1 do return {}, p, false
        p = n
        fields = fields[:len(fields)-1]
    } else if strings.has_suffix(fields[0], "%") {
        n, ok := mix_number(fields[0], 1)
        if !ok || n < 0 || n > 1 do return {}, p, false
        p = n
        fields = fields[1:]
    }
    c, ok := mix_input(strings.join(fields, " ", context.temp_allocator), depth)
    return c, p, ok
}

color_mix_value :: proc(v: string, depth: int) -> (Mix_Color, bool) {
    if depth > 32 || !strings.has_prefix(v, "color-mix(") || !strings.has_suffix(v, ")") do return {}, false
    parts := split_commas_top(v[10:len(v)-1])
    if len(parts) != 3 do return {}, false
    method := strings.fields(strings.trim_space(parts[0]), context.temp_allocator)
    if len(method) < 2 || method[0] != "in" do return {}, false
    space := method[1]
    polar := space == "lch" || space == "oklch" || space == "hsl" || space == "hwb"
    switch space {
    case "srgb", "srgb-linear", "oklab", "oklch", "lab", "lch", "xyz", "xyz-d65", "xyz-d50", "hsl", "hwb":
    case: return {}, false
    }
    hue := "shorter"
    if len(method) != 2 {
        if !polar || len(method) != 4 || method[3] != "hue" do return {}, false
        hue = method[2]
        if hue != "shorter" && hue != "longer" && hue != "increasing" && hue != "decreasing" do return {}, false
    }
    a, p, ok1 := mix_operand(parts[1], depth+1)
    b, q, ok2 := mix_operand(parts[2], depth+1)
    if !ok1 || !ok2 do return {}, false
    if p < 0 && q < 0 { p = 0.5; q = 0.5 }
    else if p < 0 { p = 1-q }
    else if q < 0 { q = 1-p }
    sum := p+q
    if sum <= 0 do return {}, false
    p /= sum; q /= sum
    av, bv := mix_to_space(a.v, space), mix_to_space(b.v, space)
    w1, w2 := p*a.alpha, q*b.alpha
    alpha := w1+w2
    result: [3]f32
    if alpha > 0 do for i in 0..<3 do result[i] = (av[i]*w1+bv[i]*w2)/alpha
    if polar {
        // Cylindrical coordinates store hue in the third component here.
        // Hue is never premultiplied. Achromatic operands borrow the other hue.
        powerless_a := space == "hsl" ? av[0] < 0.00001 : (space == "hwb" ? av[0]+av[1] >= 0.99999 : av[1] < 0.00001)
        powerless_b := space == "hsl" ? bv[0] < 0.00001 : (space == "hwb" ? bv[0]+bv[1] >= 0.99999 : bv[1] < 0.00001)
        if powerless_a do av[2] = bv[2]
        if powerless_b do bv[2] = av[2]
        d := bv[2]-av[2]
        switch hue {
        case "shorter": if d > 180 do av[2] += 360; else if d < -180 do bv[2] += 360
        case "longer": if d >= 0 && d < 180 do av[2] += 360; else if d <= 0 && d > -180 do bv[2] += 360
        case "increasing": if d < 0 do bv[2] += 360
        case "decreasing": if d > 0 do av[2] += 360
        }
        result[2] = mix_hue(av[2]*p+bv[2]*q)
    }
    return {mix_from_space(result, space), alpha*min(sum, 1)}, true
}

mix_hue :: proc(h: f32) -> f32 { return h-math.floor(h/360)*360 }
mix_gamma :: proc(x: f32) -> f32 {
    a := abs(x)
    y := a <= 0.0031308 ? a*12.92 : 1.055*math.pow(a, 1.0/2.4)-0.055
    return x < 0 ? -y : y
}
MIX_RGB_XYZ :: [9]f32{0.4123908,0.35758434,0.18048079, 0.21263901,0.71516868,0.07219232, 0.01933082,0.11919478,0.95053215}
MIX_D65_D50 :: [9]f32{1.0479298,0.0229468,-0.0501922, 0.0296278,0.9904345,-0.0170738, -0.009243,0.0150552,0.7518743}

mix_to_space :: proc(v: [3]f32, space: string) -> [3]f32 {
    r,g,b := v[0],v[1],v[2]
    switch space {
    case "srgb": return {mix_gamma(r),mix_gamma(g),mix_gamma(b)}
    case "srgb-linear": return v
    case "oklab", "oklch":
        l,a,c := oklab_from_linear(r,g,b)
        if space == "oklch" do return {l,math.sqrt(a*a+c*c),mix_hue(math.atan2(c,a)*180/math.PI)}
        return {l,a,c}
    case "hsl", "hwb":
        r,g,b = mix_gamma(r),mix_gamma(g),mix_gamma(b)
        hi,lo := max(r,max(g,b)),min(r,min(g,b))
        d := hi-lo
        h: f32
        if d > 0 {
            if hi == r do h = (g-b)/d
            else if hi == g do h = (b-r)/d+2
            else do h = (r-g)/d+4
        }
        if space == "hwb" do return {lo,1-hi,mix_hue(h*60)}
        l := (hi+lo)/2
        s := d == 0 ? f32(0) : d/(1-abs(2*l-1))
        return {s,l,mix_hue(h*60)}
    }
    x,y,z := mat3_apply(MIX_RGB_XYZ,r,g,b)
    if space == "xyz" || space == "xyz-d65" do return {x,y,z}
    x,y,z = mat3_apply(MIX_D65_D50,x,y,z)
    if space == "xyz-d50" do return {x,y,z}
    f :: proc(x: f32) -> f32 { return x > 216.0/24389 ? math.pow(x,1.0/3) : (24389.0/27*x+16)/116 }
    fx,fy,fz := f(x/0.9642956764),f(y),f(z/0.8251046025)
    l,a,c := 116*fy-16,500*(fx-fy),200*(fy-fz)
    if space == "lch" do return {l,math.sqrt(a*a+c*c),mix_hue(math.atan2(c,a)*180/math.PI)}
    return {l,a,c}
}

mix_from_space :: proc(v: [3]f32, space: string) -> [3]f32 {
    x,y,z := v[0],v[1],v[2]
    switch space {
    case "srgb": return {srgb_to_linear(x),srgb_to_linear(y),srgb_to_linear(z)}
    case "srgb-linear": return v
    case "oklab", "oklch":
        if space == "oklch" do y,z = y*math.cos(z*math.PI/180),y*math.sin(z*math.PI/180)
        r,g,b,_ := oklab_linear(x,y,z)
        return {r,g,b}
    case "hsl", "hwb":
        h := mix_hue(z)/60
        c := space == "hsl" ? (1-abs(2*y-1))*x : 1-x-y
        m := space == "hsl" ? y-c/2 : x
        if space == "hwb" && x+y >= 1 do return mix_from_space({x/(x+y),x/(x+y),x/(x+y)},"srgb")
        k := c*(1-abs(h-math.floor(h/2)*2-1))
        rgb: [3]f32
        switch int(h) { case 0: rgb={c,k,0}; case 1: rgb={k,c,0}; case 2: rgb={0,c,k}; case 3: rgb={0,k,c}; case 4: rgb={k,0,c}; case: rgb={c,0,k} }
        return mix_from_space({rgb[0]+m,rgb[1]+m,rgb[2]+m},"srgb")
    case "lab", "lch":
        if space == "lch" do y,z = y*math.cos(z*math.PI/180),y*math.sin(z*math.PI/180)
        fy := (x+16)/116
        f :: proc(t: f32) -> f32 { return t*t*t > 216.0/24389 ? t*t*t : (116*t-16)/(24389.0/27) }
        x,y,z = f(fy+y/500)*0.9642956764,f(fy),f(fy-z/200)*0.8251046025
        x,y,z = mat3_apply(D50_TO_D65,x,y,z)
    case "xyz-d50": x,y,z = mat3_apply(D50_TO_D65,x,y,z)
    }
    r,g,b := mat3_apply(XYZ65_TO_LSRGB,x,y,z)
    return {r,g,b}
}

mix_input :: proc(v: string, depth: int) -> (Mix_Color, bool) {
    if depth > 32 do return {}, false
    if v == "transparent" do return {{},0}, true
    if strings.has_prefix(v,"color-mix(") do return color_mix_value(v,depth)
    open := strings.index_byte(v,'(')
    if open >= 0 {
        if !strings.has_suffix(v,")") do return {},false
        name := v[:open]
        toks,ok := func_tokens(v)
        if !ok do return {},false
        space := name
        if name == "color" {
            if len(toks)<4 do return {},false
            space=toks[0]; toks=toks[1:]
        }
        direct := space == "lab" || space == "lch" || space == "oklab" || space == "oklch" || space == "srgb" || space == "srgb-linear" || space == "xyz" || space == "xyz-d65" || space == "xyz-d50" || space == "rgb" || space == "rgba" || space == "hsl" || space == "hsla" || space == "hwb"
        if direct {
            if len(toks)!=3 && len(toks)!=4 do return {},false
            scales: [3]f32 = {1,1,1}
            if space == "lab" do scales={100,125,125}
            if space == "lch" do scales={100,150,1}
            if space == "oklab" || space == "oklch" do scales={1,0.4,0.4}
            if space == "rgb" || space == "rgba" do scales={255,255,255}
            vals: [3]f32
            for tok,i in toks[:3] {
                number:=tok
                angle: f32 = 1
                is_hue := ((space=="hsl" || space=="hsla" || space=="hwb") && i==0) || ((space=="lch" || space=="oklch") && i==2)
                if is_hue {
                    for unit in ([]string{"grad","turn","rad","deg"}) {
                        if !strings.has_suffix(number,unit) do continue
                        switch unit { case "grad": angle=0.9; case "turn": angle=360; case "rad": angle=180/math.PI }
                        number=number[:len(number)-len(unit)]; break
                    }
                    if strings.has_suffix(number,"%") do return {},false
                }
                n,good := mix_number(number,scales[i])
                if !good do return {},false
                vals[i]=n*angle
            }
            alpha: f32 = 1
            if len(toks)==4 {
                a,good:=mix_number(toks[3],1)
                if !good do return {},false
                alpha=clamp(a,0,1)
            }
            if space=="rgb" || space=="rgba" { for &n in vals do n=clamp(n/255,0,1); space="srgb" }
            if space=="hsl" || space=="hsla" { vals={clamp(vals[1],0,1),clamp(vals[2],0,1),vals[0]}; space="hsl" }
            else if space=="hwb" { vals={clamp(vals[1],0,1),clamp(vals[2],0,1),vals[0]} }
            return {mix_from_space(vals,space),alpha},true
        }
    }
    if strings.has_prefix(v,"light-dark(") && strings.has_suffix(v,")") {
        choices:=split_commas_top(v[11:len(v)-1])
        if len(choices)!=2 do return {},false
        return mix_input(strings.trim_space(choices[g_dark_scheme ? 1 : 0]),depth+1)
    }
    c,ok:=parse_color(v)
    if !ok do return {},false
    a: f32 = 1
    if c>>24 != 0 do a=f32(c>>24)/255
    if strings.has_prefix(v,"#") {
        if len(v)==5 && v[4]=='0' do a=0
        if len(v)==9 && v[7:] == "00" do a=0
    }
    return {mix_from_space({f32(c>>16&255)/255,f32(c>>8&255)/255,f32(c&255)/255},"srgb"),a},true
}
