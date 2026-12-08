package js

import dom "../dom"

g_cssom_get: proc(node: ^dom.Node,prop: string) -> (string,bool)
g_cssom_set: proc(node: ^dom.Node,prop,value: string) -> (string,[]dom.Style_Declaration)
