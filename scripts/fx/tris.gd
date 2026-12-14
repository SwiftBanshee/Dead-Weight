class_name Tris
extends RefCounted
## Collects flat-coloured shapes as triangles and submits them in ONE draw call.
## Shapes are drawn in the order they were added. Use it in _draw():
##   var t := Tris.new(); t.rect(...); t.line(...); t.flush(self)

var pts := PackedVector2Array()
var cols := PackedColorArray()
var idx := PackedInt32Array()


func tri(a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	var i := pts.size()
	pts.append_array([a, b, c])
	cols.append_array([col, col, col])
	idx.append_array([i, i + 1, i + 2])


## A quad a-b-c-d with a colour per corner (gradients).
func quad4(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	var i := pts.size()
	pts.append_array([a, b, c, d])
	cols.append_array([ca, cb, cc, cd])
	idx.append_array([i, i + 1, i + 2, i, i + 2, i + 3])


func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	quad4(a, b, c, d, col, col, col, col)


func rect(r: Rect2, col: Color) -> void:
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return
	quad(r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), col)


## Vertical gradient rect: top colour to bottom colour.
func vgrad(r: Rect2, top: Color, bottom: Color) -> void:
	quad4(r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), top, top, bottom, bottom)


func line(a: Vector2, b: Vector2, col: Color, w := 1.0) -> void:
	var d := b - a
	if d.length_squared() < 0.0001:
		return
	var n := d.normalized().orthogonal() * (w * 0.5)
	quad(a + n, b + n, b - n, a - n, col)


func circle(c: Vector2, r: float, col: Color, seg := 8) -> void:
	var i0 := pts.size()
	pts.append(c)
	cols.append(col)
	for k in seg:
		var a := TAU * float(k) / seg
		pts.append(c + Vector2(cos(a), sin(a)) * r)
		cols.append(col)
	for k in seg:
		idx.append_array([i0, i0 + 1 + k, i0 + 1 + (k + 1) % seg])


## A convex polygon, as a fan.
func fan(poly: PackedVector2Array, col: Color) -> void:
	if poly.size() < 3:
		return
	var i0 := pts.size()
	pts.append_array(poly)
	for k in poly.size():
		cols.append(col)
	for k in range(1, poly.size() - 1):
		idx.append_array([i0, i0 + k, i0 + k + 1])


## An arc drawn as a band of quads.
func arc(c: Vector2, r: float, a0: float, a1: float, seg: int, col: Color, w: float) -> void:
	var prev := c + Vector2(cos(a0), sin(a0)) * r
	for k in range(1, seg + 1):
		var a := lerpf(a0, a1, float(k) / seg)
		var p := c + Vector2(cos(a), sin(a)) * r
		line(prev, p, col, w)
		prev = p


func flush(ci: CanvasItem) -> void:
	if idx.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols)
	pts = PackedVector2Array()
	cols = PackedColorArray()
	idx = PackedInt32Array()
