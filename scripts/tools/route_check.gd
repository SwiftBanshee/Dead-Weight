class_name RouteCheck
## Dev tool: a geometric search over the level that tries to find a climbable route
## from the start to the summit, using the same rules a player has:
##   * from a standing spot you can hook any hold within rope range and line of sight
##   * hanging from a hold you can swing anywhere on the rope's circle, reaching a little
##     above the anchor's height (pumping + release), as long as nothing static is in the way
##   * from any point on that swing you can hook another hold, or drop onto a platform below
## Moving holds (movers, crumbling planks) count as reachable anywhere inside their motion
## envelope. Static geometry blocks lines of sight; moving geometry does not.
## Load-cell shutters count as open unless listed in `closed_gates`.
## With `full` set it explores everything and then lists "stuck" standing spots: places you
## can get to but from which there is no way on up without jumping (softlocks).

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
var closed_gates: Array[Rect2] = []
var skip_holds: Array[Rect2] = []   # moving holds to leave out (e.g. a lift you have no crate for)
var crumble_stand := {}      # stand index -> true when it is on a crumbling plank
var stand_plat := {}         # stand index -> index of its platform in level.stand_tops
var wedges: Array[Vector2] = []   # filled by pockets(): places a ball jams between two edges
var _wedged := false


func _init(lvl: Level, sp: PhysicsDirectSpaceState2D) -> void:
	level = lvl
	space = sp
	_ray.collision_mask = 8
	var c := CircleShape2D.new()
	c.radius = 8.0
	_shape_q.shape = c
	_shape_q.collision_mask = 8


func _free(p: Vector2) -> bool:
	for g in closed_gates:
		if g.grow(8.0).has_point(p):
			return false
	_shape_q.transform = Transform2D(0.0, p)
	return space.intersect_shape(_shape_q, 1).is_empty()


func _los(a: Vector2, b: Vector2) -> bool:
	for g in closed_gates:
		if _seg_hits_rect(a, b, g):
			return false
	_ray.from = a
	_ray.to = b
	return space.intersect_ray(_ray).is_empty()


static func _seg_hits_rect(a: Vector2, b: Vector2, r: Rect2) -> bool:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for k in 4:
		var p: float
		var q: float
		match k:
			0: p = -d.x; q = a.x - r.position.x
			1: p = d.x; q = r.end.x - a.x
			2: p = -d.y; q = a.y - r.position.y
			_: p = d.y; q = r.end.y - a.y
		if absf(p) < 0.0001:
			if q < 0.0:
				return false
		else:
			var t := q / p
			if p < 0.0:
				t0 = maxf(t0, t)
			else:
				t1 = minf(t1, t)
			if t0 > t1:
				return false
	return true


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
	for ri in level.stand_tops.size():
		var r := level.stand_tops[ri]
		var x := r.position.x + 8.0
		while x <= r.end.x - 8.0:
			var p := Vector2(x, r.position.y - 10.0)
			if _free(p):
				if r in level.crumble_tops:
					crumble_stand[stands.size()] = true
				stand_plat[stands.size()] = ri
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
		if r in skip_holds:
			continue
		var y := r.position.y
		while y <= r.end.y:
			var x2 := r.position.x
			while x2 <= r.end.x:
				_add(_grid_a, anchors, Vector2(x2, y))
				x2 += 45.0
			y += 45.0


## Returns {ok, best_y, best_p, stuck: Array[Vector2]}.
## With `full`, also checks every platform reached on the way: from each one there must be a
## way to a standing spot clearly higher up, without jumping. Ones with none are softlocks.
func run(start: Vector2, goal_y: float, full := false) -> Dictionary:
	if stands.is_empty():
		_build()
	_add(_grid_s, stands, start)
	stand_plat[stands.size() - 1] = -1
	var res := _search(stands.size() - 1, goal_y, INF)
	var stuck: Array[Vector2] = []
	if full:
		var done := {}
		# every surface you can stand on, including ones you only land on by falling
		for id: int in stand_plat:
			if not stand_plat.has(id):
				continue
			var pl: int = stand_plat[id]
			if pl < 0 or done.has(pl):
				continue
			done[pl] = true
			var p := stands[id]
			if p.y <= goal_y + 400.0:
				continue
			var r2 := _search(id, p.y - 160.0, p.y + 700.0)
			if not r2.ok:
				stuck.append(p)
	return {"ok": res.ok, "best_y": res.best_y, "best_p": res.best_p, "stuck": stuck}


