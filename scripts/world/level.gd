class_name Level
extends Node2D
## Builds THE HOLLOW: a factory climbed from the warehouse floor to the top of the chimney.
## Coordinates: x 0..1600, ground at y = 0, the roof (the way out) at y = TOP (up is negative).
##
## Stages, each with its own machine and its own new idea, harder as you go:
##   1 Warehouse      learn to move: rack shelves, a freight hoist, the crane
##   2 Assembly Line  move blocks: carry crates past the presses into freight hoists
##   3 Furnace        vents blowing up, sideways and down
##   4 Shaft          stone, bolts and wind; the cargo hoist at its foot needs a crate from below
##   5 Boiler Room    steam jets with pressure gauges, pipe clamps, a steam piston
##   6 Belt Room      bucket elevators and drive belts that carry you if you hook a tray
##   7 Foundry        ladles of molten metal on overhead tracks, molten drips
##   8 Smokestack     brake vents that blind you with smoke
##   9 Chimney        wind, falling scrap, smoke, rotten planks, then out through the roof hatch
##
## Design rules used throughout:
##  * holds = steel with a cyan rim: shelf beams, gantries, pipe clamps, trolleys, ladles, trays,
##    locks on chains, a few bolts. Hazards are rust-red with a hazard rim (cogs, presses).
##  * every hold belongs to the building: lattice columns run up the whole tower (COLS) and every
##    beam, clamp, bolt, floor end and crane rail is bolted to one or carried on an arm from one
##  * no floor spans the building: a bad fall can take you a long way down, even to the start
##  * scripts/tools/route_check.gd proves the route and finds softlocks (run main with --routecheck):
##    every floor and resting place has a hold a real hook shot reaches, or an edge to drop off;
##    no seams a foot can jam in; every stage has two routes that share no holds

const W := 1600.0
const WALL := 60.0
const TOP := -27200.0

var decor_by_zone: Array[Decor] = []
var grapple_rects: Array[Rect2] = []
var static_holds: Array[Rect2] = []    # route checker data
var dynamic_holds: Array[Rect2] = []
var stand_tops: Array[Rect2] = []
var crumble_tops: Array[Rect2] = []
var lifts: Array[Dictionary] = []      # hoists: {deck (bottom), rise, key}
var key_lifts: Array[int] = []         # hoists the route can't do without (each needs a crate)
var platform_movers: Array[Dictionary] = []   # moving platforms you can stand on: {a, b, size}
var start_pos := Vector2(330, -10)
var crane_test_spot := Vector2(1100, -1420)

## Machines far from the camera sleep: no ticking, no drawing, no light. {node, y0, y1}
const CULL_MARGIN := 1300.0
var _cullables: Array[Dictionary] = []
var _cull_t := 0.0


func build() -> void:
	for i in Zones.LIST.size():
		var d := Decor.new()
		add_child(d)
		decor_by_zone.append(d)
	_frame()
	_shell()
	_warehouse()
	_assembly()
	_furnace()
	_shaft()
	_boiler()
	_belt_room()
	_foundry()
	_smokestack()
	_chimney()
	for ch in get_children():
		if ch is Lamp or ch is Mover or ch is Piston or ch is Gear or ch is ChainPendulum \
				or ch is HeatVent or ch is BucketBelt or ch is CrumblePlatform or ch is DebrisSpawner:
			var y0: float = (ch as Node2D).position.y
			var y1 := y0
			if ch is Mover:
				y0 = minf((ch as Mover).a.y, (ch as Mover).b.y)
				y1 = maxf((ch as Mover).a.y, (ch as Mover).b.y)
			elif ch is BucketBelt:
				y0 = minf((ch as BucketBelt).a.y, (ch as BucketBelt).b.y)
				y1 = maxf((ch as BucketBelt).a.y, (ch as BucketBelt).b.y)
			_cullables.append({"n": ch, "y0": y0 - 400.0, "y1": y1 + 400.0, "on": true})


## Wake what is near the camera, put the rest of the tower to sleep. Called every frame.
func cull(view_y: float, delta: float) -> void:
	_cull_t -= delta
	if _cull_t > 0.0:
		return
	_cull_t = 0.2
	for c in _cullables:
		var on: bool = view_y > float(c.y0) - CULL_MARGIN and view_y < float(c.y1) + CULL_MARGIN
		if on != bool(c.on):
			c.on = on
			var n: Node2D = c.n
			n.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
			n.visible = on


## Wake everything (tests that teleport around).
func wake_all() -> void:
	for c in _cullables:
		c.on = true
		(c.n as Node2D).process_mode = Node.PROCESS_MODE_INHERIT
		(c.n as Node2D).visible = true


## ---------------------------------------------------------------- primitives

func _block(r: Rect2, m: Block.Mat) -> Block:
	var b := Block.create(r, m)
	add_child(b)
	if m == Block.Mat.STEEL or m == Block.Mat.BOLT:
		grapple_rects.append(r)
		static_holds.append(r)
	if m != Block.Mat.BOLT:
		stand_tops.append(r)
	return b


## Large blocks are split into chunks so the renderer can cull them.
func _mass(x1: float, y1: float, x2: float, y2: float, m := Block.Mat.RUST) -> void:
	var top := minf(y1, y2)
	var bottom := maxf(y1, y2)
	var y := top
	while y < bottom:
		var h := minf(480.0, bottom - y)
		_block(Rect2(x1, y, x2 - x1, h), m)
		y += h


func rust(x1: float, top: float, x2: float, thick := 40.0) -> void:
	_block(Rect2(x1, top, x2 - x1, thick), Block.Mat.RUST)
	_carry_floor(Rect2(x1, top, x2 - x1, thick))


func hot(x1: float, top: float, x2: float, thick := 40.0) -> void:
	_block(Rect2(x1, top, x2 - x1, thick), Block.Mat.HOT)
	_carry_floor(Rect2(x1, top, x2 - x1, thick))


func oil(x1: float, top: float, x2: float, thick := 20.0) -> void:
	_block(Rect2(x1, top, x2 - x1, thick), Block.Mat.OIL)
	_carry_floor(Rect2(x1, top, x2 - x1, thick))


