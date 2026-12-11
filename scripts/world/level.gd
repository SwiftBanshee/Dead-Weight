class_name Level
extends Node2D
## Builds THE HOLLOW: one continuous vertical machine, ~1440 m tall.
## Coordinates: x 0..1600, ground at y = 0, the roof (the way out) at y = -23000 (up is negative).
##
## Design rules used throughout:
##  * holds = steel with a cyan rim: girders, bolts, the odd moving platform, rotten planks
##  * hazards = rust-red with a hazard rim: cogs, swinging chains, pistons. They shove; they never hold.
##  * rust / stone / hot plate / oil are never holds (stone takes the hook only as a brake)
##  * consecutive holds are <= ~300 px apart (rope max 340) but most need a swing to reach
##  * every place you can stand has a hold above it in reach: no spot needs a restart
##  * one load-cell gate, at the Engine Room entrance, needs a crate carried up from the Scrapyard
##  * scripts/tools/route_check.gd proves all of this (run main with --routecheck)

const W := 1600.0
const WALL := 60.0
const TOP := -23000.0

var decor_by_zone: Array[Decor] = []
var grapple_rects: Array[Rect2] = []
var static_holds: Array[Rect2] = []    # route checker data
var dynamic_holds: Array[Rect2] = []
var stand_tops: Array[Rect2] = []
var crumble_tops: Array[Rect2] = []
var gate_rects: Array[Rect2] = []      # closed shutters (the route checker can treat them as walls)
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
	_rafters()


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


## Hazard: a turning cog. Not a hold.
func gear(cx: float, cy: float, r: float, spd: float) -> void:
	add_child(Gear.new().setup(Vector2(cx, cy), r, spd))
	_decor_at(cy).pipe(Vector2(cx, cy), Vector2(cx + (1 if cx < 800 else -1) * 900, cy), 16.0, Color(0.1, 0.08, 0.07))


## A moving steel platform. The only moving hold, so used sparingly.
func mover(a: Vector2, b: Vector2, w: float, period: float, phase := 0.0) -> void:
	add_child(Mover.new().setup(a, b, Vector2(w, 18), period, phase))
	grapple_rects.append(Rect2(a - Vector2(w * 0.5, 9), Vector2(w, 18)).merge(Rect2(b - Vector2(w * 0.5, 9), Vector2(w, 18))))
	dynamic_holds.append(grapple_rects.back())
	_decor_at(a.y).pipe(a, b, 4.0, Color(0.12, 0.1, 0.09))


## Hazard: a ram. Not a hold.
func piston(base: Vector2, dir: Vector2, stroke: float, head_w: float, wait: float, hold: float, phase := 0.0) -> void:
	add_child(Piston.new().setup(base, dir, stroke, head_w, wait, hold, phase))


## Hazard: a swinging chain and weight. Not a hold.
func chain(pivot: Vector2, length: float, amp: float, period: float, phase := 0.0) -> void:
	add_child(ChainPendulum.new().setup(pivot, length, amp, period, phase))


func vent(x1: float, x2: float, base_y: float, h: float, on: float, off: float, phase := 0.0) -> void:
	add_child(HeatVent.new().setup(x1, x2, base_y, h, on, off, phase))
	lamp(Vector2((x1 + x2) * 0.5, base_y - 10), Color(1.0, 0.4, 0.1), 140.0, 0.25, false)


## A vent mounted on a wall or ceiling, blowing along `dir`.
func vent_dir(mount: Vector2, dir: Vector2, w: float, length: float, on: float, off: float, phase := 0.0) -> void:
	add_child(HeatVent.new().setup_dir(mount, dir, w, length, on, off, phase))
	lamp(mount + dir * 12.0, Color(1.0, 0.4, 0.1), 130.0, 0.25, false)


func crumble(cx: float, top: float, w: float) -> void:
	add_child(CrumblePlatform.new().setup(cx, top, w))
	var r := Rect2(cx - w * 0.5, top, w, 14)
	grapple_rects.append(r)
	dynamic_holds.append(r)
	stand_tops.append(r)
	crumble_tops.append(r)


