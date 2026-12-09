class_name Level
extends Node2D
## Builds THE HOLLOW: one continuous vertical machine, ~825 m tall.
## Coordinates: x 0..1600, ground at y = 0, the roof (the way out) at y = -20000 (up is negative).
##
## Design rules used throughout:
##  * grappleable = steel with a cyan rim (girders, bolts, gears, chains, pistons, movers)
##  * rust / stone / hot plate / oil are never grappleable
##  * consecutive holds are <= ~330 px apart (rope max 340) but often need a swing to reach
##  * broad rust ledges act as "catchers" so most falls are partial, a few are not.

const W := 1600.0
const WALL := 60.0
const TOP := -20000.0

var decor_by_zone: Array[Decor] = []
var grapple_rects: Array[Rect2] = []   # used by the reachability self-check
var static_holds: Array[Rect2] = []    # route checker data
var dynamic_holds: Array[Rect2] = []
var stand_tops: Array[Rect2] = []
var start_pos := Vector2(330, -10)


func build() -> void:
	for i in Zones.LIST.size():
		var d := Decor.new()
		add_child(d)
		decor_by_zone.append(d)
	_shell()
	_scrapyard()
	_furnace()
	_engine_room()
	_shaft()
	_core()
	_governor()
	_crown()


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


func hot(x1: float, top: float, x2: float, thick := 40.0) -> void:
	_block(Rect2(x1, top, x2 - x1, thick), Block.Mat.HOT)


func oil(x1: float, top: float, x2: float, thick := 20.0) -> void:
	_block(Rect2(x1, top, x2 - x1, thick), Block.Mat.OIL)


func steel(cx: float, top: float, w: float, h := 16.0) -> void:
	_block(Rect2(cx - w * 0.5, top, w, h), Block.Mat.STEEL)
	# hanger struts up into the darkness (visual)
	var d := _decor_at(top)
	d.cable(Vector2(cx - w * 0.35, top), Vector2(cx - w * 0.35 - 20, top - 400), 0.0)
	d.cable(Vector2(cx + w * 0.35, top), Vector2(cx + w * 0.35 + 20, top - 400), 0.0)


func bolt(cx: float, cy: float) -> void:
	_block(Rect2(cx - 12, cy - 12, 24, 24), Block.Mat.BOLT)
	_decor_at(cy).pipe(Vector2(cx, cy - 8), Vector2(cx, cy - 60), 3.0, Color(0.1, 0.09, 0.09))


func gear(cx: float, cy: float, r: float, spd: float) -> void:
	add_child(Gear.new().setup(Vector2(cx, cy), r, spd))
	grapple_rects.append(Rect2(cx - r, cy - r, r * 2, r * 2))
	dynamic_holds.append(Rect2(cx - r, cy - r, r * 2, r * 2))
	_decor_at(cy).pipe(Vector2(cx, cy), Vector2(cx + (1 if cx < 800 else -1) * 900, cy), 16.0, Color(0.1, 0.08, 0.07))


func mover(a: Vector2, b: Vector2, w: float, period: float, phase := 0.0) -> void:
	add_child(Mover.new().setup(a, b, Vector2(w, 18), period, phase))
	grapple_rects.append(Rect2(a - Vector2(w * 0.5, 9), Vector2(w, 18)).merge(Rect2(b - Vector2(w * 0.5, 9), Vector2(w, 18))))
	dynamic_holds.append(grapple_rects.back())
	_decor_at(a.y).pipe(a, b, 4.0, Color(0.12, 0.1, 0.09))


func piston(base: Vector2, dir: Vector2, stroke: float, head_w: float, wait: float, hold: float, phase := 0.0) -> void:
	add_child(Piston.new().setup(base, dir, stroke, head_w, wait, hold, phase))
	var tip := base + dir.normalized() * (stroke + 33.0)
	grapple_rects.append(Rect2(tip - Vector2(head_w, head_w) * 0.5, Vector2(head_w, head_w)))
	dynamic_holds.append(Rect2(base, Vector2.ZERO).expand(tip).grow(head_w * 0.4))


func chain(pivot: Vector2, length: float, amp: float, period: float, phase := 0.0) -> void:
	add_child(ChainPendulum.new().setup(pivot, length, amp, period, phase))
	var reach := sin(amp) * length
	grapple_rects.append(Rect2(pivot.x - reach, pivot.y, reach * 2.0, length))
	dynamic_holds.append(grapple_rects.back())


