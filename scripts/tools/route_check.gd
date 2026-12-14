class_name RouteCheck
## Dev tool: proves the climb can be done and can't strand you. Run main with --routecheck.
##
## 1. Route search, using a player's rules:
##    * standing, you walk along a floor (stepping over lips up to 5 px), or hook any hold
##      within rope range and line of sight
##    * hanging from a hold you can swing anywhere on the rope's circle, a little above the
##      anchor (pumping + release), and from there hook another hold or drop onto a floor
##    * moving holds (trolleys, trays, locks) count anywhere in their motion envelope
## 2. Softlocks, checked the strict way, with the real hook:
##    * every place the worker can come to rest (found by rolling a worker-sized ball off every
##      edge, into every gap and pit), every floor and every
##      moving platform end must have a fixed hold that a real hook shot from there reaches,
##      clearly above. So there is always something to hook, wherever you end up.
##    * and from every floor there must be a way on up (a standing spot 160 px higher)
##    * and no seam anywhere a foot can jam in
## 3. Variety: each stage must have two routes through it that share no holds.

const ROPE := 320.0      # a little under the real 340 max to stay honest
const FLING := 80.0      # how far above an anchor a swing + release reliably carries you
const CELL := 200.0
const STEP := 5.5        # the worker steps over lips smaller than this
const REAL_ROPE := 335.0 # the hook rule uses the real rope (340), less a hair

var level: Level
var space: PhysicsDirectSpaceState2D
var stands: Array[Vector2] = []
var anchors: Array[Vector2] = []
var anchor_owner: Array[int] = []
var _grid_s := {}
var _grid_a := {}
var _ray := PhysicsRayQueryParameters2D.new()
var _shape_q := PhysicsShapeQueryParameters2D.new()
var banned := {}                    # hold owners left out (finding a second route)
var crumble_stand := {}      # stand index -> true when it is on a crumbling plank
var stand_plat := {}         # stand index -> platform id (>= 0), -1 for scratch points
var wedges: Array[Vector2] = []
var _wedged := false
var _seen := {}              # every node the last failed search reached
var _all := {}               # ... and everything reachable from the start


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


func _stand_row(r: Rect2, plat: int) -> Array[int]:
	var ids: Array[int] = []
	var x := r.position.x + 8.0
	while x <= r.end.x - 8.0:
		var p := Vector2(x, r.position.y - 10.0)
		if _free(p):
			stand_plat[stands.size()] = plat
			ids.append(stands.size())
			_add(_grid_s, stands, p)
		x += 25.0
	return ids


func _build() -> void:
	for ri in level.stand_tops.size():
		var r := level.stand_tops[ri]
		var first := stands.size()
		_stand_row(r, ri)
		if r in level.crumble_tops:
			for i in range(first, stands.size()):
				crumble_stand[i] = true
	for hi in level.static_holds.size():
		var r := level.static_holds[hi]
		var pts: Array[Vector2] = []
		var x := r.position.x
		while x <= r.end.x:
			pts.append(Vector2(x, r.position.y - 3.0))
			pts.append(Vector2(x, r.end.y + 3.0))
			x += 30.0
		pts.append(Vector2(r.position.x - 3.0, r.get_center().y))
		pts.append(Vector2(r.end.x + 3.0, r.get_center().y))
		for p in pts:
			anchor_owner.append(hi)
			_add(_grid_a, anchors, p)
	for di in level.dynamic_holds.size():
		var r := level.dynamic_holds[di]
		var y := r.position.y
		while y <= r.end.y:
			var x2 := r.position.x
			while x2 <= r.end.x:
				anchor_owner.append(1000000 + di)
				_add(_grid_a, anchors, Vector2(x2, y))
				x2 += 45.0
			y += 45.0


## Returns {ok, best_y, best_p, stuck: Array[Vector2], path: Array[int]}.
## With `full`, also checks every floor: from each one there must be a way to a standing
## spot clearly higher up. Ones with none are softlocks.
func run(start: Vector2, goal_y: float, full := false) -> Dictionary:
	if stands.is_empty():
		_build()
	var sid := stands.size()
	_add(_grid_s, stands, start)
	stand_plat[sid] = -1
	var res := _search(sid, goal_y, INF)
	var stuck: Array[Vector2] = []
	if full:
		var done := {}
		for id: int in stand_plat.keys():
			var pl: int = stand_plat[id]
			if pl < 0 or done.has(pl):
				continue
			done[pl] = true
			var p := stands[id]
			if p.y <= goal_y + 400.0:
				continue
			if not _search(id, p.y - 160.0, p.y + 700.0).ok:
				stuck.append(p)
	res["stuck"] = stuck
	return res


