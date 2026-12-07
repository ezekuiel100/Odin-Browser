package ui

import "core:strings"
import dom "../dom"

Motion_Values :: struct { values: [12]string }
MOTION_PROPERTIES :: [12]string{"animation-name","animation-duration","animation-delay","animation-timing-function","animation-iteration-count","animation-direction","animation-fill-mode","animation-play-state","transition-property","transition-duration","transition-delay","transition-timing-function"}
MOTION_DEFAULTS :: [12]string{"none","0s","0s","ease","1","normal","none","running","all","0s","0s","ease"}

// Copy computed values, never their used layout sizes. Percentage coefficients,
// font identities and flags travel with the property they describe.
css_property_inherited :: proc(prop: string) -> bool {
    return css_value_keyword(prop, "color caret-color accent-color font-size font-family font-style font-weight font-kerning font-feature-settings font-variation-settings hyphens line-height letter-spacing word-spacing text-transform white-space overflow-wrap word-wrap word-break visibility text-align text-align-last text-indent text-wrap quotes direction writing-mode text-orientation cursor pointer-events tab-size text-shadow list-style-type list-style-position list-style-image border-collapse empty-cells caption-side text-underline-offset text-underline-position text-decoration-skip-ink fill stroke stroke-width fill-opacity stroke-opacity stroke-linecap stroke-linejoin fill-rule stroke-dasharray stroke-dashoffset stroke-miterlimit shape-rendering")
}