func steel(cx: float, top: float, w: float, h := 16.0) -> void:
	var r := Rect2(cx - w * 0.5, top, w, h)
	_block(r, Block.Mat.STEEL)
	_carry(r)


## A short steel clamp on a pipe. The pipe rises, bends, and runs to the nearest column.
func hanger(cx: float, cy: float, w := 70.0) -> void:
	_block(Rect2(cx - w * 0.5, cy - 7, w, 14), Block.Mat.STEEL)
	var d := _decor_at(cy)
	var pc := Color(0.22, 0.2, 0.19)
	var col := _nearest_col(cx)
	var bend := Vector2(cx, cy - 70.0)
	d.pipe(Vector2(cx, cy - 7), bend, 9.0, pc)
	if absf(col - cx) > 6.0:
		d.pipe(bend, Vector2(col, bend.y), 9.0, pc)
	d.plate(Rect2(col - 9, bend.y - 9, 18, 18))


## A steel eye bolted on: a plate behind it and a tie rod back to the nearest column.
func bolt(cx: float, cy: float) -> void:
	_block(Rect2(cx - 12, cy - 12, 24, 24), Block.Mat.BOLT)
	var d := _decor_at(cy)
	var col := _nearest_col(cx)
	if absf(col - cx) > 14.0:
		d.girder(Vector2(col, cy), Vector2(cx, cy), 10.0)
	d.plate(Rect2(cx - 17, cy - 17, 34, 34))


## ---------------------------------------------------------------- the frame
## The building stands on a grid of lattice columns. Every hold, floor and rail is carried by
## one: bolted to it, or on a cantilever arm with a knee brace. Nothing floats.

const COLS := [WALL, 430.0, 800.0, 1170.0, W - WALL]


func _frame() -> void:
	for zi in Zones.LIST.size():
		var z: Dictionary = Zones.LIST[zi]
		var d := decor_by_zone[zi]
		var y_bot := minf(float(z.bottom), 0.0)
		var y_top := maxf(float(z.top), TOP + 200.0)
		for i in range(1, COLS.size() - 1):
			var x: float = COLS[i]
			d.girder(Vector2(x, y_bot), Vector2(x, y_top), 26.0, Color(0.17, 0.165, 0.17))


func _nearest_col(x: float) -> float:
	var best: float = COLS[0]
	for c in COLS:
		if absf(c - x) < absf(best - x):
			best = c
	return best


## Hang a rect off the frame: a gusset where a column passes behind it, else a cantilever arm
## from the nearest column plus a knee brace underneath.
func _carry(r: Rect2) -> void:
	var d := _decor_at(r.position.y)
	for c in COLS:
		if c > r.position.x + 6.0 and c < r.end.x - 6.0:
			d.plate(Rect2(c - 16, r.position.y - 6, 32, r.size.y + 18))
			return
	var col := _nearest_col(r.get_center().x)
	var edge := r.position.x if col < r.position.x else r.end.x
	var mid_y := r.get_center().y
	var span := absf(edge - col)
	d.girder(Vector2(col, mid_y), Vector2(r.get_center().x, mid_y), maxf(8.0, r.size.y * 0.7))
	var drop := clampf(span * 0.75, 30.0, 120.0)
	d.pipe(Vector2(col, r.end.y + drop), Vector2(lerpf(col, edge, 0.85), r.end.y), 6.0, Color(0.25, 0.24, 0.24))
	d.plate(Rect2(col - 10, mid_y - 10, 20, 20))
	d.plate(Rect2(col - 8, r.end.y + drop - 8, 16, 16))


## Floors: each free end that no column passes under gets a knee brace from the nearest column.
func _carry_floor(r: Rect2) -> void:
	if r.size.y > 80.0 or r.size.x > W - WALL * 2.0 - 10.0:
		return
	var d := _decor_at(r.position.y)
	var under := false
	for c in COLS:
		if c > r.position.x + 20.0 and c < r.end.x - 20.0:
			under = true
			d.plate(Rect2(c - 16, r.end.y, 32, 14))
	if under:
		return
	for end_x in [r.position.x, r.end.x]:
		if end_x <= WALL + 2.0 or end_x >= W - WALL - 2.0:
			continue
		var col := _nearest_col(end_x)
		var span := absf(end_x - col)
		var drop := clampf(span * 0.75, 30.0, 140.0)
		d.girder(Vector2(col, r.end.y + 4), Vector2(end_x, r.end.y + 4), 8.0)
		d.pipe(Vector2(col, r.end.y + drop), Vector2(lerpf(col, end_x, 0.8), r.end.y + 2), 6.0, Color(0.25, 0.24, 0.24))


## Hazard: a turning cog. Not a hold.
func gear(cx: float, cy: float, r: float, spd: float) -> void:
	add_child(Gear.new().setup(Vector2(cx, cy), r, spd))
	_decor_at(cy).pipe(Vector2(cx, cy), Vector2(cx + (1 if cx < 800 else -1) * 900, cy), 16.0, Color(0.1, 0.08, 0.07))


## A moving steel platform (service cage).
func mover(a: Vector2, b: Vector2, w: float, period: float, phase := 0.0) -> void:
	_moving(a, b, w, period, phase, Mover.Style.PLATFORM)
	platform_movers.append({"a": a, "b": b, "size": Vector2(w, 18)})
	_decor_at(a.y).pipe(a, b, 4.0, Color(0.12, 0.1, 0.09))


## A crane hook (or a foundry ladle) on an overhead rail. The grab bar is the hold.
func trolley(a: Vector2, b: Vector2, w: float, period: float, phase := 0.0, style := Mover.Style.TROLLEY) -> void:
	_moving(a, b, w, period, phase, style)
	var lift := Vector2(0, -Mover.DROP - 8.0)
	var along := (b - a).normalized()
	var d := _decor_at(a.y)
	var ra := a + lift - along * 50.0
	var rb := b + lift + along * 50.0
	d.pipe(ra, rb, 8.0, Color(0.2, 0.19, 0.18))
	# the rail is hung from the frame at both ends
	for e: Vector2 in [ra, rb]:
		var col := _nearest_col(e.x)
		if absf(col - e.x) > 8.0:
			d.girder(Vector2(col, e.y), e, 10.0)
		d.plate(Rect2(col - 10, e.y - 10, 20, 20))