func vent(x1: float, x2: float, base_y: float, h: float, on: float, off: float, phase := 0.0) -> void:
	add_child(HeatVent.new().setup(x1, x2, base_y, h, on, off, phase))
	lamp(Vector2((x1 + x2) * 0.5, base_y - 10), Color(1.0, 0.4, 0.1), 140.0, 0.25, false)


func crumble(cx: float, top: float, w: float) -> void:
	add_child(CrumblePlatform.new().setup(cx, top, w))
	grapple_rects.append(Rect2(cx - w * 0.5, top, w, 14))
	dynamic_holds.append(grapple_rects.back())
	stand_tops.append(grapple_rects.back())


func debris(x: float, y: float, imin: float, imax: float) -> void:
	add_child(DebrisSpawner.new().setup(Vector2(x, y), imin, imax))


func crate(pos: Vector2, kind := Crate.Kind.CRATE) -> void:
	add_child(Crate.new().setup(pos, kind))


func lamp(pos: Vector2, c: Color, r := 170.0, flick := 0.08, fixture := true) -> void:
	add_child(Lamp.new().setup(pos, c, r, flick, fixture))


func _decor_at(y: float) -> Decor:
	return decor_by_zone[Zones.index_at(y)]


## ---------------------------------------------------------------- the shell

func _shell() -> void:
	# bedrock floor, with a counterweight pit at x 1140..1250
	_mass(0, 0, 1140, 300, Block.Mat.RUST)
	_mass(1250, 0, W, 300, Block.Mat.RUST)
	_mass(1140, 120, 1250, 300, Block.Mat.RUST)
	# outer walls, full height
	_mass(0, TOP, WALL, 0, Block.Mat.STONE)
	_mass(W - WALL, TOP, W, 0, Block.Mat.STONE)
	# the roof slab, with a hatch chimney in the middle, and low parapets on the roof
	_mass(WALL, TOP, 740, TOP + 200, Block.Mat.STONE)
	_mass(940, TOP, W - WALL, TOP + 200, Block.Mat.STONE)
	_block(Rect2(0, TOP - 60, WALL, 60), Block.Mat.STONE)
	_block(Rect2(W - WALL, TOP - 60, WALL, 60), Block.Mat.STONE)


## ---------------------------------------------------------------- 1. SCRAPYARD

func _scrapyard() -> void:
	var d := decor_by_zone[0]
	d.heap(Vector2(180, 0), 220, 70, 3)
	d.heap(Vector2(760, 0), 260, 90, 7)
	d.heap(Vector2(1000, -930), 300, 60, 11)
	d.sign_text(Vector2(110, -330), "SECTOR 01 / SCRAP RECLAIM", 26)
	d.sign_text(Vector2(110, -300), "STEEL HOLDS. RUST DOES NOT.", 18, Color(0.55, 0.85, 1.0, 0.45))
	d.pipe(Vector2(60, -520), Vector2(1540, -560), 22)
	d.pipe(Vector2(60, -1300), Vector2(700, -1260), 14)
	d.cable(Vector2(300, -1000), Vector2(1200, -1100), 120)
	d.cable(Vector2(100, -1700), Vector2(900, -1650), 160)

	# small solid scrap mounds on the floor (rust)
	rust(560, -26, 700, 26)
	rust(1440, -40, 1540, 40)

	# tutorial: first girders
	steel(380, -250, 170)
	steel(720, -470, 150)
	steel(430, -700, 150)
	steel(560, -965, 120)
	lamp(Vector2(380, -300), Color(0.6, 0.85, 1.0), 200.0)
	lamp(Vector2(720, -520), Color(0.6, 0.85, 1.0), 160.0)

	# counterweight lift (optional route teaching weight): stand on the platform,
	# throw the crate into the basket, ride up.
	crate(Vector2(1110, -20))
	add_child(CounterweightLift.new().setup(Rect2(1300, -14, 110, 14), Rect2(1150, -40, 90, 56), 600.0, 60.0, 2.5))
	steel(1195, -250, 100)                   # always a way out of the pit
	rust(1410, -612, W - WALL, 40)          # lift landing
	steel(1380, -880, 110)
	d.sign_text(Vector2(1150, -170), "LOAD BASKET", 16, Color(0.9, 0.7, 0.3, 0.55))
	lamp(Vector2(1460, -660), Color(1.0, 0.7, 0.35), 150.0, 0.2)

	# rest ledge 1 (catches most early falls)
	rust(700, -930, 1250, 40)
	steel(980, -1190, 160)
	steel(1320, -1420, 140)
	oil(1000, -1560, 1300, 20)               # slick landing: momentum carries you off
	steel(800, -1700, 150)
	steel(560, -1930, 140)
	steel(800, -2150, 140)
	rust(990, -2290, 1040, 14)               # narrow ledge
	lamp(Vector2(980, -1240), Color(0.6, 0.85, 1.0), 170.0)
	lamp(Vector2(1150, -1600), Color(0.6, 0.85, 1.0), 150.0, 0.3)

	# rest ledge 2, against the left wall, with a spare crate.
	# Swing off the girder above it and drop on; climb out via the girder beside the furnace floor.
	rust(WALL, -2240, 360, 50)
	crate(Vector2(200, -2260))
	steel(520, -2380, 140)
	steel(430, -2680, 120)                   # hangs past the furnace floor: swing right onto it
	lamp(Vector2(250, -2300), Color(1.0, 0.65, 0.3), 180.0, 0.15)