css_wide_copy :: proc(dst, src: ^Computed, prop: string) -> bool {
    switch prop {
    case "color":
        dst.color = src.color
        dst.has_color = src.has_color
    case "caret-color":
        dst.caret_color = src.caret_color
        dst.has_caret = src.has_caret
    case "accent-color":
        dst.accent_color = src.accent_color
        dst.has_accent = src.has_accent
    case "background-color":
        dst.bg = src.bg
        dst.has_bg = src.has_bg
    case "font-size":
        dst.font_size = src.font_size
        dst.has_font_size = src.has_font_size
    case "font-family":
        dst.font_family = src.font_family
        dst.font_fam_id = src.font_fam_id
        dst.has_font_family = src.has_font_family
    case "font-style":
        dst.italic = src.italic
    case "font-weight":
        dst.weight = src.weight
    case "font-feature-settings": dst.font_features = src.font_features
    case "font-variation-settings": dst.font_variations = src.font_variations
    case "hyphens": dst.hyphens = src.hyphens
    case "font-kerning":
        dst.font_kerning = src.font_kerning
    case "line-height":
        dst.line_height = src.line_height
    case "letter-spacing":
        dst.letter_spacing = src.letter_spacing
    case "word-spacing":
        dst.word_spacing = src.word_spacing
    case "text-transform":
        dst.text_transform = src.text_transform
    case "white-space":
        dst.white_space = src.white_space
    case "overflow-wrap":
        dst.break_word = src.break_word
        dst.wrap_anywhere = src.wrap_anywhere
    case "word-wrap":
        dst.break_word = src.break_word
        dst.wrap_anywhere = src.wrap_anywhere
    case "word-break":
        dst.break_all = src.break_all
    case "text-overflow":
        dst.ellipsis = src.ellipsis
    case "line-clamp":
        dst.line_clamp = src.line_clamp
    case "visibility":
        dst.invisible = src.invisible
    case "text-align":
        dst.text_align = src.text_align
    case "text-align-last":
        dst.text_align_last = src.text_align_last
        dst.has_text_align_last = src.has_text_align_last
    case "text-indent":
        dst.text_indent = src.text_indent
        dst.text_indent_pct = src.text_indent_pct
        dst.indent_each_line = src.indent_each_line
        dst.indent_hanging = src.indent_hanging
    case "text-wrap":
        dst.text_balance = src.text_balance
    case "quotes":
        dst.quotes_raw = src.quotes_raw
    case "direction":
        dst.direction = src.direction
    case "writing-mode":
        dst.writing_mode = src.writing_mode
    case "unicode-bidi":
        dst.unicode_bidi = src.unicode_bidi
    case "text-orientation":
        dst.text_orientation = src.text_orientation
    case "display":
        dst.display_none = src.display_none
        dst.display_contents = src.display_contents
        dst.display_flex = src.display_flex
        dst.display_grid = src.display_grid
        dst.display_table = src.display_table
        dst.display_table_row = src.display_table_row
        dst.display_table_cell = src.display_table_cell
        dst.display_table_rowgrp = src.display_table_rowgrp
        dst.display_inline_block = src.display_inline_block
        dst.display_block = src.display_block
        dst.display_inline = src.display_inline
        dst.display_inline_level = src.display_inline_level
    case "position":
        dst.position = src.position
    case "box-sizing":
        dst.box_sizing = src.box_sizing
    case "width":
        dst.width = src.width
        dst.width_pct = src.width_pct
        dst.has_width = src.has_width
        dst.width_pct_off = src.width_pct_off
        dst.width_bd = src.width_bd
        dst.width_mc = src.width_mc
        dst.width_minc = src.width_minc
        dst.width_fit = src.width_fit
    case "height":
        dst.height = src.height
        dst.has_height = src.has_height
        dst.height_pct = src.height_pct
        dst.has_height_pct = src.has_height_pct
        dst.height_pct_off = src.height_pct_off
        dst.height_bd = src.height_bd
        dst.height_mc = src.height_mc
    case "min-width":
        dst.minw = src.minw
        dst.minw_pct = src.minw_pct
        dst.has_minw = src.has_minw
        dst.minw_pct_off = src.minw_pct_off
        dst.minw_bd = src.minw_bd
    case "max-width":
        dst.maxw = src.maxw
        dst.maxw_pct = src.maxw_pct
        dst.has_maxw = src.has_maxw
        dst.maxw_pct_off = src.maxw_pct_off
        dst.maxw_bd = src.maxw_bd
    case "min-height":
        dst.minh = src.minh
        dst.has_minh = src.has_minh
        dst.minh_pct = src.minh_pct
        dst.has_minh_pct = src.has_minh_pct
        dst.minh_pct_off = src.minh_pct_off
        dst.minh_bd = src.minh_bd
        dst.minh_mc = src.minh_mc
    case "max-height":
        dst.maxh = src.maxh
        dst.has_maxh = src.has_maxh
        dst.maxh_pct = src.maxh_pct
        dst.has_maxh_pct = src.has_maxh_pct
        dst.maxh_pct_off = src.maxh_pct_off
        dst.maxh_bd = src.maxh_bd
    case "aspect-ratio":
        dst.aspect = src.aspect
    case "flex-direction":
        dst.flex_dir = src.flex_dir
        dst.flex_reverse = src.flex_reverse
    case "flex-wrap":
        dst.flex_wrap = src.flex_wrap
        dst.flex_wrap_reverse = src.flex_wrap_reverse
    case "flex-grow":
        dst.flex_grow = src.flex_grow
    case "flex-shrink":
        dst.flex_shrink = src.flex_shrink
    case "flex-basis":
        dst.flex_basis = src.flex_basis
        dst.flex_basis_pct = src.flex_basis_pct
        dst.has_flex_basis = src.has_flex_basis
        dst.flex_basis_auto = src.flex_basis_auto
        dst.flex_basis_pct_off = src.flex_basis_pct_off
        dst.flex_basis_bd = src.flex_basis_bd
    case "order":
        dst.order = src.order
    case "align-content":
        dst.align_content = src.align_content
        dst.align_content_ovf = src.align_content_ovf
        dst.ac_stretch = src.ac_stretch
    case "justify-content":
        dst.justify = src.justify
        dst.justify_ovf = src.justify_ovf
        dst.jc_stretch = src.jc_stretch
    case "align-items":
        dst.align_items = src.align_items
        dst.align_items_ovf = src.align_items_ovf
    case "justify-items":
        dst.justify_items = src.justify_items
        dst.justify_items_ovf = src.justify_items_ovf
    case "align-self":
        dst.align_self = src.align_self
        dst.align_self_ovf = src.align_self_ovf
        dst.has_align_self = src.has_align_self
    case "justify-self":
        dst.justify_self = src.justify_self
        dst.justify_self_ovf = src.justify_self_ovf
        dst.has_justify_self = src.has_justify_self
    case "column-gap":
        dst.gap = src.gap
        dst.gap_pct = src.gap_pct
        dst.gap_frac = src.gap_frac
        dst.gap_off = src.gap_off
        dst.col_gap = src.col_gap
        dst.has_gap_col = src.has_gap_col
    case "row-gap":
        dst.row_gap = src.row_gap
        dst.row_gap_pct = src.row_gap_pct
        dst.row_gap_frac = src.row_gap_frac
        dst.row_gap_off = src.row_gap_off
        dst.has_gap_row = src.has_gap_row
    case "column-count":
        dst.col_count = src.col_count
    case "column-width":
        dst.col_width = src.col_width
    case "grid-template-columns":
        dst.grid_tracks = src.grid_tracks
        dst.grid_track_n = src.grid_track_n
        dst.grid_auto_fill = src.grid_auto_fill
        dst.grid_col_lines = src.grid_col_lines
        dst.grid_col_line_n = src.grid_col_line_n
        dst.grid_sub_cols = src.grid_sub_cols
    case "grid-template-rows":
        dst.grid_row_tracks = src.grid_row_tracks
        dst.grid_row_track_n = src.grid_row_track_n
        dst.grid_row_lines = src.grid_row_lines
        dst.grid_row_line_n = src.grid_row_line_n
        dst.grid_sub_rows = src.grid_sub_rows
    case "grid-template-areas":
        dst.grid_areas = src.grid_areas
        dst.grid_area_n = src.grid_area_n
    case "grid-auto-flow":
        dst.grid_flow_col = src.grid_flow_col
        dst.grid_flow_dense = src.grid_flow_dense
    case "grid-auto-rows":
        dst.grid_auto_rows = src.grid_auto_rows
        dst.grid_auto_row_n = src.grid_auto_row_n
    case "grid-auto-columns":
        dst.grid_auto_cols = src.grid_auto_cols
        dst.grid_auto_col_n = src.grid_auto_col_n
    case "container-type":
        dst.container_inline = src.container_inline
        dst.container_size = src.container_size
        dst.container_scroll = src.container_scroll
    case "scroll-snap-type":
        dst.snap_axis=src.snap_axis; dst.snap_strictness=src.snap_strictness
    case "scroll-snap-align": dst.snap_align=src.snap_align
    case "scroll-snap-stop": dst.snap_stop=src.snap_stop
    case "container-name":
        dst.container_name = src.container_name
    case "content-visibility":
        dst.content_hidden = src.content_hidden
    case "contain-intrinsic-width":
        dst.cis_w = src.cis_w
        dst.has_cis_w = src.has_cis_w
    case "contain-intrinsic-height":
        dst.cis_h = src.cis_h
        dst.has_cis_h = src.has_cis_h
    case "background-image":
        dst.grad = src.grad
        dst.bg_img = src.bg_img
        dst.bg_extra = make([]Bg_Layer,len(src.bg_extra),context.temp_allocator)
        for layer,i in src.bg_extra do dst.bg_extra[i]=Bg_Layer{grad=layer.grad,img=layer.img,size=.Auto,repeat=true}
    case "background-size":
        dst.bg_size = src.bg_size
        for &layer,i in dst.bg_extra do layer.size=i<len(src.bg_extra) ? src.bg_extra[i].size : src.bg_size
    case "background-repeat":
        dst.bg_repeat = src.bg_repeat
        for &layer,i in dst.bg_extra do layer.repeat=i<len(src.bg_extra) ? src.bg_extra[i].repeat : src.bg_repeat
    case "background-position-x":
        dst.bg_pos_x = src.bg_pos_x
        for &layer,i in dst.bg_extra do layer.pos_x=i<len(src.bg_extra) ? src.bg_extra[i].pos_x : src.bg_pos_x
    case "background-position-y":
        dst.bg_pos_y = src.bg_pos_y
        for &layer,i in dst.bg_extra do layer.pos_y=i<len(src.bg_extra) ? src.bg_extra[i].pos_y : src.bg_pos_y
    case "background-origin":
        dst.bg_origin = src.bg_origin
    case "background-clip":
        dst.bg_clip = src.bg_clip
        dst.grad_clip_text = src.grad_clip_text
    case "background-attachment":
        dst.bg_fixed = src.bg_fixed
    case "object-fit":
        dst.obj_fit = src.obj_fit
    case "object-position":
        dst.obj_pos_x = src.obj_pos_x
        dst.obj_pos_y = src.obj_pos_y
    case "cursor":
        dst.cursor = src.cursor
    case "pointer-events":
        dst.pe_none = src.pe_none
    case "user-select":
        dst.user_select_none = src.user_select_none
    case "appearance":
        dst.appearance_none = src.appearance_none
    case "scroll-behavior":
        dst.scroll_smooth = src.scroll_smooth
    case "scroll-margin-top":
        dst.scroll_margin_top = src.scroll_margin_top
    case "scroll-padding-top":
        dst.scroll_padding_top = src.scroll_padding_top
    case "overscroll-behavior":
        dst.overscroll_contain = src.overscroll_contain
    case "tab-size":
        dst.tab_size = src.tab_size
    case "vertical-align":
        dst.valign = src.valign
    case "overflow-x":
        dst.ovf_clip_x = src.ovf_clip_x
        dst.ovf_scroll_x = src.ovf_scroll_x
    case "overflow-y":
        dst.ovf_clip_y = src.ovf_clip_y
        dst.ovf_scroll_y = src.ovf_scroll_y
    case "resize":
        dst.resize = src.resize
    case "float":
        dst.float = src.float
    case "clear":
        dst.clear = src.clear
    case "z-index":
        dst.z_index = src.z_index
        dst.z_index_set = src.z_index_set
    case "opacity":
        dst.opacity = src.opacity
    case "isolation":
        dst.isolate = src.isolate
    case "clip-path":
        dst.clip_path = src.clip_path
    case "mix-blend-mode":
        dst.blend_mode = src.blend_mode
    case "filter":
        dst.filters = src.filters
        dst.n_filters = src.n_filters
    case "backdrop-filter":
        dst.backdrop_filters = src.backdrop_filters
        dst.n_backdrop = src.n_backdrop
    case "perspective":
        dst.perspective = src.perspective
    case "perspective-origin":
        dst.perspective_ox = src.perspective_ox
        dst.perspective_oy = src.perspective_oy
        dst.perspective_opx = src.perspective_opx
        dst.perspective_opy = src.perspective_opy
    case "transform-origin":
        dst.transform_ox = src.transform_ox
        dst.transform_oy = src.transform_oy
        dst.transform_opx = src.transform_opx
        dst.transform_opy = src.transform_opy
        dst.transform_opz = src.transform_opz
    case "backface-visibility":
        dst.backface_hidden = src.backface_hidden
    case "transform-style":
        dst.preserve_3d = src.preserve_3d
    case "offset-path":
        dst.has_offset_path = src.has_offset_path
        dst.offset_path = src.offset_path
    case "offset-distance":
        dst.offset_distance = src.offset_distance
        dst.offset_distance_pct = src.offset_distance_pct
    case "offset-rotate":
        dst.offset_rotate_auto = src.offset_rotate_auto
        dst.offset_rotate_angle = src.offset_rotate_angle
    case "contain":
        dst.contained = src.contained
    case "will-change":
        dst.cb_abs = src.cb_abs
        dst.cb_fixed = src.cb_fixed
    case "box-shadow":
        dst.shadows = src.shadows
        dst.shadow_n = src.shadow_n
    case "text-shadow":
        dst.text_shadows = src.text_shadows
        dst.text_shadow_n = src.text_shadow_n
    case "content":
        dst.content = src.content
        dst.has_content = src.has_content
        dst.content_raw = src.content_raw
        dst.content_has_counter = src.content_has_counter
    case "counter-reset":
        dst.counter_reset_raw = src.counter_reset_raw
    case "counter-increment":
        dst.counter_increment_raw = src.counter_increment_raw
    case "counter-set":
        dst.counter_set_raw = src.counter_set_raw
    case "list-style-type":
        dst.list_style = src.list_style
    case "border-collapse":
        dst.border_collapse = src.border_collapse
    case "table-layout":
        dst.table_fixed = src.table_fixed
    case "empty-cells":
        dst.empty_cells_hide = src.empty_cells_hide
    case "caption-side":
        dst.caption_side_bottom = src.caption_side_bottom
    case "outline-width":
        dst.outline_w = src.outline_w
    case "outline-offset":
        dst.outline_off = src.outline_off
    case "outline-color":
        dst.outline_c = src.outline_c
    case "text-decoration-line":
        dst.underline = src.underline
        dst.overline = src.overline
        dst.strike = src.strike
        dst.deco_set = src.deco_set
    case "text-decoration-style":
        dst.deco_style = src.deco_style
    case "text-decoration-color":
        dst.deco_color = src.deco_color
    case "text-decoration-thickness":
        dst.deco_thick = src.deco_thick
    case "text-underline-offset":
        dst.underline_offset = src.underline_offset
    case "text-underline-position":
        dst.underline_under = src.underline_under
    case "text-decoration-skip-ink":
        dst.skip_ink_none = src.skip_ink_none
    case "mask-image":
        dst.mask_image.url = src.mask_image.url
        dst.mask_grad = src.mask_grad
    case "mask-size":
        dst.mask_image.size=src.mask_image.size
        dst.mask_image.dimensions=src.mask_image.dimensions
        dst.mask_image.dimension_set=src.mask_image.dimension_set
        dst.mask_image.dimension_pct=src.mask_image.dimension_pct
    case "mask-position":
        dst.mask_image.position=src.mask_image.position
        dst.mask_image.position_px=src.mask_image.position_px
    case "mask-repeat":
        dst.mask_image.no_repeat=src.mask_image.no_repeat
    case "mask-mode":
        dst.mask_image.luminance=src.mask_image.luminance
    case "mask-origin":
        dst.mask_image.origin=src.mask_image.origin
    case "mask-clip":
        dst.mask_image.clip=src.mask_image.clip
        dst.mask_image.no_clip=src.mask_image.no_clip
    case "border-image-source":
        dst.bimg.src = src.bimg.src
        dst.bimg.grad = src.bimg.grad
        dst.bimg.active = src.bimg.active
    case "border-image-slice":
        dst.bimg.slice = src.bimg.slice
        dst.bimg.slice_pct = src.bimg.slice_pct
        dst.bimg.fill = src.bimg.fill
    case "border-image-width":
        dst.bimg.width = src.bimg.width
        dst.bimg.wkind = src.bimg.wkind
    case "border-image-outset":
        dst.bimg.outset = src.bimg.outset
        dst.bimg.outset_num = src.bimg.outset_num
    case "border-image-repeat":
        dst.bimg.repeat = src.bimg.repeat
    case:
        for side,i in ([4]string{"top","right","bottom","left"}) {
            if prop==strings.concatenate({"scroll-margin-",side},context.temp_allocator) { dst.snap_margin[i]=src.snap_margin[i]; if i==0 do dst.scroll_margin_top=src.scroll_margin_top; return true }
            if prop==strings.concatenate({"scroll-padding-",side},context.temp_allocator) { dst.snap_padding[i]=src.snap_padding[i]; dst.snap_padding_pct[i]=src.snap_padding_pct[i]; if i==0 do dst.scroll_padding_top=src.scroll_padding_top; return true }
            if prop == side {
                dst.inset[i]=src.inset[i]; dst.inset_off[i]=src.inset_off[i]
                dst.inset_pct[i]=src.inset_pct[i]; dst.inset_has[i]=src.inset_has[i]
                return true
            }
            if prop==strings.concatenate({"margin-",side},context.temp_allocator) {
                dst.margin[i]=src.margin[i]; dst.margin_pct[i]=src.margin_pct[i]
                dst.margin_frac[i]=src.margin_frac[i]; dst.margin_off[i]=src.margin_off[i]
                switch i {
                case 0: dst.margin_top_auto=src.margin_top_auto
                case 1: dst.margin_right_auto=src.margin_right_auto
                case 2: dst.margin_bottom_auto=src.margin_bottom_auto
                case 3: dst.margin_left_auto=src.margin_left_auto
                }
                dst.has_margin=true
                return true
            }
            if prop==strings.concatenate({"padding-",side},context.temp_allocator) {
                dst.padding[i]=src.padding[i]; dst.padding_pct[i]=src.padding_pct[i]
                dst.padding_frac[i]=src.padding_frac[i]; dst.padding_off[i]=src.padding_off[i]
                return true
            }
            if prop==strings.concatenate({"border-",side,"-width"},context.temp_allocator) { dst.border_w[i]=src.border_w[i]; dst.has_border=true; return true }
            if prop==strings.concatenate({"border-",side,"-style"},context.temp_allocator) { dst.border_style_none[i]=src.border_style_none[i]; return true }
            if prop==strings.concatenate({"border-",side,"-color"},context.temp_allocator) { dst.border_c[i]=src.border_c[i]; return true }
        }
        for corner,i in ([4]string{"top-left","top-right","bottom-right","bottom-left"}) {
            if prop==strings.concatenate({"border-",corner,"-radius"},context.temp_allocator) {
                dst.border_radius[i]=src.border_radius[i]; dst.border_radius_pct[i]=src.border_radius_pct[i]
                return true
            }
        }
        return false
    }
    return true
}