func _moving(a: Vector2, b: Vector2, w: float, period: float, phase: float, style: Mover.Style) -> void:
	var m := Mover.new().setup(a, b, Vector2(w, 18), period, phase)
	m.style = style
	add_child(m)
	grapple_rects.append(Rect2(a - Vector2(w * 0.5, 9), Vector2(w, 18)).merge(Rect2(b - Vector2(w * 0.5, 9), Vector2(w, 18))))
	dynamic_holds.append(grapple_rects.back())


## Hazard: a ram. Not a hold.
func piston(base: Vector2, dir: Vector2, stroke: float, head_w: float, wait: float, hold: float, phase := 0.0) -> void:
	add_child(Piston.new().setup(base, dir, stroke, head_w, wait, hold, phase))


## A stamping press over a line: a ram coming straight down, in a frame.
func press(x: float, base_y: float, stroke: float, phase := 0.0) -> void:
	piston(Vector2(x, base_y), Vector2.DOWN, stroke, 90, 1.8, 0.8, phase)
	var d := _decor_at(base_y)
	d.pipe(Vector2(x - 70, base_y - 40), Vector2(x - 70, base_y + stroke + 30), 10.0, Color(0.15, 0.13, 0.12))
	d.pipe(Vector2(x + 70, base_y - 40), Vector2(x + 70, base_y + stroke + 30), 10.0, Color(0.15, 0.13, 0.12))
	d.pipe(Vector2(x - 80, base_y - 30), Vector2(x + 80, base_y - 30), 22.0, Color(0.16, 0.14, 0.13))


## A chain swinging from the machine with a steel lock on the end. Only the lock is a hold.
func chain(pivot: Vector2, length: float, amp: float, period: float, phase := 0.0) -> void:
	add_child(ChainPendulum.new().setup(pivot, length, amp, period, phase))
	var reach := sin(amp) * length
	var low := cos(amp) * length
	var r := Rect2(pivot.x - reach - 17.0, pivot.y + low - 10.0, reach * 2.0 + 34.0, length - low + 36.0)
	grapple_rects.append(r)
	dynamic_holds.append(r)


func vent(x1: float, x2: float, base_y: float, h: float, on: float, off: float, phase := 0.0) -> void:
	add_child(HeatVent.new().setup(x1, x2, base_y, h, on, off, phase))
	lamp(Vector2((x1 + x2) * 0.5, base_y - 10), Color(1.0, 0.4, 0.1), 140.0, 0.25, false)


## A vent mounted on a wall or ceiling, blowing along `dir`.
func vent_dir(mount: Vector2, dir: Vector2, w: float, length: float, on: float, off: float, phase := 0.0) -> void:
	add_child(HeatVent.new().setup_dir(mount, dir, w, length, on, off, phase))
	lamp(mount + dir * 12.0, Color(1.0, 0.4, 0.1), 130.0, 0.25, false)


## A boiler steam jet with a pressure gauge.
func steam(mount: Vector2, dir: Vector2, w: float, length: float, on: float, off: float, phase := 0.0) -> void:
	var v := HeatVent.new().setup_dir(mount, dir, w, length, on, off, phase)
	v.boiler = true
	add_child(v)
	lamp(mount + dir * 12.0, Color(0.85, 0.9, 1.0), 120.0, 0.2, false)


## A bucket elevator / drive belt from pulley a to pulley b. Trays run a -> b on one side.
func paternoster(a: Vector2, b: Vector2, n: int, speed: float) -> void:
	var p := BucketBelt.new().setup(a, b, n, speed)
	add_child(p)
	grapple_rects.append(p.envelope())
	dynamic_holds.append(p.envelope())


## A freight hoist. The deck (110 wide) sits flush on the end of a floor whose top is floor_y;
## its load hopper hangs beside it over the open drop, on the `side` the floor ends (+1 right).
## The floor must end exactly at the deck's outer edge. Returns the deck's top at the top of
## its travel: put the landing flush with that, on the other side from the hopper.
func lift(deck_x: float, floor_y: float, rise: float, side := 1, ratio := 2.5, deadweight := 1.0, power := 1.0, is_key := false, land := 0) -> float:
	var deck := Rect2(deck_x, floor_y - CounterweightLift.DECK_H, 110, CounterweightLift.DECK_H)
	var hx := deck_x + 120.0 if side > 0 else deck_x - 86.0
	var hopper := Rect2(hx, floor_y + 6.0, 76, 44)
	var l := CounterweightLift.new().setup(deck, hopper, rise, 240.0, ratio)
	l.platform_mass = deadweight
	l.power = power * 2.0
	l.key = is_key
	l.land_side = float(land if land != 0 else -side)
	l.dock = Vector2(deck_x - 30.0 if side > 0 else deck_x + 140.0, floor_y - 12.0)
	add_child(l)
	lifts.append({"deck": deck, "rise": rise, "key": is_key})
	if is_key:
		key_lifts.append(lifts.size() - 1)
	var dd := _decor_at(floor_y)
	dd.sign_text(Vector2(hx - 4, floor_y + 70), "HOPPER", 12, Color(0.9, 0.7, 0.3, 0.5))
	return deck.position.y - rise


## A second way up a stage: holds alternating between two x positions every `step` px,
## from y_from up to y_to. kind 0 = pipe clamps, 1 = bolts.
func column(xa: float, xb: float, y_from: float, y_to: float, step := 240.0, kind := 0) -> void:
	var y := y_from
	var k := 0
	while y >= y_to:
		var x := xa if k % 2 == 0 else xb
		if kind == 0:
			hanger(x, y, 70)
		else:
			bolt(x, y)
		y -= step
		k += 1