## Breadth-first search from stand `start_id` until a stand at or above goal_y.
## Ignores anything lower than max_y (so a local check can't count "fall to the floor").
func _search(start_id: int, goal_y: float, max_y: float, stuck_start := false) -> Dictionary:
	var seen := {start_id: true}
	var queue: Array[int] = [start_id]
	var best_p := stands[start_id]
	var qi := 0
	while qi < queue.size():
		var id: int = queue[qi]
		qi += 1
		var p: Vector2 = stands[id] if id >= 0 else anchors[-id - 1]
		if p.y < best_p.y:
			best_p = p
		var out: Array[int] = []
		if id >= 0:
			if p.y <= goal_y and id != start_id:
				return {"ok": true, "best_y": p.y, "best_p": p, "seen": seen}
			for i in _near(_grid_s, p, 40.0):
				if not seen.has(i) and absf(stands[i].y - p.y) < 2.0 and stands[i].distance_to(p) < 40.0 and _los(p, stands[i]):
					out.append(i)
			for j in _near(_grid_a, p, ROPE):
				# from a spot you can't walk out of, a hold level with your feet is no help
				if stuck_start and id == start_id and anchors[j].y > p.y - 40.0:
					continue
				if not seen.has(-j - 1) and anchors[j].distance_to(p) <= ROPE and _los(p, anchors[j]):
					out.append(-j - 1)
			# a rotten plank gives way under you: you drop to whatever is below
			if crumble_stand.has(id):
				for i in _near(_grid_s, p, 400.0):
					var s := stands[i]
					if not seen.has(i) and absf(s.x - p.x) < 60.0 and s.y > p.y + 20.0 and s.y - p.y < 400.0 and _los(p + Vector2(0, 20), s):
						out.append(i)
		else:
			for q in _swing_points(p):
				for j in _near(_grid_a, q, ROPE):
					var nid: int = -j - 1
					if seen.has(nid):
						continue
					var b := anchors[j]
					if b.y > q.y + 150.0:
						continue
					if b.distance_to(q) <= ROPE and _los(q, b):
						seen[nid] = true
						queue.append(nid)
				for i in _near(_grid_s, q, 220.0):
					if seen.has(i):
						continue
					var s := stands[i]
					if absf(s.x - q.x) < 50.0 and s.y >= q.y - 2.0 and s.y - q.y < 220.0 and _los(q, s):
						seen[i] = true
						queue.append(i)
		for n in out:
			var np: Vector2 = stands[n] if n >= 0 else anchors[-n - 1]
			if not seen.has(n) and np.y <= max_y:
				seen[n] = true
				queue.append(n)
	return {"ok": false, "best_y": best_p.y, "best_p": best_p, "seen": seen}

## Every place the worker (a 9 px ball) can come to rest: roll a ball off every edge and along
## every top, let it settle (rolling off corners, dropping into gaps), and collect where it
## stops. Any resting place that is not an ordinary standing spot (wedged in a gap, perched on
## a bolt, at the bottom of a pit) gets its own local search: from there you must still be
## able to get clearly higher. Returns the ones you can't: softlocks.
func pockets() -> Array[Vector2]:
	if stands.is_empty():
		_build()
	var ball := PhysicsShapeQueryParameters2D.new()
	var c := CircleShape2D.new()
	c.radius = 9.0
	ball.shape = c
	ball.collision_mask = 8
	ball.margin = 0.5
	var starts: Array[Rect2] = []
	for r in level.stand_tops:
		if not r in level.crumble_tops:
			starts.append(r)
	starts.append_array(level.static_holds)
	var rests := {}
	var out: Array[Vector2] = []
	for r in starts:
		var x := r.position.x - 16.0
		while x <= r.end.x + 16.0:
			var p := Vector2(x, r.position.y - 13.0)
			x += 5.0
			if p.y < level.TOP + 20.0:
				continue
			ball.transform = Transform2D(0.0, p)
			ball.motion = Vector2.ZERO
			if not space.intersect_shape(ball, 1).is_empty():
				continue
			var rest := _settle(ball, p)
			if rest.x == INF:
				continue
			var k := Vector2i(roundi(rest.x / 3.0), roundi(rest.y / 3.0))
			if rests.has(k):
				continue
			rests[k] = true
			if _wedged and not _jammed(ball, rest):
				_wedged = false
			if _wedged:
				# any seam a foot can drop into is reported, however shallow
				wedges.append(rest)
				continue
			if _is_stand_spot(rest):
				continue
			_add(_grid_s, stands, rest)
			var id := stands.size() - 1
			stand_plat[id] = -1
			var goal := rest.y - 160.0
			if rest.y < level.TOP + 400.0:
				goal = level.TOP - 8.0
			if not _search(id, goal, rest.y + 700.0, true).ok:
				out.append(rest)
	return out