css_wide_apply :: proc(comp: ^Computed, parent, ua: ^Computed, decls: map[string]string, node: ^dom.Node, final: bool) {
    if !css_wide_present(decls) do return
    initial:=computed_initial()
    initial.border_w={3,3,3,3}
    initial.border_style_none={true,true,true,true}
    initial.bimg=bimg_initial()
    initial.bimg.active=false
    initial.display_inline=true
    for prop,value in decls {
        keyword:=strings.to_lower(strings.trim_space(value),context.temp_allocator)
        if !css_value_keyword(keyword,"initial inherit unset revert") do continue
        if strings.has_prefix(prop,"--") || strings.has_prefix(prop,"\x01") do continue
        // Images must exist before their independent layer longhands apply.
        if prop=="background-image" && final do continue
        source:=&initial
        if keyword=="revert" { source=ua }
        else if keyword=="inherit" || (keyword=="unset" && css_property_inherited(prop)) { source=parent }
        if !css_wide_copy(comp,source,prop) do continue
        if prop=="display" && source==parent && node!=nil && node.parent!=nil {
            if !comp.display_none && !comp.display_contents && !comp.display_flex && !comp.display_grid && !comp.display_table && !comp.display_table_row && !comp.display_table_cell && !comp.display_table_rowgrp && !comp.display_inline_block && !comp.display_block && !comp.display_inline {
                comp.display_inline=l_is_inline(node.parent.tag)
                comp.display_block=!comp.display_inline
            }
        }
        if prop=="color" && keyword!="revert" do comp.has_color=true
        if prop=="font-size" && keyword!="revert" do comp.has_font_size=true
        if prop=="font-family" && keyword!="revert" do comp.has_font_family=true
        if prop=="text-decoration-line" && keyword!="revert" do comp.deco_set=true
    }
    comp.margin_x_auto=comp.margin_left_auto && comp.margin_right_auto
    comp.overflow_hidden=comp.ovf_clip_x || comp.ovf_clip_y
    comp.overflow_scroll=comp.ovf_scroll_x || comp.ovf_scroll_y
}