## A load cell on `plate`, opening the shutter `shut` in a barrier above it.
func gate(plate: Rect2, shut: Rect2) -> void:
	add_child(LoadGate.new().setup(plate, shut))
	gate_rects.append(shut)
	stand_tops.append(plate)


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
	_mass(0, 0, W, 300, Block.Mat.RUST)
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
## Vents everywhere: up, sideways off the walls, and down from the ceiling.

func _furnace() -> void:
	var d := decor_by_zone[1]
	d.sign_text(Vector2(110, -2900), "SECTOR 02 / SMELT LINE", 26, Color(1.0, 0.6, 0.25, 0.5))
	d.sign_text(Vector2(110, -2872), "VENTS BLOW THE LIGHT AROUND. HEAVY LOADS HOLD YOU DOWN.", 18, Color(1.0, 0.75, 0.4, 0.45))
	d.pipe(Vector2(60, -3000), Vector2(1540, -2950), 30, Color(0.18, 0.08, 0.04))
	d.pipe(Vector2(60, -4100), Vector2(1540, -4180), 26, Color(0.18, 0.08, 0.04))
	d.pipe(Vector2(1450, -2400), Vector2(1450, -5000), 18, Color(0.16, 0.07, 0.04))

	hot(560, -2560, 1290, 40)
	vent(1140, 1250, -2560, 540, 1.8, 2.6)
	steel(830, -2800, 120)
	steel(1110, -3030, 130)
	vent_dir(Vector2(W - WALL, -3150), Vector2.LEFT, 90, 650, 1.6, 2.4, 0.3)
	steel(1250, -3290, 120)
	steel(940, -3480, 110)
	bolt(660, -3600)
	lamp(Vector2(700, -3150), Color(1.0, 0.5, 0.2), 240.0, 0.1, false)

	# left rest ledge with an up-vent, then a down-vent over the climb out of it
	hot(300, -3560, 520, 30)
	vent(360, 460, -3560, 500, 1.6, 2.8, 0.5)
	gear(960, -3880, 140, -0.7)
	bolt(380, -3800)
	rust(350, -4180, 490, 30)
	vent_dir(Vector2(420, -4150), Vector2.DOWN, 100, 350, 1.5, 2.5, 0.1)
	steel(170, -4010, 110)
	steel(300, -4260, 120)
	lamp(Vector2(250, -3620), Color(1.0, 0.45, 0.15), 200.0, 0.2)

	hot(580, -4300, 800, 30)
	vent(640, 740, -4300, 540, 1.7, 2.5, 0.2)
	steel(500, -4480, 120)
	vent_dir(Vector2(WALL, -4650), Vector2.RIGHT, 90, 700, 1.6, 2.6, 0.6)
	steel(940, -4580, 140)
	gear(620, -4850, 90, 1.0)
	bolt(1100, -4800)
	vent_dir(Vector2(1180, -4950), Vector2.DOWN, 100, 420, 1.4, 2.6, 0.2)
	bolt(880, -4980)
	steel(960, -5180, 120)                     # beside the engine-room ledge: swing right onto it
	lamp(Vector2(690, -4400), Color(1.0, 0.45, 0.15), 200.0, 0.2)

	for y in [-2900.0, -3500.0, -4200.0, -4700.0]:
		lamp(Vector2(70, y), Color(1.0, 0.35, 0.08), 300.0, 0.15, false)
		lamp(Vector2(1530, y - 250), Color(1.0, 0.35, 0.08), 280.0, 0.15, false)


## ---------------------------------------------------------------- 3. ENGINE ROOM
## A barrier with a load cell right at the entrance: no crate, no way up.

