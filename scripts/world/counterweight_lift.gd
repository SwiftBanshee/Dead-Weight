class_name CounterweightLift
extends Node2D
## A freight hoist. A steel deck sits flush on the end of a floor; beside it, over the open
## drop, hangs a load hopper on the same cable. Toss crates into the hopper: when the hopper
## (x gearing) outweighs the deck and whoever is on it, the deck rises and the hopper sinks.
## At the top, once nobody is on the deck, the hopper tips its load out at the bottom of its
## travel, the crates go back to this hoist's loading dock and the deck comes back down,
## so a hoist is never left stranded at the top.

const DECK_H := 4.0           # thin enough to walk onto (the worker steps over lips < 6 px)

var ratio := 2.0
var platform_mass := 1.0     # the deck's own dead weight
var power := 1.0             # how hard the gearing drives it

var plat_rect := Rect2()      # the deck at the bottom
var basket_rect := Rect2()    # the hopper at the top of its travel
var travel := 400.0
var basket_travel := 220.0
var dock := Vector2.ZERO      # where tipped crates come back to
var s := 0.0
var s_vel := 0.0
var platform: AnimatableBody2D
var basket: AnimatableBody2D
var pulley := Vector2.ZERO
var key := false
var land_side := -1.0         # which side of the deck the top landing is on
var basket_area := Rect2()
var _moving_snd := 0.0
var _empty_top_t := 0.0
var _tip_t := 0.0             # > 0 while the hopper is tipped open


func setup(p_rect: Rect2, b_rect: Rect2, rise: float, b_drop: float, gear_ratio := 2.0) -> CounterweightLift:
	ratio = gear_ratio
	plat_rect = p_rect
	basket_rect = b_rect
	travel = rise
	basket_travel = b_drop
	return self


func _ready() -> void:
	add_to_group("lift")
	material = FX.surface_material()
	platform = _make_body([Rect2(Vector2.ZERO, plat_rect.size)], false, plat_rect.position, 1)
	var w := basket_rect.size.x
	var h := basket_rect.size.y
	# only crates hit the hopper: the worker drops straight past it
	basket = _make_body([Rect2(0, h - 6, w, 6), Rect2(0, 0, 5, h), Rect2(w - 5, 0, 5, h)], false, basket_rect.position, 16)
	pulley = Vector2((plat_rect.get_center().x + basket_rect.get_center().x) * 0.5, plat_rect.position.y - travel - 140.0)
	if dock == Vector2.ZERO:
		dock = Vector2(plat_rect.position.x - 30.0, plat_rect.position.y - 12.0)


func _make_body(rects: Array, grapple: bool, pos: Vector2, layer: int) -> AnimatableBody2D:
	var body := AnimatableBody2D.new()
	body.position = pos
	body.sync_to_physics = true
	body.collision_layer = layer
	body.collision_mask = 0
	body.set_meta("grapple", grapple)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	body.physics_material_override = pm
	for r: Rect2 in rects:
		var cs := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = r.size
		cs.shape = rs
		cs.position = r.get_center()
		body.add_child(cs)
	add_child(body)
	return body


func _mass_in(area: Rect2, count_player := true) -> float:
	var m := 0.0
	for p in get_tree().get_nodes_in_group("player"):
		if count_player and area.has_point(p.global_position):
			m += p.total_mass()
	for c in get_tree().get_nodes_in_group("crate"):
		if not c.carried and area.has_point(c.global_position):
			m += c.load_mass
			c.pin_to_plate()      # a crate doing a job is never sent back to its rack
	return m


func _crates_in(area: Rect2) -> Array:
	var out := []
	for c in get_tree().get_nodes_in_group("crate"):
		if not c.carried and area.has_point(c.global_position):
			out.append(c)
	return out


func _physics_process(delta: float) -> void:
	var pr := Rect2(platform.global_position + Vector2(-4, -26), Vector2(plat_rect.size.x + 8, 28))
	basket_area = Rect2(basket.global_position + Vector2(-6, -24), Vector2(basket_rect.size.x + 12, basket_rect.size.y + 24))
	var on_deck := _mass_in(pr)
	var m_platform := on_deck + platform_mass
	var m_basket := 0.0 if _tip_t > 0.0 else _mass_in(basket_area, false) * ratio
	var drive := m_basket - m_platform
	# at the top with nobody aboard: tip the hopper out and send the deck back down
	if s >= travel - 0.5 and on_deck < 0.01 and m_basket > 0.0:
		_empty_top_t += delta
		if _empty_top_t > 1.2:
			_tip_out()
	else:
		_empty_top_t = 0.0
	_tip_t = maxf(0.0, _tip_t - delta)
	var accel := clampf(drive, -3.0, 3.0) * 110.0 * power
	if absf(drive) < 0.05:
		accel = -s_vel * 4.0
	s_vel += accel * delta
	s_vel *= exp(-1.6 * delta)
	s_vel = clampf(s_vel, -170.0, 170.0)
	var before := s
	s = clampf(s + s_vel * delta, 0.0, travel)
	if (s == 0.0 or s == travel) and s != before and absf(s_vel) > 40.0:
		Sfx.play_at("lift_stop", platform.global_position, -4.0)
		get_tree().call_group("camera_rig", "add_trauma_at", platform.global_position, 0.2)
	if s == 0.0 or s == travel:
		s_vel = 0.0
	platform.position = plat_rect.position + Vector2(0, -s)
	basket.position = basket_rect.position + Vector2(0, s / travel * basket_travel)
	_moving_snd += absf(s - before)
	if _moving_snd > 18.0:
		_moving_snd = 0.0
		Sfx.play_at("tick", platform.global_position, -10.0, 0.6)
	queue_redraw()