## ---------------------------------------------------------------- 2. FURNACE

func _furnace() -> void:
	var d := decor_by_zone[1]
	d.sign_text(Vector2(110, -2700), "SECTOR 02 / SMELT LINE", 26, Color(1.0, 0.6, 0.25, 0.5))
	d.sign_text(Vector2(110, -2672), "VENTS LIFT THE LIGHT. HEAVY LOADS SINK.", 18, Color(1.0, 0.75, 0.4, 0.45))
	d.pipe(Vector2(60, -3000), Vector2(1540, -2950), 30, Color(0.18, 0.08, 0.04))
	d.pipe(Vector2(60, -4100), Vector2(1540, -4180), 26, Color(0.18, 0.08, 0.04))
	d.pipe(Vector2(1450, -2400), Vector2(1450, -5000), 18, Color(0.16, 0.07, 0.04))

	hot(560, -2560, 1290, 40)
	vent(1140, 1250, -2560, 540, 1.8, 2.6)
	steel(1110, -3030, 130)
	steel(830, -2800, 120)
	gear(700, -3120, 120, 0.5)
	steel(1250, -3270, 120)
	mover(Vector2(480, -3420), Vector2(1100, -3420), 150, 7.0)
	lamp(Vector2(700, -3120), Color(1.0, 0.5, 0.2), 260.0, 0.1, false)

	# rest ledge
	hot(1150, -3640, W - WALL, 40)
	hot(300, -3560, 520, 30)
	vent(360, 460, -3560, 500, 1.6, 2.8, 0.5)
	gear(950, -3880, 140, -0.7)
	mover(Vector2(520, -3820), Vector2(520, -4180), 130, 6.0, 0.25)
	steel(240, -4250, 120)
	lamp(Vector2(1300, -3700), Color(1.0, 0.45, 0.15), 220.0, 0.2)

	hot(580, -4300, 800, 30)
	vent(640, 740, -4300, 540, 1.7, 2.5, 0.2)
	steel(520, -4500, 120)
	steel(940, -4580, 140)
	gear(900, -4790, 100, 0.9)
	steel(980, -5150, 120)                   # beside the engine-room ledge: swing right onto it
	lamp(Vector2(690, -4400), Color(1.0, 0.45, 0.15), 200.0, 0.2)

	# furnace mouths (visual hot glows on the walls)
	for y in [-2900.0, -3500.0, -4200.0, -4700.0]:
		lamp(Vector2(70, y), Color(1.0, 0.35, 0.08), 300.0, 0.15, false)
		lamp(Vector2(1530, y - 250), Color(1.0, 0.35, 0.08), 280.0, 0.15, false)


## ---------------------------------------------------------------- 3. ENGINE ROOM