css_wide_present :: proc(decls: map[string]string) -> bool {
    for prop,v in decls {
        if len(v)>7 || strings.has_prefix(prop,"--") || strings.has_prefix(prop,"\x01") do continue
        if strings.equal_fold(v,"inherit") || strings.equal_fold(v,"initial") || strings.equal_fold(v,"unset") || strings.equal_fold(v,"revert") do return true
    }
    return false
}

css_wide_current_colors :: proc(raw_decls: map[string]string) {
    decls := raw_decls
    for prop in ([]string{"border-top-color","border-right-color","border-bottom-color","border-left-color","outline-color","column-rule-color","text-decoration-color"}) {
        if value,ok:=decls[prop]; ok && (value=="initial" || value=="unset") do decls[prop]="currentcolor"
    }
}

css_wide_overflow :: proc(raw_decls: map[string]string,parent,ua: ^Computed) {
    decls:=raw_decls
    for prop,i in ([2]string{"overflow-x","overflow-y"}) {
        v,ok:=decls[prop]
        if !ok || !css_value_keyword(v,"inherit initial unset revert") do continue
        source: ^Computed
        if v=="inherit" { source=parent } else if v=="revert" { source=ua }
        kind:=Ovf_Kind.Visible
        if source!=nil {
            kind=source.overflow_kinds[i]
            if kind==.Visible {
                scroll:=i==0 ? source.ovf_scroll_x : source.ovf_scroll_y
                clip:=i==0 ? source.ovf_clip_x : source.ovf_clip_y
                if scroll { kind=.Auto } else if clip { kind=.Hidden }
            }
        }
        value:="visible"
        switch kind {
        case .Visible:
        case .Hidden: value="hidden"
        case .Clip: value="clip"
        case .Scroll: value="scroll"
        case .Auto: value="auto"
        }
        decls[prop]=value
    }
}