func _engine_room() -> void:
	var d := decor_by_zone[2]
	d.sign_text(Vector2(1110, -5060), "SECTOR 03 / PRIME MOVER", 26, Color(1.0, 0.75, 0.35, 0.5))
	d.sign_text(Vector2(1110, -5034), "LOAD CELL BELOW THE GATE. NO LOAD, NO WAY UP.", 16, Color(1.0, 0.8, 0.45, 0.5))
	d.pipe(Vector2(60, -5450), Vector2(1540, -5400), 20)
	d.pipe(Vector2(60, -6600), Vector2(1540, -6650), 28)
	d.cable(Vector2(200, -7300), Vector2(1400, -7250), 200)

	rust(1050, -5000, W - WALL, 50)
	gate(Rect2(1380, -5008, 120, 8), Rect2(1180, -5330, 170, 40))
	steel(1260, -5160, 110)
	rust(WALL, -5330, 1180, 40)
	rust(1350, -5330, W - WALL, 40)
	bolt(1265, -5400)
	lamp(Vector2(1440, -5060), Color(1.0, 0.75, 0.35), 160.0, 0.1)

	steel(1000, -5600, 120)
	chain(Vector2(760, -6050), 330, 0.55, 4.2)
	bolt(720, -5780)
	steel(450, -5960, 110)
	bolt(280, -6200)
	steel(480, -6420, 110)
	gear(1000, -6450, 150, 0.5)
	bolt(740, -6600)
	bolt(1020, -6700)
	lamp(Vector2(1000, -6450), Color(1.0, 0.7, 0.3), 300.0, 0.05, false)

	# piston gallery
	rust(700, -7080, 1100, 50)
	piston(Vector2(760, -7030), Vector2.DOWN, 220, 90, 1.8, 0.9)
	piston(Vector2(900, -7030), Vector2.DOWN, 220, 90, 1.8, 0.9, 0.5)
	steel(1260, -6850, 110)
	bolt(1250, -7120)
	piston(Vector2(W - WALL, -7300), Vector2.LEFT, 300, 70, 2.2, 0.6)
	steel(1000, -7330, 110)
	bolt(1150, -7600)
	bolt(1200, -7900)
	rust(1250, -7800, W - WALL, 50)
	lamp(Vector2(400, -6950), Color(1.0, 0.72, 0.3), 170.0, 0.12)
	lamp(Vector2(1300, -7620), Color(1.0, 0.72, 0.3), 170.0, 0.12)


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
	rust(1110, -8640, 1180, 14)                # narrow emergency ledges, each with a bolt above
	bolt(1060, -8860)
	bolt(900, -8880)
	steel(1120, -9060, 100)
	rust(420, -9230, 490, 14)
	bolt(560, -9440)
	bolt(880, -9280)
	bolt(700, -9500)
	bolt(900, -9720)
	bolt(620, -9930)
	bolt(780, -10140)
	crumble(920, -10390, 100)
	bolt(960, -10610)
	debris(800, -10760, 3.5, 6.0)
	debris(560, -10760, 4.5, 7.5)
	# oil-streaked section of wall: no friction if you slam into it
	_block(Rect2(400, -10100, 20, 500), Block.Mat.OIL)
	_block(Rect2(1180, -10100, 20, 500), Block.Mat.OIL)
	add_child(WindZone.new().setup(Rect2(420, -10800, 760, 1100), 1500.0))
	for y in [-8300.0, -8900.0, -9500.0, -10100.0, -10600.0]:
		lamp(Vector2(430, y), Color(0.5, 0.7, 1.0), 140.0, 0.3)
		lamp(Vector2(1170, y - 300), Color(0.5, 0.7, 1.0), 140.0, 0.3)


## ---------------------------------------------------------------- 5. CORE

func _core() -> void:
	var d := decor_by_zone[4]
	d.sign_text(Vector2(1200, -10870), "SECTOR 05 / CORE", 26, Color(1.0, 0.65, 0.4, 0.5))
	d.pipe(Vector2(60, -11900), Vector2(1540, -11850), 24, Color(0.14, 0.06, 0.05))
	d.cable(Vector2(100, -12500), Vector2(1500, -12450), 260)

	steel(800, -10880, 120)
	steel(1330, -11040, 120)                   # above the shaft's right wall top
	steel(260, -11040, 120)                    # and the left one
	bolt(1040, -11090)
	gear(560, -11250, 110, 1.1)
	steel(1180, -11330, 110)
	hot(1340, -11300, W - WALL, 40)
	vent(1380, 1480, -11300, 600, 1.4, 2.2)
	bolt(1420, -11560)
	steel(1150, -11650, 110)
	chain(Vector2(560, -12000), 320, 0.7, 3.2)
	bolt(900, -11850)
	steel(1150, -12060, 110)
	rust(820, -12330, 980, 30)
	vent_dir(Vector2(900, -12300), Vector2.DOWN, 100, 380, 1.5, 2.3, 0.4)
	bolt(1350, -12280)
	steel(1100, -12500, 110)
	gear(700, -12550, 110, -1.3)
	bolt(1300, -12720)
	piston(Vector2(W - WALL, -12900), Vector2.LEFT, 340, 80, 1.6, 0.5, 0.3)
	bolt(1100, -12940)
	bolt(1230, -13180)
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
## Bolts between turning cogs and swinging weights, in smoke.

