package ui

// One sticky calculation feeds paint, hit testing and scroll-state queries.
// Coordinates include ancestor scrolling; the nearest scrollport is independent
// of the containing block that limits the sticky margin box.
sticky_geometry_tree :: proc(root:^Box,sx,sy,w,h:f32) {
    if root==nil do return
    sticky_geometry_rec(root,Rect{sx,sy,w,h},Rect{root.x,root.y,max(root.w,w),max(root.h,h)},0,0)
}

sticky_geometry_rec :: proc(b:^Box,port,bounds:Rect,ox,oy:f32) {
    if b==nil do return
    dx,dy:=ox+b.rel_dx,oy+b.rel_dy
    b.sticky_shift={}
    if b.pos==.Sticky {
        for axis in 0..<2 {
            leading:=axis==0 ? 3 : 0
            trailing:=axis==0 ? 1 : 2
            start:=axis==0 ? b.x+dx : b.y+dy
            size:=axis==0 ? b.w : b.h
            port_start:=axis==0 ? port.x : port.y
            port_size:=axis==0 ? port.w : port.h
            lo:=b.inset_pct[leading] ? b.inset[leading]*port_size+b.inset_off[leading] : b.inset[leading]
            hi:=b.inset_pct[trailing] ? b.inset[trailing]*port_size+b.inset_off[trailing] : b.inset[trailing]
            // Reduce the end inset for a sticky view rectangle smaller than the box.
            if port_size-lo-hi<size do hi=port_size-lo-size
            shift:f32
            if b.inset_has[trailing] do shift=min(0,port_start+port_size-hi-(start+size))
            if b.inset_has[leading] do shift=max(shift,port_start+lo-start)
            bound_start:=axis==0 ? bounds.x : bounds.y
            bound_size:=axis==0 ? bounds.w : bounds.h
            if shift>0 do shift=min(shift,max(0,bound_start+bound_size-start-size-b.margin[trailing]))
            if shift<0 do shift=max(shift,min(0,bound_start-start+b.margin[leading]))
            b.sticky_shift[axis]=shift
        }
        dx+=b.sticky_shift[0]; dy+=b.sticky_shift[1]
    }
    child_port:=port
    if b.overflow_hidden && !b.viewport_owner {
        child_port={b.x+dx+b.border_w[3],b.y+dy+b.border_w[0],
            max(0,b.w-b.border_w[3]-b.border_w[1]),max(0,b.h-b.border_w[0]-b.border_w[2])}
    }
    if b.overflow_scroll { dx-=b.scroll_x; dy-=b.scroll_y }
    content_h:=max(0,b.h-b.border_w[0]-b.border_w[2]-b.padding[0]-b.padding[2])+b.scroll_max
    child_bounds:=Rect{b.content_x+dx,b.content_y+dy,max(b.content_w,b.w-b.border_w[1]-b.border_w[3])+b.scroll_max_x,content_h}
    for child in b.children do sticky_geometry_rec(child,child_port,child_bounds,dx,dy)
    for it in b.inlines do if it.box!=nil do sticky_geometry_rec(it.box,child_port,child_bounds,dx+b.content_x+it.x,dy+b.content_y+it.y)
}