// Store specified grid-line values separately from the resolved (start,span)
// layout representation so inheriting either endpoint does not copy used sizes.
cascade_grid_prepare :: proc(comp: ^Computed, decls: ^map[string]string, parent: ^Computed) {
    names:=[4]string{"grid-row-start","grid-column-start","grid-row-end","grid-column-end"}
    present:=false
    for name in names do if name in decls { present=true; break }
    if !present do return
    for name,i in names {
        v,ok:=decls[name]
        if !ok { v="auto" }
        else if v=="inherit" {
            v=parent!=nil ? parent.grid_lines[i] : "auto"
            if v=="" do v="auto"
        } else if css_value_keyword(v,"initial unset revert") { v="auto" }
        comp.grid_lines[i]=strings.clone(v)
        delete_key(decls,name)
    }
    if comp.grid_lines[0]==comp.grid_lines[1] && comp.grid_lines[0]==comp.grid_lines[2] && comp.grid_lines[0]==comp.grid_lines[3] && css_value_ident(comp.grid_lines[0]) && comp.grid_lines[0]!="auto" {
        decls["grid-area"]=comp.grid_lines[0]
    } else {
        decls["grid-row"]=strings.concatenate({comp.grid_lines[0]," / ",comp.grid_lines[2]},context.temp_allocator)
        decls["grid-column"]=strings.concatenate({comp.grid_lines[1]," / ",comp.grid_lines[3]},context.temp_allocator)
    }
}