func _governor() -> void:
	var d := decor_by_zone[5]
	d.sign_text(Vector2(1110, -13860), "SECTOR 06 / GOVERNOR", 26, Color(0.85, 1.0, 0.45, 0.5))
	d.sign_text(Vector2(1110, -13834), "BRAKE VENTS. WHEN IT HISSES, HOLD ON.", 18, Color(0.85, 1.0, 0.5, 0.45))
	d.pipe(Vector2(60, -14600), Vector2(1540, -14650), 22, Color(0.08, 0.1, 0.05))
	d.pipe(Vector2(800, -13800), Vector2(800, -16800), 34, Color(0.07, 0.08, 0.05))
	d.cable(Vector2(100, -15900), Vector2(1500, -15850), 240)

	bolt(780, -13880)
	gear(1150, -14000, 120, 1.1)
	steel(560, -14080, 110)
	bolt(330, -14280)
	chain(Vector2(650, -14750), 300, 0.6, 3.4)
	steel(540, -14500, 110)
	bolt(820, -14650)
	bolt(1050, -14800)
	bolt(1220, -15020)
	rust(1300, -15000, W - WALL, 30)           # the only rest ledge in here
	bolt(1350, -15260)
	steel(1080, -15450, 110)
	mover(Vector2(620, -15560), Vector2(860, -15560), 80, 4.5)
	bolt(820, -15650)
	bolt(600, -15820)
	gear(900, -16000, 100, 1.4)
	steel(400, -16050, 110)
	bolt(620, -16260)
	crumble(880, -16380, 90)
	bolt(1120, -16520)
	piston(Vector2(WALL, -16650), Vector2.RIGHT, 260, 70, 1.6, 0.6)
	steel(900, -16720, 110)
	bolt(700, -16920)
	debris(1100, -16700, 4.0, 7.0)
	add_child(SmokeZone.new().setup(Rect2(WALL, -16800, W - WALL * 2, 3000), 909))
	for y in [-14200.0, -15000.0, -15800.0, -16500.0]:
		lamp(Vector2(80, y), Color(0.75, 1.0, 0.4), 200.0, 0.35)
		lamp(Vector2(1520, y - 300), Color(0.75, 1.0, 0.4), 200.0, 0.35)


## ---------------------------------------------------------------- 7. CROWN
## The top of the machine: hard gusting wind, falling scrap, smoke, small bolts. The Heart.