## A ball that came to rest at an edge is only jammed if it can't roll out either way:
## nudge it a few px to each side; if it then drops clear, it was just on a corner.
func _jammed(ball: PhysicsShapeQueryParameters2D, p: Vector2) -> bool:
	for dir in [-1.0, 1.0]:
		var q := p + Vector2(0, -1.0)
		ball.transform = Transform2D(0.0, q)
		ball.motion = Vector2(dir * 4.0, 0)
		var g := space.cast_motion(ball)
		if g.is_empty() or g[0] < 0.9:
			continue
		q.x += dir * 4.0
		ball.transform = Transform2D(0.0, q)
		ball.motion = Vector2(0, 8)
		var f := space.cast_motion(ball)
		if not f.is_empty() and f[0] * 8.0 > 4.0:
			return false
	return true


## How far a jammed ball sits below the nearest flat standing height around it.
func _depth_below_flat(p: Vector2) -> float:
	var best := INF
	for i: int in _near(_grid_s, p, 40.0):
		var s := stands[i]
		if stand_plat.get(i, -1) >= 0 and absf(s.x - p.x) <= 40.0:
			best = minf(best, absf(p.y - (s.y + 1.0)))
	return best if best < INF else 99.0


func _is_stand_spot(p: Vector2) -> bool:
	for i: int in _near(_grid_s, p, 40.0):
		var s := stands[i]
		if stand_plat.get(i, -1) >= 0 and absf(s.y + 1.0 - p.y) < 0.6 and absf(s.x - p.x) <= 32.0:
			return true
	return false


## Drop and roll a ball until it stops. INF when it falls more than 900 px (it lands
## somewhere that gets its own scan) or never settles.
func _settle(ball: PhysicsShapeQueryParameters2D, p: Vector2) -> Vector2:
	var y0 := p.y
	_wedged = false
	var last_side := 0.0
	for it in 300:
		ball.transform = Transform2D(0.0, p)
		ball.motion = Vector2(0, 30)
		var f := space.cast_motion(ball)
		if f.is_empty():
			return Vector2(INF, INF)
		p.y += 30.0 * f[0]
		if p.y - y0 > 900.0:
			return Vector2(INF, INF)
		if f[0] >= 1.0:
			continue
		# touching something below: flat ground, or a corner it rolls off?
		ball.transform = Transform2D(0.0, p + Vector2(0, 0.6))
		ball.motion = Vector2.ZERO
		var info := space.get_rest_info(ball)
		if info.is_empty():
			p.y += 0.5
			continue
		var n: Vector2 = info.normal
		if absf(n.x) < 0.05:
			return p                   # resting on flat ground
		var side := signf(n.x)         # the surface normal points the way it rolls
		# roll away from the corner; rocking back and forth between two edges = jammed
		if last_side != 0.0 and side != last_side:
			_wedged = true
			return p
		last_side = side
		ball.transform = Transform2D(0.0, p + Vector2(0, -1.0))   # off the contact, so it can slide
		ball.motion = Vector2(side * 1.5, 0)
		var g := space.cast_motion(ball)
		if g.is_empty() or g[0] < 0.2:
			_wedged = true
			return p                   # blocked: wedged against a wall
		p += Vector2(side * 1.5 * g[0], -1.0)
	return Vector2(INF, INF)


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
