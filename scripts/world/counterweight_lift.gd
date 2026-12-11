class_name CounterweightLift
extends Node2D
## A platform geared to a basket. Weight in the basket (x ratio) must beat the
## weight on the platform (plus its own) for the platform to rise.
## Example: worker (2) on platform + platform (1) = 3. A crate (1.5 x 2 = 3) won't lift it;
## a drum (3 x 2 = 6) will. Carrying the drum yourself makes the platform heavier still.

var ratio := 2.0
var platform_mass := 1.0     # the platform's own dead weight
var power := 1.0             # how hard the gearing drives it (a bigger lift climbs faster)

var plat_rect := Rect2()      # resting (bottom) rect of platform
var basket_rect := Rect2()    # resting (top) rect of basket interior footprint
var travel := 400.0
var basket_travel := 60.0
var s := 0.0
var s_vel := 0.0
var platform: AnimatableBody2D
var basket: AnimatableBody2D
var pulley := Vector2.ZERO
var _moving_snd := 0.0
var key := false
var basket_area := Rect2()             # the route needs this one: its basket wants a crate carried from below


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
	platform = _make_body([Rect2(Vector2.ZERO, plat_rect.size)], true, plat_rect.position)
	var w := basket_rect.size.x
	var h := basket_rect.size.y
	basket = _make_body([Rect2(0, h - 6, w, 6), Rect2(0, 0, 5, h), Rect2(w - 5, 0, 5, h)], false, basket_rect.position)
	basket.collision_layer = 16     # only crates hit the basket: the worker can never get trapped in it
	pulley = Vector2((plat_rect.get_center().x + basket_rect.get_center().x) * 0.5, plat_rect.position.y - travel - 120.0)


func _make_body(rects: Array, grapple: bool, pos: Vector2) -> AnimatableBody2D:
	var body := AnimatableBody2D.new()
	body.position = pos
	body.sync_to_physics = true
	body.collision_layer = 1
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


func _physics_process(delta: float) -> void:
	var pr := Rect2(platform.global_position + Vector2(-4, -26), Vector2(plat_rect.size.x + 8, 28))
	basket_area = Rect2(basket.global_position + Vector2(0, -20), Vector2(basket_rect.size.x, basket_rect.size.y + 20))
	var br := Rect2(basket.global_position + Vector2(0, -20), Vector2(basket_rect.size.x, basket_rect.size.y + 20))
	var m_platform := _mass_in(pr) + platform_mass
	var m_basket := _mass_in(br, false) * ratio
	var drive := m_basket - m_platform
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


func _draw() -> void:
	var cable := Color(0.6, 0.58, 0.52)
	var pp := platform.position
	var bp := basket.position
	var ps := plat_rect.size
	var bs := basket_rect.size
	# pulley wheel + cables
	draw_circle(pulley, 16.0, Color(0.2, 0.18, 0.17))
	draw_circle(pulley, 5.0, Color(0.55, 0.6, 0.65))
	draw_arc(pulley, 16.0, s * 0.05, s * 0.05 + TAU * 0.8, 16, Color(0.4, 0.42, 0.45), 2.0)
	draw_line(pulley + Vector2(-16, 0), pp + Vector2(ps.x * 0.5, 0), cable, 1.6, true)
	draw_line(pulley + Vector2(16, 0), bp + Vector2(bs.x * 0.5, 0), cable, 1.6, true)
	draw_line(pp + Vector2(ps.x * 0.5, 0), pp + Vector2(4, 0), cable, 1.0)
	draw_line(pp + Vector2(ps.x * 0.5, 0), pp + Vector2(ps.x - 4, 0), cable, 1.0)
	# guide rails
	var rail_top := plat_rect.position.y - travel - 10.0
	draw_line(Vector2(plat_rect.position.x - 3, rail_top), Vector2(plat_rect.position.x - 3, plat_rect.end.y), Color(0.18, 0.15, 0.13), 3.0)
	draw_line(Vector2(plat_rect.end.x + 3, rail_top), Vector2(plat_rect.end.x + 3, plat_rect.end.y), Color(0.18, 0.15, 0.13), 3.0)
	# platform (grappleable steel)
	var pr := Rect2(pp, ps)
	draw_rect(pr, Color(0.26, 0.31, 0.36))
	draw_rect(Rect2(pp, Vector2(ps.x, 4)), Color(0.47, 0.56, 0.63))
	draw_rect(pr, Color(0.55, 0.92, 1.0, 0.8), false, 1.2)
	draw_line(pp + Vector2(6, ps.y * 0.6), pp + Vector2(ps.x - 6, ps.y * 0.6), Color(0.85, 0.62, 0.1, 0.8), 3.0)
	# basket (rust)
	var bcol := Color(0.3, 0.17, 0.1)
	draw_rect(Rect2(bp + Vector2(0, bs.y - 6), Vector2(bs.x, 6)), bcol)
	draw_rect(Rect2(bp, Vector2(5, bs.y)), bcol)
	draw_rect(Rect2(bp + Vector2(bs.x - 5, 0), Vector2(5, bs.y)), bcol)
	draw_line(bp + Vector2(0, 0), bp + Vector2(bs.x * 0.5, -18), cable, 1.0)
	draw_line(bp + Vector2(bs.x, 0), bp + Vector2(bs.x * 0.5, -18), cable, 1.0)
	# weight gauge on the platform side: shows balance at a glance
	var g := pp + Vector2(ps.x * 0.5, ps.y + 10)
	draw_rect(Rect2(g + Vector2(-18, 0), Vector2(36, 5)), Color(0.08, 0.08, 0.08))
	var k := clampf(s / travel, 0.0, 1.0)
	draw_rect(Rect2(g + Vector2(-18, 0), Vector2(36 * k, 5)), Color(0.55, 0.92, 1.0, 0.8))