func _crown() -> void:
	var d := decor_by_zone[6]
	d.sign_text(Vector2(110, -16960), "SECTOR 07 / CROWN", 26, Color(0.8, 0.7, 1.0, 0.5))
	d.sign_text(Vector2(110, -16934), "HIGH WIND. FALLING SCRAP. MIND THE GUSTS.", 18, Color(0.8, 0.75, 1.0, 0.45))
	d.pipe(Vector2(60, -17700), Vector2(1540, -17650), 18, Color(0.06, 0.05, 0.09))
	d.cable(Vector2(100, -18600), Vector2(1500, -18650), 300)

	steel(450, -17100, 100)
	bolt(300, -17330)
	bolt(520, -17500)
	bolt(760, -17620)
	bolt(1000, -17760)
	gear(650, -17950, 100, -1.5)
	bolt(1200, -17950)
	steel(1000, -18180, 110)
	bolt(760, -18370)
	piston(Vector2(W - WALL, -18500), Vector2.LEFT, 260, 70, 1.6, 0.6)
	bolt(960, -18560)
	bolt(760, -18750)
	mover(Vector2(800, -19010), Vector2(1150, -19010), 80, 3.4)
	bolt(1160, -19280)
	bolt(1120, -19540)                         # reel up, swing left onto the Heart
	add_child(WindZone.new().setup(Rect2(WALL, -20000, W - WALL * 2, 3200), 1750.0))
	add_child(SmokeZone.new().setup(Rect2(WALL, -20000, W - WALL * 2, 3200), 4417))
	debris(300, -19950, 4.5, 7.0)
	debris(560, -19950, 3.5, 6.0)
	debris(1000, -19950, 3.0, 5.0)
	debris(1250, -19950, 3.5, 6.0)
	debris(400, -18600, 4.0, 7.0)
	debris(1100, -18300, 4.0, 7.0)
	# the Heart of the Hollow
	_block(Rect2(620, -19400, 440, 30), Block.Mat.BRASS)
	lamp(Vector2(840, -19500), Color(1.0, 0.7, 0.4), 420.0, 0.05, false)
	bolt(840, -19660)
	for y in [-17200.0, -17900.0, -18600.0, -19300.0]:
		lamp(Vector2(80, y), Color(0.75, 0.65, 1.0), 200.0, 0.4)
		lamp(Vector2(1520, y - 250), Color(0.75, 0.65, 1.0), 200.0, 0.4)


## ---------------------------------------------------------------- 8. RAFTERS
## Rotten catwalks under the roof. Nearly every hold gives way: stand or hang too long and
## it drops. Keep moving. Then up the hatch and out.

func _rafters() -> void:
	var d := decor_by_zone[7]
	d.sign_text(Vector2(110, -20060), "SECTOR 08 / RAFTERS", 26, Color(0.9, 0.75, 0.55, 0.5))
	d.sign_text(Vector2(110, -20034), "CONDEMNED. NOTHING UP HERE WILL HOLD FOR LONG.", 18, Color(0.9, 0.75, 0.55, 0.45))
	d.pipe(Vector2(60, -21100), Vector2(1540, -21150), 16, Color(0.09, 0.07, 0.05))
	d.cable(Vector2(100, -21900), Vector2(1500, -21850), 220)
	d.cable(Vector2(100, -22500), Vector2(1500, -22560), 180)

	crumble(620, -19880, 100)
	crumble(380, -20080, 100)
	bolt(560, -20300)
	crumble(830, -20400, 110)
	crumble(1100, -20560, 100)
	crumble(1330, -20760, 100)
	bolt(1120, -20960)
	crumble(860, -21080, 110)
	crumble(600, -21250, 100)
	crumble(350, -21430, 100)
	steel(500, -21680, 110)                    # the one sound beam
	crumble(760, -21820, 100)
	crumble(1020, -21990, 100)
	bolt(1280, -22160)
	crumble(1060, -22360, 100)
	crumble(800, -22530, 100)
	# roof hatch: up through the chimney in the roof slab, out onto the roof
	bolt(840, -22660)
	bolt(840, -22900)
	_block(Rect2(705, -23140, 270, 16), Block.Mat.STEEL)   # the hatch lid, propped open over the hole
	_block(Rect2(712, -23124, 8, 124), Block.Mat.RUST)     # its props, standing on the roof
	_block(Rect2(960, -23124, 8, 124), Block.Mat.RUST)
	d.sign_text(Vector2(700, -22690), "ROOF HATCH", 18, Color(0.8, 0.75, 1.0, 0.6))
	debris(400, -22780, 4.0, 7.0)
	debris(1150, -22780, 3.5, 6.0)
	debris(800, -22780, 5.0, 8.0)
	lamp(Vector2(840, -22780), Color(0.75, 0.8, 1.0), 180.0, 0.1)
	for y in [-20300.0, -21000.0, -21700.0, -22400.0]:
		lamp(Vector2(80, y), Color(0.95, 0.75, 0.5), 180.0, 0.45)
		lamp(Vector2(1520, y - 250), Color(0.95, 0.75, 0.5), 180.0, 0.45)