## Pallet-rack uprights (decor) between two heights.
func rack(x1: float, x2: float, bottom: float, top: float) -> void:
	var d := _decor_at((bottom + top) * 0.5)
	var c := Color(0.12, 0.16, 0.22)
	d.pipe(Vector2(x1, bottom), Vector2(x1, top), 12.0, c)
	d.pipe(Vector2(x2, bottom), Vector2(x2, top), 12.0, c)
	var y := bottom - 120.0
	while y > top + 60.0:
		d.cable(Vector2(x1, y), Vector2(x2, y - 120.0), 0.0)
		y -= 240.0


func crumble(cx: float, top: float, w: float) -> void:
	add_child(CrumblePlatform.new().setup(cx, top, w))
	var r := Rect2(cx - w * 0.5, top, w, 14)
	grapple_rects.append(r)
	dynamic_holds.append(r)
	stand_tops.append(r)
	crumble_tops.append(r)


func debris(x: float, y: float, imin: float, imax: float) -> void:
	add_child(DebrisSpawner.new().setup(Vector2(x, y), imin, imax))


func molten(x: float, y: float, imin: float, imax: float) -> void:
	var s := DebrisSpawner.new().setup(Vector2(x, y), imin, imax)
	s.molten = true
	add_child(s)


func crate(pos: Vector2, kind := Crate.Kind.CRATE) -> void:
	add_child(Crate.new().setup(pos, kind))


func lamp(pos: Vector2, c: Color, r := 170.0, flick := 0.08, fixture := true) -> void:
	add_child(Lamp.new().setup(pos, c, r, flick, fixture))


func _decor_at(y: float) -> Decor:
	return decor_by_zone[Zones.index_at(y)]


## ---------------------------------------------------------------- the shell

func _shell() -> void:
	_mass(0, 0, W, 300, Block.Mat.RUST)
	# outer walls, full height
	_mass(0, TOP, WALL, 0, Block.Mat.STONE)
	_mass(W - WALL, TOP, W, 0, Block.Mat.STONE)
	# the roof slab, with a hatch chimney in the middle, and low parapets on the roof
	_mass(WALL, TOP, 740, TOP + 200, Block.Mat.STONE)
	_mass(940, TOP, W - WALL, TOP + 200, Block.Mat.STONE)
	_block(Rect2(0, TOP - 60, WALL, 60), Block.Mat.STONE)
	_block(Rect2(W - WALL, TOP - 60, WALL, 60), Block.Mat.STONE)


## ---------------------------------------------------------------- 1. WAREHOUSE
## A slow start, one lesson per bay, each with its sign and a short fall if it goes wrong:
##   hook + reel  ->  swing  ->  the freight hoist  ->  the crane  ->  climb out.
## Every floor has a shelf or a beam within reach overhead.

func _warehouse() -> void:
	var d := decor_by_zone[0]
	var tip := Color(0.9, 0.75, 0.4, 0.7)
	d.sign_text(Vector2(1060, -380), "SECTOR 01 / WAREHOUSE", 26)
	d.sign_text(Vector2(1060, -350), "BLUE-EDGED STEEL HOLDS. RUST DOESN'T.", 16, Color(0.55, 0.85, 1.0, 0.55))
	d.sign_text(Vector2(1060, -326), "RED HURTS.", 16, Color(1.0, 0.5, 0.35, 0.6))

	# lesson 1: hook and reel, straight up a rack
	rack(250, 510, 0, -560)
	d.sign_text(Vector2(110, -120), "AIM AT THE SHELF. HOLD LEFT CLICK TO HOOK.", 16, tip)
	d.sign_text(Vector2(110, -96), "HOLD W TO REEL IN. S LETS ROPE OUT.", 16, tip)
	steel(380, -250, 220)
	steel(380, -480, 220)
	crate(Vector2(160, -20))
	lamp(Vector2(380, -300), Color(0.6, 0.85, 1.0), 200.0)
	# a loading gantry over the far end of the floor
	steel(1380, -300, 160)
	hanger(1450, -880, 70)                   # from the gantry, swing in onto the hoist deck
	lamp(Vector2(1380, -350), Color(0.6, 0.85, 1.0), 160.0)

	# lesson 2: swing across to the next rack (the floor is right below if you miss)
	rack(770, 950, 0, -840)
	d.sign_text(Vector2(110, -700), "HOOK THE NEXT SHELF. A / D TO SWING.", 16, tip)
	steel(860, -280, 180)
	steel(860, -540, 180)
	steel(860, -800, 180)                    # its top shelf runs straight onto the mezzanine
	lamp(Vector2(860, -620), Color(0.6, 0.85, 1.0), 170.0)

	# lesson 3: the mezzanine, with a crate waiting by the hoist
	rust(950, -800, 1190, 30)
	crate(Vector2(1120, -812))
	hanger(880, -1060, 80)
	hanger(1150, -1060, 80)

	# lesson 4: the freight hoist
	d.sign_text(Vector2(960, -1180), "[E] PICKS UP A CRATE. [E] AGAIN THROWS IT.", 14, tip)
	d.sign_text(Vector2(960, -1156), "STAND ON THE HOIST DECK, TOSS THE CRATE", 14, tip)
	d.sign_text(Vector2(960, -1132), "INTO THE HOPPER BESIDE IT. AIM CLOSE FOR A SOFT TOSS.", 14, tip)
	var top := lift(1190.0, -800.0, 600.0, 1, 2.5, 1.0, 1.0, true)
	rust(960, top, 1190, 30)                 # hoist landing, flush with the deck at the top
	crane_test_spot = Vector2(1100, top - 12)
	steel(1080, top - 300, 140)
	lamp(Vector2(1240, -900), Color(1.0, 0.7, 0.35), 170.0, 0.1)

	# lesson 5: the crane carries you across
	trolley(Vector2(1250, top - 196), Vector2(480, top - 196), 110, 9.0)
	d.sign_text(Vector2(960, top + 60), "HOOK THE CRANE AS IT PASSES. RIDE IT ACROSS,", 14, tip)
	d.sign_text(Vector2(960, top + 84), "THEN HOOK THE BEAMS ABOVE AND CLIMB OUT.", 14, tip)
	lamp(Vector2(850, top - 150), Color(0.6, 0.85, 1.0), 170.0)

	# lesson 6: climb out. Off the crane to the left, or the beams on the right.
	steel(1250, -1980, 120)
	steel(1420, -2230, 110)
	steel(780, -1950, 110)
	steel(560, -2150, 110)
	steel(950, -2420, 140)
	lamp(Vector2(700, -2060), Color(0.6, 0.85, 1.0), 170.0)
	lamp(Vector2(950, -2470), Color(0.6, 0.85, 1.0), 150.0, 0.3)