## Can a worker's centre get within `radius` of point `t`, starting from `start`?
## Explores everything reachable, then looks for a hold whose swing circle passes the point
## (on the rope's reach, in line of sight, no higher than a swing carries) or a floor next to it.
## Returns {ok, via (the hold or floor point it is reached from), dist}.
func reach_point(start: Vector2, t: Vector2, radius := 30.0) -> Dictionary:
	if stands.is_empty():
		_build()
	if _all.is_empty():
		var sid := stands.size()
		_add(_grid_s, stands, start)
		stand_plat[sid] = -1
		_search(sid, -INF, INF)
		_all = _seen
	var best := {"ok": false, "via": Vector2.INF, "dist": INF}
	for id: int in _all.keys():
		if id >= 0:
			var s := stands[id]
			if s.distance_to(t) < radius + 20.0 and _los(s + Vector2(0, -6), t):
				return {"ok": true, "via": s, "dist": s.distance_to(t)}
		else:
			var a := anchors[-id - 1]
			var d := a.distance_to(t)
			if d < best.dist and t.y >= a.y - FLING and _los(a, t):
				best = {"ok": d <= ROPE + radius * 0.5, "via": a, "dist": d}
	return best


func _holds_of(path: Array[int]) -> Dictionary:
	var out := {}
	for n in path:
		if n < 0:
			out[anchor_owner[-n - 1]] = true
	return out


## Breadth-first search from stand `start_id` until a stand at or above goal_y.
## Ignores anything lower than max_y (so a local check can't count "fall to the floor").
func _search(start_id: int, goal_y: float, max_y: float) -> Dictionary:
	var parent := {start_id: start_id}
	var queue: Array[int] = [start_id]
	var best_p: Vector2 = stands[start_id] if start_id >= 0 else anchors[-start_id - 1]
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
				return {"ok": true, "best_y": p.y, "best_p": p, "path": _path(parent, id)}
			for i in _near(_grid_s, p, 40.0):
				if absf(stands[i].y - p.y) < STEP and stands[i].distance_to(p) < 40.0 and _los(p + Vector2(0, -6), stands[i] + Vector2(0, -6)):
					out.append(i)
			for j in _near(_grid_a, p, ROPE):
				if banned.has(anchor_owner[j]):
					continue
				if anchors[j].distance_to(p) <= ROPE and _los(p, anchors[j]):
					out.append(-j - 1)
			# a rotten plank gives way under you: you drop to whatever is below
			if crumble_stand.has(id):
				for i in _near(_grid_s, p, 400.0):
					var s := stands[i]
					if absf(s.x - p.x) < 60.0 and s.y > p.y + 20.0 and s.y - p.y < 400.0 and _los(p + Vector2(0, 20), s):
						out.append(i)
		else:
			for q in _swing_points(p):
				for j in _near(_grid_a, q, ROPE):
					if banned.has(anchor_owner[j]):
						continue
					var b := anchors[j]
					if b.y > q.y + 150.0:
						continue
					if b.distance_to(q) <= ROPE and _los(q, b):
						out.append(-j - 1)
				for i in _near(_grid_s, q, 220.0):
					var s := stands[i]
					if absf(s.x - q.x) < 50.0 and s.y >= q.y - 2.0 and s.y - q.y < 220.0 and _los(q, s):
						out.append(i)
		for n in out:
			if parent.has(n):
				continue
			var np: Vector2 = stands[n] if n >= 0 else anchors[-n - 1]
			if np.y <= max_y:
				parent[n] = id
				queue.append(n)
	_seen = parent
	return {"ok": false, "best_y": best_p.y, "best_p": best_p, "path": [] as Array[int]}


func _path(parent: Dictionary, end: int) -> Array[int]:
	var out: Array[int] = [end]
	var n := end
	while parent[n] != n:
		n = parent[n]
		out.append(n)
	out.reverse()
	return out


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


## ------------------------------------------------------------------ the hook rule