// Keep inactive animation/transition parameters too: duration can be inherited
// even when the parent has no animation-name or no matching keyframes.
cascade_motion_prepare :: proc(comp: ^Computed, decls: ^map[string]string, parent: ^Computed) {
    animation,transition:=false,false
    for prop,i in MOTION_PROPERTIES do if prop in decls {
        if i<8 { animation=true } else { transition=true }
    }
    if !animation && !transition do return
    comp.motion_values=new(Motion_Values)
    defaults:=MOTION_DEFAULTS
    for prop,i in MOTION_PROPERTIES {
        if (i<8 && !animation) || (i>=8 && !transition) do continue
        v,ok:=decls[prop]
        if !ok || css_value_keyword(v,"initial unset revert") { v=defaults[i] }
        else if v=="inherit" {
            v=defaults[i]
            if parent!=nil && parent.motion_values!=nil && parent.motion_values.values[i]!="" do v=parent.motion_values.values[i]
        }
        comp.motion_values.values[i]=strings.clone(v)
        decls[prop]=comp.motion_values.values[i]
    }
}

free_cascade_values :: proc(c: ^Computed) {
    for v in c.grid_lines do delete(v)
    c.grid_lines={}
    if c.motion_values!=nil {
        for v in c.motion_values.values do delete(v)
        free(c.motion_values)
        c.motion_values=nil
    }
}