## ---------------------------------------------------------------- 2. ASSEMBLY LINE
## Two production lines, each ending at a freight hoist. The first needs two crates in its hopper.
## Up the right-hand wall there is a harder way: bolts and a rotten plank, no crates needed.

func _assembly() -> void:
	var d := decor_by_zone[1]
	d.sign_text(Vector2(110, -3020), "SECTOR 02 / ASSEMBLY LINE", 26, Color(1.0, 0.78, 0.3, 0.5))
	d.sign_text(Vector2(110, -2992), "THIS HOIST NEEDS TWO CRATES IN ITS HOPPER.", 16, Color(1.0, 0.8, 0.4, 0.5))
	d.pipe(Vector2(60, -3450), Vector2(1540, -3420), 20)
	d.pipe(Vector2(60, -4350), Vector2(1540, -4380), 24)
	d.cable(Vector2(100, -5000), Vector2(1500, -4950), 200)

	# into the hall from the warehouse beams (two ways in)
	steel(1250, -2760, 120)
	steel(1080, -2620, 100)

	# line 1: crates off the line, stacked under the presses, carried to the hoist deck
	rust(WALL, -2716, 830, 30)
	crate(Vector2(200, -2728))
	crate(Vector2(330, -2728))
	crate(Vector2(460, -2728))
	press(300, -3000, 210)
	press(560, -3000, 210, 0.5)
	hanger(150, -2960, 80)
	hanger(720, -2960, 80)
	var top1 := lift(830.0, -2716.0, 600.0, 1, 1.85, 3.0, 3.0)
	rust(560, top1, 830, 30)
	steel(700, top1 - 260, 120)
	lamp(Vector2(900, -2800), Color(1.0, 0.78, 0.35), 180.0, 0.1)

	# line 2: under two presses, to the second hoist
	rust(310, -3800, 1120, 30)
	crate(Vector2(1000, -3812))
	press(850, -4090, 210)
	press(650, -4090, 210, 0.5)
	hanger(1080, -3940, 80)
	hanger(420, -4060, 80)
	hanger(1210, -3760, 80)                  # round the end of line 2 onto its floor
	var top2 := lift(310.0, -3800.0, 700.0, -1, 2.5)
	rust(420, top2, 720, 30)
	steel(560, top2 - 270, 120)
	lamp(Vector2(360, -3880), Color(1.0, 0.78, 0.35), 160.0, 0.1)

	# the hard way up the right-hand wall: no crates, small bolts, a rotten plank
	steel(1350, -3080, 110)
	bolt(1420, -3360)
	bolt(1300, -3620)
	crumble(1420, -3860, 90)
	bolt(1350, -4120)
	bolt(1230, -4400)
	steel(1380, -4640, 100)
	bolt(1180, -4880)
	steel(960, -5080, 110)

	# the dispatch shelf: the crate the cargo hoist above the furnace will need
	hanger(380, -5000, 90)
	hanger(450, -5300, 70)
	rust(WALL, -5240, 360, 50)
	crate(Vector2(200, -5262))
	d.sign_text(Vector2(75, -5320), "CARGO HOIST ABOVE THE FURNACE NEEDS A LOAD. TAKE THIS.", 14, Color(0.9, 0.7, 0.3, 0.6))
	hanger(200, -5480, 80)
	steel(520, -5420, 140)
	steel(430, -5680, 120)                  # hangs past the furnace floor: swing right onto it
	lamp(Vector2(250, -5310), Color(1.0, 0.65, 0.3), 180.0, 0.15)

## ---------------------------------------------------------------- 3. FURNACE
## Vents everywhere: up, sideways off the walls, and down from the ceiling.

func _furnace() -> void:
	var d := decor_by_zone[2]
	d.sign_text(Vector2(110, -5900), "SECTOR 03 / SMELT LINE", 26, Color(1.0, 0.6, 0.25, 0.5))
	d.sign_text(Vector2(110, -5872), "VENTS BLOW THE LIGHT AROUND. HEAVY LOADS HOLD YOU DOWN.", 18, Color(1.0, 0.75, 0.4, 0.45))
	d.pipe(Vector2(60, -6000), Vector2(1540, -5950), 30, Color(0.18, 0.08, 0.04))
	d.pipe(Vector2(60, -7100), Vector2(1540, -7180), 26, Color(0.18, 0.08, 0.04))
	d.pipe(Vector2(1450, -5400), Vector2(1450, -8000), 18, Color(0.16, 0.07, 0.04))

	hot(560, -5560, 1290, 40)
	vent(1140, 1250, -5560, 540, 1.8, 2.6)
	steel(830, -5800, 120)
	steel(1110, -6030, 130)
	vent_dir(Vector2(W - WALL, -6150), Vector2.LEFT, 90, 650, 1.6, 2.4, 0.3)
	steel(1250, -6290, 120)
	steel(940, -6480, 110)
	lamp(Vector2(700, -6150), Color(1.0, 0.5, 0.2), 240.0, 0.1, false)

	# left rest ledge with an up-vent, then a down-vent over the climb out of it
	hot(300, -6560, 520, 30)
	vent(360, 460, -6560, 500, 1.6, 2.8, 0.5)
	gear(960, -6880, 140, -0.7)
	bolt(380, -6800)
	rust(350, -7180, 490, 30)
	vent_dir(Vector2(420, -7150), Vector2.DOWN, 100, 350, 1.5, 2.5, 0.1)
	steel(170, -7010, 110)
	steel(300, -7260, 120)
	lamp(Vector2(250, -6620), Color(1.0, 0.45, 0.15), 200.0, 0.2)

	hot(580, -7300, 800, 30)
	vent(640, 740, -7300, 540, 1.7, 2.5, 0.2)
	vent_dir(Vector2(WALL, -7650), Vector2.RIGHT, 90, 700, 1.6, 2.6, 0.6)
	steel(940, -7580, 140)
	gear(620, -7850, 90, 1.0)
	bolt(1100, -7800)
	vent_dir(Vector2(1180, -7950), Vector2.DOWN, 100, 420, 1.4, 2.6, 0.2)
	bolt(880, -7980)
	lamp(Vector2(690, -7400), Color(1.0, 0.45, 0.15), 200.0, 0.2)

	# the other way: up the left, across, and clamps on the riser pipe to the cargo dock
	steel(560, -6080, 110)
	steel(720, -6330, 110)
	hanger(1050, -6560, 70)
	column(1320, 1460, -6700, -7700, 245.0, 0)
	hanger(1480, -7950, 70)
	for y in [-5900.0, -6500.0, -7200.0, -7700.0]:
		lamp(Vector2(70, y), Color(1.0, 0.35, 0.08), 300.0, 0.15, false)
		lamp(Vector2(1530, y - 250), Color(1.0, 0.35, 0.08), 280.0, 0.15, false)