## The hopper tips at the bottom of its travel: its crates go back to the loading dock.
func _tip_out() -> void:
	_empty_top_t = 0.0
	_tip_t = 2.5
	Sfx.play_at("clank_small", basket.global_position, -4.0, 0.8)
	var i := 0
	for c in _crates_in(basket_area):
		c.home = dock + Vector2(-24.0 * i, 0)
		c.respawn_home()
		i += 1


func _draw() -> void:
	var cable := Color(0.6, 0.58, 0.52)
	var pp := platform.position
	var bp := basket.position
	var ps := plat_rect.size
	var bs := basket_rect.size
	# head frame: a beam across the top carrying the pulley
	draw_rect(Rect2(Vector2(plat_rect.position.x - 10, pulley.y - 22), Vector2(basket_rect.end.x - plat_rect.position.x + 20, 10)), Color(0.16, 0.15, 0.15))
	draw_circle(pulley, 18.0, Color(0.2, 0.18, 0.17))
	draw_circle(pulley, 5.0, Color(0.55, 0.6, 0.65))
	draw_arc(pulley, 18.0, s * 0.05, s * 0.05 + TAU * 0.8, 16, Color(0.4, 0.42, 0.45), 2.0)
	# guide rails for the deck, all the way up
	draw_line(Vector2(plat_rect.position.x - 3, pulley.y - 12), Vector2(plat_rect.position.x - 3, plat_rect.end.y), Color(0.18, 0.15, 0.13), 3.0)
	draw_line(Vector2(plat_rect.end.x + 3, pulley.y - 12), Vector2(plat_rect.end.x + 3, plat_rect.end.y), Color(0.18, 0.15, 0.13), 3.0)
	# cables: deck sling and hopper bail
	var deck_top := pp + Vector2(ps.x * 0.5, -46)
	draw_line(pulley + Vector2(-18, 0), deck_top, cable, 1.8, true)
	draw_line(pulley + Vector2(18, 0), bp + Vector2(bs.x * 0.5, -22), cable, 1.8, true)
	# the deck: a steel plate with a low cage frame and a crossbar overhead
	var frame := Color(0.3, 0.33, 0.36)
	draw_line(pp + Vector2(2, 0), pp + Vector2(2, -46), frame, 3.0)
	draw_line(pp + Vector2(ps.x - 2, 0), pp + Vector2(ps.x - 2, -46), frame, 3.0)
	draw_line(pp + Vector2(0, -46), pp + Vector2(ps.x, -46), frame, 4.0)
	draw_rect(Rect2(pp, Vector2(ps.x, ps.y + 6)), Color(0.26, 0.31, 0.36))
	draw_rect(Rect2(pp, Vector2(ps.x, 2)), Color(0.55, 0.62, 0.68))
	var x := 4.0
	var stripe := 0
	while x < ps.x - 4.0:
		if stripe % 2 == 0:
			draw_rect(Rect2(pp + Vector2(x, ps.y + 2), Vector2(minf(8.0, ps.x - 4.0 - x), 4)), Color(0.8, 0.6, 0.1, 0.8))
		x += 8.0
		stripe += 1
	# the hopper: an open-topped bin with sloped sides, hung from a bail
	var bcol := Color(0.34, 0.2, 0.11)
	var top_l := bp
	var top_r := bp + Vector2(bs.x, 0)
	var bot_l := bp + Vector2(8, bs.y)
	var bot_r := bp + Vector2(bs.x - 8, bs.y)
	if _tip_t > 0.0:
		bot_r += Vector2(12, -8)      # the trap door swings open
	draw_colored_polygon(PackedVector2Array([top_l, top_r, bot_r, bot_l]), Color(0.12, 0.08, 0.06))
	draw_line(top_l, bot_l, bcol, 5.0)
	draw_line(top_r, bot_r, bcol, 5.0)
	draw_line(bot_l, bot_r, bcol, 6.0)
	draw_line(top_l + Vector2(-3, 0), top_r + Vector2(3, 0), Color(0.5, 0.32, 0.16), 3.0)
	draw_line(top_l, bp + Vector2(bs.x * 0.5, -22), cable, 1.2)
	draw_line(top_r, bp + Vector2(bs.x * 0.5, -22), cable, 1.2)
	# load gauge on the deck frame: shows the balance at a glance
	var g := pp + Vector2(ps.x * 0.5, -40)
	draw_rect(Rect2(g + Vector2(-18, 0), Vector2(36, 5)), Color(0.08, 0.08, 0.08))
	var k := clampf(s / travel, 0.0, 1.0)
	draw_rect(Rect2(g + Vector2(-18, 0), Vector2(36 * k, 5)), Color(0.55, 0.92, 1.0, 0.8))