func _engine_room() -> void:
	var d := decor_by_zone[2]
	d.sign_text(Vector2(1110, -5060), "SECTOR 03 / PRIME MOVER", 26, Color(1.0, 0.75, 0.35, 0.5))
	d.sign_text(Vector2(1110, -5034), "THE DRUM IS THE KEY.", 18, Color(1.0, 0.8, 0.45, 0.45))
	d.pipe(Vector2(60, -5450), Vector2(1540, -5400), 20)
	d.pipe(Vector2(60, -6600), Vector2(1540, -6650), 28)
	d.cable(Vector2(200, -7300), Vector2(1400, -7250), 200)

	rust(1050, -5000, W - WALL, 50)
	chain(Vector2(900, -5600), 300, 0.55, 4.2)
	steel(480, -5500, 130)
	steel(700, -5760, 120)

	# lift 2: needs the heavy drum in the basket
	rust(WALL, -5300, 255, 50)
	rust(345, -5300, 520, 50)
	crate(Vector2(440, -5322), Crate.Kind.DRUM)
	add_child(CounterweightLift.new().setup(Rect2(120, -5314, 110, 14), Rect2(260, -5300, 80, 56), 520.0, 50.0, 2.0))
	rust(240, -5830, 560, 40)
	lamp(Vector2(300, -5350), Color(1.0, 0.75, 0.35), 160.0, 0.1)

	steel(820, -6050, 120)
	gear(1150, -6080, 170, 0.45)
	steel(1350, -6380, 120)
	chain(Vector2(600, -6560), 280, 0.6, 3.6, 0.3)
	steel(380, -6700, 120)
	lamp(Vector2(1150, -6080), Color(1.0, 0.7, 0.3), 300.0, 0.05, false)

	# piston gallery
	rust(700, -7000, 1100, 50)
	piston(Vector2(1000, -6950), Vector2.DOWN, 220, 100, 1.8, 0.9)
	piston(Vector2(780, -6950), Vector2.DOWN, 230, 90, 1.8, 0.9, 0.5)
	rust(WALL, -6900, 520, 40)
	steel(300, -7150, 130)
	steel(620, -7300, 100)
	chain(Vector2(850, -7480), 300, 0.5, 5.0, 0.1)
	steel(1250, -7560, 120)
	piston(Vector2(W - WALL, -7660), Vector2.LEFT, 300, 70, 2.2, 0.6)
	lamp(Vector2(400, -6950), Color(1.0, 0.72, 0.3), 170.0, 0.12)
	lamp(Vector2(1300, -7620), Color(1.0, 0.72, 0.3), 170.0, 0.12)

	rust(1100, -7800, W - WALL, 50)


## ---------------------------------------------------------------- 4. SHAFT

func _shaft() -> void:
	var d := decor_by_zone[3]
	# masonry narrows the climb to a 760 px throat
	_mass(WALL, -10800, 420, -8000, Block.Mat.STONE)
	_mass(1180, -10800, W - WALL, -8000, Block.Mat.STONE)
	d.sign_text(Vector2(440, -8100), "SECTOR 04 / EXHAUST SHAFT", 24, Color(0.55, 0.75, 1.0, 0.45))
	d.pipe(Vector2(440, -8000), Vector2(440, -10800), 10, Color(0.08, 0.09, 0.11))
	d.pipe(Vector2(1160, -8000), Vector2(1160, -10800), 10, Color(0.08, 0.09, 0.11))

	bolt(940, -8030)
	bolt(760, -8260)
	crumble(900, -8460, 90)
	bolt(720, -8660)
	bolt(900, -8880)
	steel(1120, -9060, 100)
	rust(420, -9230, 490, 14)              # narrow emergency ledges
	rust(1110, -8640, 1180, 14)
	bolt(880, -9280)
	bolt(700, -9500)
	debris(800, -10760, 3.5, 6.0)
	debris(560, -10760, 4.5, 7.5)
	# oil-streaked section of wall: no friction if you slam into it
	_block(Rect2(400, -10100, 20, 500), Block.Mat.OIL)
	_block(Rect2(1180, -10100, 20, 500), Block.Mat.OIL)
	bolt(900, -9720)
	mover(Vector2(540, -9940), Vector2(1040, -9940), 44, 5.0)
	bolt(720, -10170)
	crumble(920, -10390, 100)
	bolt(960, -10610)
	add_child(WindZone.new().setup(Rect2(420, -10700, 760, 1000), 1150.0))
	# steel cap on the right wall top: grab its edge to climb out
	_block(Rect2(1180, -10812, 220, 20), Block.Mat.STEEL)
	for y in [-8300.0, -8900.0, -9500.0, -10100.0, -10600.0]:
		lamp(Vector2(430, y), Color(0.5, 0.7, 1.0), 140.0, 0.3)
		lamp(Vector2(1170, y - 300), Color(0.5, 0.7, 1.0), 140.0, 0.3)


## ---------------------------------------------------------------- 5. CORE