## ---------------------------------------------------------------- 4. SHAFT
## The cargo hoist at the bottom needs the crate from the assembly line. Then stone, bolts,
## swinging locks, a service cage and the wind.

func _shaft() -> void:
	var d := decor_by_zone[3]
	# cargo hoist: the only way across the gap below the shaft
	rust(1050, -8000, 1330, 50)
	var ctop := lift(1220.0, -8000.0, 560.0, 1, 2.5, 1.0, 1.8, true, 1)
	rust(1330, ctop, W - WALL, 30)
	hanger(1110, -8250, 80)                    # something to hook on the dock, going nowhere
	d.sign_text(Vector2(1060, -8130), "CARGO HOIST", 22, Color(0.9, 0.7, 0.3, 0.6))
	d.sign_text(Vector2(1060, -8106), "NO LOAD IN THE HOPPER, NO RIDE.", 14, Color(0.9, 0.7, 0.3, 0.55))
	lamp(Vector2(1300, -8100), Color(1.0, 0.75, 0.35), 170.0, 0.1)
	steel(1250, -8760, 110)
	hanger(1430, -8810, 70)
	column(640, 460, -9000, -11600, 240.0, 1)
	bolt(480, -11780)

	# masonry narrows the climb to a 760 px throat
	_mass(WALL, -11700, 420, -8900, Block.Mat.STONE)
	_mass(1180, -11700, W - WALL, -8900, Block.Mat.STONE)
	d.sign_text(Vector2(440, -9000), "SECTOR 04 / EXHAUST SHAFT", 24, Color(0.55, 0.75, 1.0, 0.45))
	d.pipe(Vector2(440, -8900), Vector2(440, -11700), 10, Color(0.08, 0.09, 0.11))
	d.pipe(Vector2(1160, -8900), Vector2(1160, -11700), 10, Color(0.08, 0.09, 0.11))

	steel(1000, -8880, 100)
	bolt(800, -9140)
	crumble(900, -9360, 90)
	bolt(720, -9560)
	rust(1110, -9540, 1180, 14)                # narrow emergency ledges
	chain(Vector2(800, -10000), 300, 0.5, 3.6)
	steel(1120, -9960, 100)
	rust(420, -10130, 490, 14)
	mover(Vector2(880, -10200), Vector2(880, -10600), 90, 5.0)   # service cage
	bolt(820, -10820)
	chain(Vector2(760, -11300), 280, 0.55, 3.2)
	crumble(920, -11190, 100)
	bolt(960, -11410)
	debris(800, -11660, 3.5, 6.0)
	debris(560, -11660, 4.5, 7.5)
	# oil-streaked section of wall: no friction if you slam into it
	_block(Rect2(400, -11000, 20, 500), Block.Mat.OIL)
	_block(Rect2(1180, -11000, 20, 500), Block.Mat.OIL)
	add_child(WindZone.new().setup(Rect2(420, -11700, 760, 1100), 1500.0))
	for y in [-9200.0, -9800.0, -10400.0, -11000.0, -11500.0]:
		lamp(Vector2(430, y), Color(0.5, 0.7, 1.0), 140.0, 0.3)
		lamp(Vector2(1170, y - 300), Color(0.5, 0.7, 1.0), 140.0, 0.3)


## ---------------------------------------------------------------- 5. BOILER ROOM
## Pipe clamps between boilers. Steam jets blast across the room; their gauges climb into
## the red just before they blow.

