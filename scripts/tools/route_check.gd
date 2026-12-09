class_name RouteCheck
## Dev tool: a geometric search over the level that tries to find a climbable route
## from the start to the summit, using the same rules a player has:
##   * from a standing spot you can hook any hold within rope range and line of sight
##   * hanging from a hold you can swing anywhere on the rope's circle, reaching a little
##     above the anchor's height (pumping + release), as long as nothing static is in the way
##   * from any point on that swing you can hook another hold, or drop onto a platform below
## Moving holds (gears, chains, movers, pistons) count as reachable anywhere inside their
## motion envelope. Static geometry blocks lines of sight; moving geometry does not.

const ROPE := 320.0      # a little under the real 340 max to stay honest
const FLING := 80.0      # how far above an anchor a swing + release reliably carries you
const CELL := 200.0

var level: Level
var space: PhysicsDirectSpaceState2D
var stands: Array[Vector2] = []
var anchors: Array[Vector2] = []
var _grid_s := {}
var _grid_a := {}
var _ray := PhysicsRayQueryParameters2D.new()
var _shape_q := PhysicsShapeQueryParameters2D.new()


func _init(lvl: Level, sp: PhysicsDirectSpaceState2D) -> void:
	level = lvl
	space = sp
	_ray.collision_mask = 8
	var c := CircleShape2D.new()
	c.radius = 8.0
	_shape_q.shape = c
	_shape_q.collision_mask = 8


func _free(p: Vector2) -> bool:
	_shape_q.transform = Transform2D(0.0, p)
	return space.intersect_shape(_shape_q, 1).is_empty()


func _los(a: Vector2, b: Vector2) -> bool:
	_ray.from = a
	_ray.to = b
	return space.intersect_ray(_ray).is_empty()


func _key(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


func _add(grid: Dictionary, list: Array[Vector2], p: Vector2) -> void:
	var k := _key(p)
	if not grid.has(k):
		grid[k] = []
	grid[k].append(list.size())
	list.append(p)


func _near(grid: Dictionary, p: Vector2, radius: float) -> Array:
	var out := []
	var r := ceili(radius / CELL)
	var k := _key(p)
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var kk := Vector2i(k.x + dx, k.y + dy)
			if grid.has(kk):
				out.append_array(grid[kk])
	return out


func _build() -> void:
	for r in level.stand_tops:
		var x := r.position.x + 8.0
		while x <= r.end.x - 8.0:
			var p := Vector2(x, r.position.y - 10.0)
			if _free(p):
				_add(_grid_s, stands, p)
			x += 30.0
	for r in level.static_holds:
		var pts: Array[Vector2] = []
		var x := r.position.x
		while x <= r.end.x:
			pts.append(Vector2(x, r.position.y - 3.0))
			pts.append(Vector2(x, r.end.y + 3.0))
			x += 30.0
		pts.append(Vector2(r.position.x - 3.0, r.get_center().y))
		pts.append(Vector2(r.end.x + 3.0, r.get_center().y))
		for p in pts:
			_add(_grid_a, anchors, p)
	for r in level.dynamic_holds:
		var y := r.position.y
		while y <= r.end.y:
			var x2 := r.position.x
			while x2 <= r.end.x:
				_add(_grid_a, anchors, Vector2(x2, y))
				x2 += 45.0
			y += 45.0


## Returns {ok, best_y, frontier: Array[Vector2]}
func run(start: Vector2, goal_y: float) -> Dictionary:
	_build()
	var seen_s := {}
	var seen_a := {}
	var queue: Array = []
	_add(_grid_s, stands, start)
	queue.append(["s", stands.size() - 1])
	seen_s[stands.size() - 1] = true
	var best_y := start.y
	var best_p := start
	while not queue.is_empty():
		var node: Array = queue.pop_front()
		var p: Vector2 = stands[node[1]] if node[0] == "s" else anchors[node[1]]
		if p.y < best_y:
			best_y = p.y
			best_p = p
		if node[0] == "s":
			if p.y <= goal_y - 2.0:
				return {"ok": true, "best_y": p.y, "best_p": p}
			# walk along the platform
			for i in _near(_grid_s, p, 40.0):
				if not seen_s.has(i) and absf(stands[i].y - p.y) < 2.0 and stands[i].distance_to(p) < 40.0 and _los(p, stands[i]):
					seen_s[i] = true
					queue.append(["s", i])
			# hook something
			for j in _near(_grid_a, p, ROPE):
				if not seen_a.has(j) and anchors[j].distance_to(p) <= ROPE and _los(p, anchors[j]):
					seen_a[j] = true
					queue.append(["a", j])
		else:
			for q in _swing_points(p):
				for j in _near(_grid_a, q, ROPE):
					if seen_a.has(j):
						continue
					var b := anchors[j]
					if b.y > q.y + 150.0:
						continue
					if b.distance_to(q) <= ROPE and _los(q, b):
						seen_a[j] = true
						queue.append(["a", j])
				for i in _near(_grid_s, q, 220.0):
					if seen_s.has(i):
						continue
					var s := stands[i]
					if absf(s.x - q.x) < 50.0 and s.y >= q.y - 2.0 and s.y - q.y < 220.0 and _los(q, s):
						seen_s[i] = true
						queue.append(["s", i])
	return {"ok": false, "best_y": best_y, "best_p": best_p}


func _swing_points(a: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for r in [ROPE * 0.3, ROPE * 0.65, ROPE]:
		var ang := -20.0
		while ang <= 200.0:
			var d := Vector2(cos(deg_to_rad(ang)), sin(deg_to_rad(ang)))
			var q: Vector2 = a + d * r
			if q.y < a.y - FLING:
				q.y = a.y - FLING
			if _free(q) and _los(a, q):
				out.append(q)
			ang += 20.0
	# released straight up past the anchor's ends (getting on top of a girder)
	for dx in [-60.0, -30.0, 30.0, 60.0]:
		var q2 := a + Vector2(dx, -FLING * 0.6)
		if _free(q2) and _los(a, q2):
			out.append(q2)
	return out