cascade_transform_inherit :: proc(comp: ^Computed, decls: map[string]string, parent,ua: ^Computed, out: ^XList, index: int) {
    names:=[4]string{"translate","rotate","scale","transform"}
    keyword:=decls[names[index]]
    source: ^Computed
    if keyword=="inherit" { source=parent }
    else if keyword=="revert" { source=ua }
    if source==nil || source.xform==nil do return
    first,last:=source.x_ranges[index][0],source.x_ranges[index][1]
    if first<0 || last>len(source.xform.ops) || first>=last do return
    append(&out.ops,..source.xform.ops[first:last])
    out.spatial=out.spatial || source.xform.spatial
    comp.has_transform=true
}

cascade_transform_finish :: proc(comp: ^Computed, decls: map[string]string) {
    keyword:=false
    for prop in ([]string{"translate","rotate","scale","transform"}) {
        if css_value_keyword(decls[prop],"initial inherit unset revert") { keyword=true; break }
    }
    if !keyword || comp.xform==nil do return
    m:=x_resolve(comp.xform,0,0)
    w,h:=x_resolve(comp.xform,1,0),x_resolve(comp.xform,0,1)
    comp.transform_tx,comp.transform_ty=m[0,3],m[1,3]
    comp.transform_tx_pct=false; comp.transform_ty_pct=false
    comp.xf_percent={w[0,3]-m[0,3],h[0,3]-m[0,3],w[1,3]-m[1,3],h[1,3]-m[1,3]}
    comp.xf_a,comp.xf_b,comp.xf_c,comp.xf_d=m[0,0],m[0,1],m[1,0],m[1,1]
    comp.has_xform_matrix=true
    comp.has_transform=len(comp.xform.ops)>0
}