func _boiler() -> void:
	var d := decor_by_zone[4]
	d.sign_text(Vector2(1200, -11980), "SECTOR 05 / BOILER ROOM", 24, Color(0.85, 0.9, 1.0, 0.5))
	d.sign_text(Vector2(1200, -11956), "WATCH THE GAUGES.", 16, Color(0.85, 0.9, 1.0, 0.45))
	# the boilers themselves, and the pipe runs the clamps sit on
	d.pipe(Vector2(240, -12000), Vector2(240, -12900), 230, Color(0.11, 0.1, 0.1))
	d.pipe(Vector2(1360, -13050), Vector2(1360, -13900), 230, Color(0.11, 0.1, 0.1))
	d.pipe(Vector2(400, -12060), Vector2(1240, -12060), 16, Color(0.16, 0.14, 0.13))
	d.pipe(Vector2(60, -13150), Vector2(1100, -13150), 16, Color(0.16, 0.14, 0.13))
	d.pipe(Vector2(380, -13720), Vector2(1300, -14150), 14, Color(0.16, 0.14, 0.13))

	# out of the shaft: a beam over each wall top, so the tops are never a dead end
	steel(800, -11780, 120)
	steel(1330, -11940, 120)                  # over the right wall top, so it is never a dead end
	hanger(560, -12060)
	hanger(1040, -12060)
	steam(Vector2(WALL, -12260), Vector2.RIGHT, 80, 900, 1.6, 2.6, 0.0)
	hanger(800, -12340)
	hanger(1060, -12480)
	rust(1300, -12560, W - WALL, 24)          # boiler catwalk
	column(300, 480, -12300, -13260, 240.0, 0)   # clamps up the left boiler, through the blast

	column(1450, 1300, -13090, -14290, 240.0, 0)
	steel(1420, -14460, 110)
	steam(Vector2(1380, -12560), Vector2.UP, 100, 600, 1.7, 2.5, 0.3)
	hanger(1380, -12850)
	mover(Vector2(1050, -12950), Vector2(1050, -13300), 90, 5.0)   # steam piston
	steam(Vector2(W - WALL, -13320), Vector2.LEFT, 80, 1000, 1.5, 2.5, 0.4)
	hanger(560, -13400)
	rust(WALL, -13500, 330, 24)               # catwalk under a blow-down valve
	steam(Vector2(200, -13900), Vector2.DOWN, 100, 380, 1.4, 2.4, 0.2)
	hanger(420, -13720)
	chain(Vector2(700, -14150), 300, 0.55, 3.4)
	hanger(1200, -14150)
	steel(900, -14380, 110)
	for y in [-12100.0, -12700.0, -13300.0, -13900.0]:
		lamp(Vector2(80, y), Color(0.85, 0.9, 1.0), 180.0, 0.25)
		lamp(Vector2(1520, y - 250), Color(0.85, 0.9, 1.0), 180.0, 0.25)


## ---------------------------------------------------------------- 6. BELT ROOM
## Bucket elevators and drive belts. Hook a tray and it carries you.

func _belt_room() -> void:
	var d := decor_by_zone[5]
	d.sign_text(Vector2(800, -14480), "SECTOR 06 / BELT ROOM", 24, Color(1.0, 0.72, 0.3, 0.5))
	d.sign_text(Vector2(800, -14456), "HOOK A TRAY. LET IT CARRY YOU.", 16, Color(1.0, 0.75, 0.35, 0.45))
	d.pipe(Vector2(60, -15500), Vector2(1540, -15450), 18)
	d.cable(Vector2(100, -16700), Vector2(1500, -16650), 200)

	column(300, 150, -14940, -16860, 240.0, 0)
	hanger(1180, -14940, 70)
	hanger(1350, -15200, 70)
	hanger(850, -16080, 70)
	steel(300, -17140, 110)
	paternoster(Vector2(600, -14500), Vector2(600, -15100), 6, 70.0)
	rust(700, -15100, 1150, 24)               # walkway between the elevators
	paternoster(Vector2(1250, -15250), Vector2(950, -15800), 6, 70.0)
	gear(1400, -15650, 110, 0.8)
	rust(300, -15800, 800, 24)
	steel(160, -16050, 110)
	paternoster(Vector2(350, -16350), Vector2(1100, -16350), 8, 90.0)
	paternoster(Vector2(1300, -16400), Vector2(1300, -17000), 6, 80.0)
	gear(700, -16750, 120, -0.9)
	steel(1000, -17150, 110)
	for y in [-14700.0, -15400.0, -16100.0, -16800.0]:
		lamp(Vector2(80, y), Color(1.0, 0.72, 0.3), 200.0, 0.1)
		lamp(Vector2(1520, y - 250), Color(1.0, 0.72, 0.3), 200.0, 0.1)


## ---------------------------------------------------------------- 7. FOUNDRY
## Ladles of molten metal ride the overhead tracks. Grab the hanger, not the glow.

func _foundry() -> void:
	var d := decor_by_zone[6]
	d.sign_text(Vector2(110, -17360), "SECTOR 07 / FOUNDRY", 24, Color(1.0, 0.6, 0.25, 0.5))
	d.sign_text(Vector2(110, -17336), "RIDE THE LADLES. MIND THE DRIPS.", 16, Color(1.0, 0.65, 0.3, 0.45))
	d.pipe(Vector2(60, -18300), Vector2(1540, -18350), 20, Color(0.18, 0.08, 0.04))

	hot(450, -17300, 850, 30)                 # casting bench
	trolley(Vector2(1150, -17420), Vector2(450, -17420), 90, 6.0, 0.0, Mover.Style.LADLE)
	trolley(Vector2(400, -17900), Vector2(1150, -17900), 90, 6.5, 0.3, Mover.Style.LADLE)
	chain(Vector2(1000, -18750), 300, 0.6, 3.2)
	trolley(Vector2(650, -18500), Vector2(650, -18900), 90, 5.5, 0.0, Mover.Style.LADLE)
	steel(400, -19050, 110)
	hot(950, -19000, 1150, 30)                # crucible
	vent(1000, 1100, -19000, 500, 1.7, 2.6, 0.3)
	trolley(Vector2(500, -19300), Vector2(1200, -19300), 90, 6.0, 0.6, Mover.Style.LADLE)
	steel(1350, -19550, 110)
	steel(1050, -19720, 110)
	column(1460, 1300, -17350, -19270, 240.0, 0)
	steel(1300, -19860, 110)
	molten(800, -17700, 3.5, 6.0)
	molten(700, -18100, 3.0, 5.5)
	molten(300, -18700, 4.0, 7.0)
	molten(1100, -19150, 3.5, 6.0)
	for y in [-17500.0, -18200.0, -18900.0, -19500.0]:
		lamp(Vector2(80, y), Color(1.0, 0.45, 0.15), 260.0, 0.15, false)
		lamp(Vector2(1520, y - 250), Color(1.0, 0.45, 0.15), 260.0, 0.15, false)


## ---------------------------------------------------------------- 8. SMOKESTACK
## Bolts and locks between turning cogs, in smoke.