func _core() -> void:
	var d := decor_by_zone[4]
	d.sign_text(Vector2(1200, -10870), "SECTOR 05 / CORE", 26, Color(1.0, 0.65, 0.4, 0.5))
	d.pipe(Vector2(60, -11900), Vector2(1540, -11850), 24, Color(0.14, 0.06, 0.05))
	d.cable(Vector2(100, -12500), Vector2(1500, -12450), 260)

	gear(900, -11100, 130, 1.1)
	piston(Vector2(WALL, -11500), Vector2.RIGHT, 260, 80, 2.0, 0.6)
	chain(Vector2(500, -11700), 320, 0.7, 3.2)
	mover(Vector2(1000, -11500), Vector2(1300, -11800), 80, 4.5)
	hot(1340, -11250, W - WALL, 40)
	vent(1380, 1480, -11250, 620, 1.4, 2.2)
	bolt(1150, -12000)
	gear(800, -12180, 110, -1.3)
	bolt(450, -12400)
	mover(Vector2(300, -12500), Vector2(300, -12850), 80, 5.0, 0.5)
	chain(Vector2(600, -13000), 280, 0.65, 3.5, 0.2)
	piston(Vector2(W - WALL, -12880), Vector2.RIGHT * -1.0, 340, 80, 1.6, 0.5, 0.3)
	bolt(900, -12880)
	bolt(1120, -13050)
	bolt(1185, -13265)
	# the false summit: a cold furnace housing where the heart used to be. Rest. Then keep going.
	rust(620, -13200, 1060, 30)
	d.sign_text(Vector2(640, -13230), "HEART RELOCATED  >>  UP", 18, Color(1.0, 0.65, 0.4, 0.5))
	steel(840, -13470, 110)
	bolt(560, -13690)
	lamp(Vector2(840, -12000), Color(1.0, 0.45, 0.2), 700.0, 0.08, false)
	lamp(Vector2(840, -13260), Color(1.0, 0.6, 0.35), 200.0, 0.2)
	for y in [-11000.0, -11700.0, -12400.0]:
		lamp(Vector2(80, y), Color(1.0, 0.5, 0.3), 220.0, 0.2)
		lamp(Vector2(1520, y - 200), Color(1.0, 0.5, 0.3), 220.0, 0.2)


## ---------------------------------------------------------------- 6. GOVERNOR
## Gears and chains everywhere, but with girders between them and two ledges to rest on.
## Every so often the brakes vent smoke and you can only see your own headlamp.

func _governor() -> void:
	var d := decor_by_zone[5]
	d.sign_text(Vector2(1110, -13860), "SECTOR 06 / GOVERNOR", 26, Color(0.85, 1.0, 0.45, 0.5))
	d.sign_text(Vector2(1110, -13834), "BRAKE VENTS. WHEN IT HISSES, HOLD ON.", 18, Color(0.85, 1.0, 0.5, 0.45))
	d.pipe(Vector2(60, -14600), Vector2(1540, -14650), 22, Color(0.08, 0.1, 0.05))
	d.pipe(Vector2(800, -13800), Vector2(800, -16800), 34, Color(0.07, 0.08, 0.05))   # the governor spindle
	d.cable(Vector2(100, -15900), Vector2(1500, -15850), 240)

	gear(900, -13900, 110, 1.1)
	bolt(620, -14090)
	chain(Vector2(380, -14420), 240, 0.7, 3.0)
	steel(640, -14450, 120)
	gear(920, -14650, 110, -1.2)
	bolt(1180, -14830)
	rust(1260, -15000, W - WALL, 30)         # the only rest ledge in here
	steel(1000, -15100, 120)
	mover(Vector2(560, -15300), Vector2(900, -15300), 90, 4.0)
	bolt(400, -15500)
	chain(Vector2(640, -15860), 260, 0.75, 2.8)
	steel(900, -15800, 120)
	gear(700, -16080, 100, 1.4)
	bolt(1000, -16250)
	crumble(1260, -16420, 90)
	steel(1080, -16580, 120)
	piston(Vector2(WALL, -16650), Vector2.RIGHT, 260, 70, 1.6, 0.6)
	bolt(800, -16780)
	debris(1100, -16700, 4.0, 7.0)
	add_child(SmokeZone.new().setup(Rect2(WALL, -16800, W - WALL * 2, 3000), 909))
	for y in [-14200.0, -15000.0, -15800.0, -16500.0]:
		lamp(Vector2(80, y), Color(0.75, 1.0, 0.4), 200.0, 0.35)
		lamp(Vector2(1520, y - 300), Color(0.75, 1.0, 0.4), 200.0, 0.35)