## True when a real hook shot from p (rope 340, same rays as the game, moving things ignored)
## reaches a fixed steel hold clearly above p.
func hold_overhead(p: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.new()
	q.collision_mask = 1
	var ang := -175.0
	while ang <= -5.0:
		var d := Vector2(cos(deg_to_rad(ang)), sin(deg_to_rad(ang)))
		q.from = p
		q.to = p + d * REAL_ROPE
		var ex: Array[RID] = []
		q.exclude = ex
		for tries in 6:
			var res := space.intersect_ray(q)
			if res.is_empty():
				break
			var body = res.collider
			if not (body is StaticBody2D):
				ex.append(res.rid)
				q.exclude = ex
				continue
			var hit: Vector2 = res.position
			if body.has_meta("grapple") and bool(body.get_meta("grapple")) and hit.y < p.y - 40.0:
				return true
			break
		ang += 2.5
	return false


## Every place to check: floors, ball rest spots, moving platform
## ends. Returns the ones with no hold overhead.
func no_hold_spots(extra: Array[Vector2]) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for i in stands.size():
		if stand_plat.get(i, -1) >= 0 and not crumble_stand.has(i):
			spots.append(stands[i])
	spots.append_array(extra)
	for m in level.platform_movers:
		for e in [m.a, m.b]:
			var top: Vector2 = e - Vector2(0, m.size.y * 0.5 + 10.0)
			for dx in [-m.size.x * 0.4, 0.0, m.size.x * 0.4]:
				spots.append(top + Vector2(dx, 0))
	var out: Array[Vector2] = []
	for p in spots:
		if p.y < level.TOP + 60.0:
			continue        # out on the roof: you've won
		if not hold_overhead(p) and not _can_walk_off(p):
			out.append(p)
	return out


## Walking along this floor (stepping over small lips), is there an edge to drop off?
## Dropping is always a way out: wherever you land gets checked in its own right.
func _can_walk_off(p: Vector2) -> bool:
	var ball := PhysicsShapeQueryParameters2D.new()
	var c := CircleShape2D.new()
	c.radius = 9.0
	ball.shape = c
	ball.collision_mask = 8
	ball.margin = 0.5
	for dir in [-1.0, 1.0]:
		var q := p
		for step in 200:
			# move 6 px sideways, stepping up at most 5 px
			var moved := false
			for lift_y in [0.0, -2.5, -5.0]:
				ball.transform = Transform2D(0.0, q + Vector2(0, lift_y - 0.5))
				ball.motion = Vector2(dir * 6.0, 0)
				var g := space.cast_motion(ball)
				if not g.is_empty() and g[0] >= 1.0:
					q += Vector2(dir * 6.0, lift_y - 0.5)
					moved = true
					break
			if not moved:
				break            # a wall
			ball.transform = Transform2D(0.0, q)
			ball.motion = Vector2(0, 40)
			var f := space.cast_motion(ball)
			if f.is_empty():
				break
			if f[0] * 40.0 > 30.0:
				return true      # nothing under you: an edge
			q.y += f[0] * 40.0
	return false


## ------------------------------------------------------------------ resting places

## Every place the worker (a 9 px ball) can come to rest: roll a ball off every edge and along
## every top, let it settle, collect where it stops. Jams (a ball wedged between two edges)
## go into `wedges`. Returns the rest spots that are not ordinary floor spots.
func rest_spots() -> Array[Vector2]:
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
				wedges.append(rest)
				continue
			if _is_stand_spot(rest):
				continue
			out.append(rest)
	return out


## Rest spots that aren't floors still need a way on up (on top of a bolt, in a pit...).
func pockets(rests: Array[Vector2]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for rest in rests:
		var id := stands.size()
		_add(_grid_s, stands, rest)
		stand_plat[id] = -1
		var goal := rest.y - 160.0
		if rest.y < level.TOP + 400.0:
			goal = level.TOP - 8.0
		if not _search(id, goal, rest.y + 700.0).ok:
			out.append(rest)
	return out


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


func _is_stand_spot(p: Vector2) -> bool:
	for i: int in _near(_grid_s, p, 40.0):
		var s := stands[i]
		if stand_plat.get(i, -1) >= 0 and absf(s.y + 1.0 - p.y) < 0.6 and absf(s.x - p.x) <= 28.0:
			return true
	return false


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
		ball.transform = Transform2D(0.0, p + Vector2(0, 0.6))
		ball.motion = Vector2.ZERO
		var info := space.get_rest_info(ball)
		if info.is_empty():
			p.y += 0.5
			continue
		var n: Vector2 = info.normal
		if absf(n.x) < 0.05:
			return p
		var side := signf(n.x)
		if last_side != 0.0 and side != last_side:
			_wedged = true
			return p
		last_side = side
		ball.transform = Transform2D(0.0, p + Vector2(0, -1.0))
		ball.motion = Vector2(side * 1.5, 0)
		var g := space.cast_motion(ball)
		if g.is_empty() or g[0] < 0.2:
			_wedged = true
			return p
		p += Vector2(side * 1.5 * g[0], -1.0)
	return Vector2(INF, INF)


## ------------------------------------------------------------------ variety

## Is there a second route through a stage? Find one, ban its holds, look for another.
## `entry` is where the main route comes into the stage. Returns {a, b, holds_a}.
func two_routes(entry: int, top_y: float) -> Dictionary:
	banned = {}
	var a := _search(entry, top_y, INF)
	if not a.ok:
		return {"a": false, "b": false}
	banned = _holds_of(a.path)
	var b := _search(entry, top_y, INF)
	banned = {}
	var used: Array[Vector2] = []
	for n in a.path:
		used.append(stands[n] if n >= 0 else anchors[-n - 1])
	var owners := _holds_of(a.path)
	owners.merge(_holds_of(b.path))
	var used_b: Array[Vector2] = []
	for n in b.path:
		used_b.append(stands[n] if n >= 0 else anchors[-n - 1])
	return {"a": true, "b": b.ok, "b_best": b.best_p, "a_path": used, "b_path": used_b, "owners": owners}