func _smokestack() -> void:
	var d := decor_by_zone[7]
	d.sign_text(Vector2(1110, -19860), "SECTOR 08 / SMOKESTACK", 26, Color(0.85, 1.0, 0.45, 0.5))
	d.sign_text(Vector2(1110, -19834), "BRAKE VENTS. WHEN IT HISSES, HOLD ON.", 18, Color(0.85, 1.0, 0.5, 0.45))
	d.pipe(Vector2(60, -20600), Vector2(1540, -20650), 22, Color(0.08, 0.1, 0.05))
	d.pipe(Vector2(800, -19800), Vector2(800, -22800), 34, Color(0.07, 0.08, 0.05))
	d.cable(Vector2(100, -21900), Vector2(1500, -21850), 240)

	bolt(780, -19880)
	gear(1150, -20000, 120, 1.1)
	steel(560, -20080, 110)
	bolt(330, -20280)
	chain(Vector2(650, -20750), 300, 0.6, 3.4)
	bolt(820, -20650)
	bolt(1220, -21020)
	rust(1300, -21000, W - WALL, 30)           # the only rest ledge in here
	bolt(1350, -21260)
	steel(1080, -21450, 110)
	mover(Vector2(620, -21560), Vector2(860, -21560), 80, 4.5)
	bolt(820, -21650)
	bolt(600, -21820)
	gear(900, -22000, 100, 1.4)
	steel(400, -22050, 110)
	crumble(880, -22380, 90)
	piston(Vector2(WALL, -22650), Vector2.RIGHT, 260, 70, 1.6, 0.6)
	steel(900, -22720, 110)
	bolt(700, -22920)
	column(300, 150, -20040, -22440, 240.0, 1)
	bolt(150, -22760)
	steel(300, -22900, 100)
	debris(1100, -22700, 4.0, 7.0)
	add_child(SmokeZone.new().setup(Rect2(WALL, -22800, W - WALL * 2, 3000), 909))
	for y in [-20200.0, -21000.0, -21800.0, -22500.0]:
		lamp(Vector2(80, y), Color(0.75, 1.0, 0.4), 200.0, 0.35)
		lamp(Vector2(1520, y - 300), Color(0.75, 1.0, 0.4), 200.0, 0.35)


## ---------------------------------------------------------------- 9. CHIMNEY
## Hard gusting wind, falling scrap, smoke, small bolts; the old heart; rotten planks; the hatch.

func _chimney() -> void:
	var d := decor_by_zone[8]
	d.sign_text(Vector2(110, -22960), "SECTOR 09 / CHIMNEY", 26, Color(0.8, 0.7, 1.0, 0.5))
	d.sign_text(Vector2(110, -22934), "HIGH WIND. FALLING SCRAP. MIND THE GUSTS.", 18, Color(0.8, 0.75, 1.0, 0.45))
	d.pipe(Vector2(60, -23700), Vector2(1540, -23650), 18, Color(0.06, 0.05, 0.09))
	d.cable(Vector2(100, -24600), Vector2(1500, -24650), 300)
	d.cable(Vector2(100, -26500), Vector2(1500, -26560), 180)

	steel(450, -23100, 100)
	bolt(300, -23330)
	bolt(760, -23620)
	gear(650, -23950, 100, -1.5)
	bolt(1200, -23950)
	steel(1000, -24180, 110)
	bolt(760, -24370)
	piston(Vector2(W - WALL, -24500), Vector2.LEFT, 260, 70, 1.6, 0.6)
	bolt(960, -24560)
	bolt(760, -24750)
	mover(Vector2(800, -25010), Vector2(1150, -25010), 80, 3.4)
	bolt(1160, -25280)
	bolt(1120, -25540)                         # reel up, swing left onto the old heart
	column(180, 350, -23340, -26460, 240.0, 1)   # bolts up the left wall, in the wind
	bolt(560, -26700)
	bolt(680, -26920)
	add_child(WindZone.new().setup(Rect2(WALL, -27000, W - WALL * 2, 4200), 1750.0))
	add_child(SmokeZone.new().setup(Rect2(WALL, -27000, W - WALL * 2, 4200), 4417))
	debris(300, -25950, 4.5, 7.0)
	debris(560, -25950, 3.5, 6.0)
	debris(1000, -25950, 3.0, 5.0)
	debris(1250, -25950, 3.5, 6.0)
	debris(400, -24600, 4.0, 7.0)
	debris(1100, -24300, 4.0, 7.0)
	# the old heart of the machine
	_block(Rect2(620, -25400, 440, 30), Block.Mat.BRASS)
	lamp(Vector2(840, -25500), Color(1.0, 0.7, 0.4), 420.0, 0.05, false)
	bolt(840, -25660)
	for y in [-23200.0, -23900.0, -24600.0, -25300.0]:
		lamp(Vector2(80, y), Color(0.75, 0.65, 1.0), 200.0, 0.4)
		lamp(Vector2(1520, y - 250), Color(0.75, 0.65, 1.0), 200.0, 0.4)

	# rotten rafters under the roof: keep moving
	crumble(620, -25880, 100)
	crumble(380, -26080, 100)
	bolt(560, -26300)
	crumble(830, -26400, 110)
	crumble(1060, -26560, 100)
	crumble(800, -26720, 100)
	# roof hatch: up through the chimney in the roof slab, out onto the roof
	bolt(840, -26880)
	bolt(790, TOP + 100)
	bolt(890, TOP + 100)
	_block(Rect2(705, TOP - 140, 130, 16), Block.Mat.STEEL)   # the hatch doors, two leaves propped open
	_block(Rect2(845, TOP - 140, 130, 16), Block.Mat.STEEL)
	_block(Rect2(712, TOP - 124, 8, 124), Block.Mat.RUST)     # its props, standing on the roof
	_block(Rect2(960, TOP - 124, 8, 124), Block.Mat.RUST)
	d.sign_text(Vector2(700, -26910), "ROOF HATCH", 18, Color(0.8, 0.75, 1.0, 0.6))
	debris(400, -26900, 4.0, 7.0)
	debris(1150, -26900, 3.5, 6.0)
	lamp(Vector2(840, -26960), Color(0.75, 0.8, 1.0), 180.0, 0.1)