## ---------------------------------------------------------------- 7. CROWN
## The top of the machine: wind, falling scrap, small bolts. Then the Heart, the roof hatch,
## and outside.

func _crown() -> void:
	var d := decor_by_zone[6]
	d.sign_text(Vector2(110, -16960), "SECTOR 07 / CROWN", 26, Color(0.8, 0.7, 1.0, 0.5))
	d.sign_text(Vector2(110, -16934), "ROOF ACCESS ABOVE THE HEART.", 18, Color(0.8, 0.75, 1.0, 0.45))
	d.pipe(Vector2(60, -17700), Vector2(1540, -17650), 18, Color(0.06, 0.05, 0.09))
	d.cable(Vector2(100, -18600), Vector2(1500, -18650), 300)

	bolt(560, -16990)
	steel(300, -17080, 100)
	mover(Vector2(400, -17300), Vector2(750, -17300), 80, 3.6)
	bolt(980, -17430)
	rust(1300, -17560, W - WALL, 30)         # the only rest ledge up here
	bolt(1000, -17700)
	gear(700, -17900, 100, -1.5)
	steel(400, -18100, 120)
	mover(Vector2(700, -18200), Vector2(700, -18500), 80, 4.0)
	bolt(1000, -18430)
	piston(Vector2(W - WALL, -18650), Vector2.LEFT, 260, 70, 1.6, 0.6)
	bolt(1140, -18720)
	mover(Vector2(1150, -19010), Vector2(800, -19010), 80, 3.4)
	bolt(1160, -19280)
	bolt(1120, -19540)                       # reel up, swing left onto the Heart
	# the whole Crown: gusting wind, falling scrap, and smoke drifting up from the Governor
	add_child(WindZone.new().setup(Rect2(WALL, -19800, W - WALL * 2, 3000), 1300.0))
	add_child(SmokeZone.new().setup(Rect2(WALL, -19800, W - WALL * 2, 3000), 4417))
	debris(300, -19700, 4.5, 7.0)
	debris(560, -19700, 3.5, 6.0)
	debris(1000, -19750, 3.0, 5.0)
	debris(1250, -19700, 3.5, 6.0)
	debris(400, -18900, 4.0, 7.0)
	# the Heart of the Hollow: last ledge before the roof
	_block(Rect2(620, -19400, 440, 30), Block.Mat.BRASS)
	lamp(Vector2(840, -19500), Color(1.0, 0.7, 0.4), 420.0, 0.05, false)
	# roof hatch: up through the chimney in the roof slab, out onto the roof
	bolt(840, -19660)
	bolt(840, -19900)
	_block(Rect2(705, -20140, 270, 16), Block.Mat.STEEL)   # the hatch lid, propped open over the hole
	_block(Rect2(712, -20124, 8, 124), Block.Mat.RUST)     # its props, standing on the roof
	_block(Rect2(960, -20124, 8, 124), Block.Mat.RUST)
	d.sign_text(Vector2(700, -19690), "ROOF HATCH", 18, Color(0.8, 0.75, 1.0, 0.6))
	lamp(Vector2(840, -19780), Color(0.75, 0.8, 1.0), 180.0, 0.1)
	for y in [-17200.0, -17900.0, -18600.0, -19300.0]:
		lamp(Vector2(80, y), Color(0.75, 0.65, 1.0), 200.0, 0.4)
		lamp(Vector2(1520, y - 250), Color(0.75, 0.65, 1.0), 200.0, 0.4)

## ---------------------------------------------------------------- self-check

## Returns a list of holds that have no other hold/ledge above them within rope range.
func reachability_report(max_gap := 335.0) -> Array:
	var issues := []
	for r in grapple_rects:
		if r.position.y < Zones.SUMMIT_Y + 200.0:
			continue
		var ok := false
		for o in grapple_rects:
			if o == r or o.position.y >= r.position.y - 20.0:
				continue
			if _rect_dist(r, o) <= max_gap:
				ok = true
				break
		if not ok:
			issues.append(r)
	return issues


func _rect_dist(a: Rect2, b: Rect2) -> float:
	var dx := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
	var dy := maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
	return sqrt(dx * dx + dy * dy)
