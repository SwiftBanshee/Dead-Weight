class_name CrumblePlatform
extends AnimatableBody2D
## Rotten scaffold plank. Gives way after carrying weight for a while
## (faster with a heavier load), then rebuilds itself later.

const HOLD_TIME := 1.3
const RESPAWN_TIME := 7.0

var size := Vector2(100, 14)
var _load_time := 0.0
var _fallen := false
var _fall_t := 0.0
var _respawn := 0.0
var _home := Vector2.ZERO
var _shape: CollisionShape2D
var _rng := RandomNumberGenerator.new()


func setup(center_x: float, top_y: float, w: float) -> CrumblePlatform:
	size = Vector2(w, 14)
	position = Vector2(center_x, top_y + 7.0)
	return self


func can_grapple() -> bool:
	return not _fallen


func _ready() -> void:
	material = FX.surface_material()
	_home = position
	sync_to_physics = true
	collision_layer = 1
	collision_mask = 0
	set_meta("grapple", true)
	_shape = CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = size
	_shape.shape = rs
	add_child(_shape)


func _physics_process(delta: float) -> void:
	if _fallen:
		_fall_t += delta
		_respawn -= delta
		if _respawn <= 0.0:
			_fallen = false
			_load_time = 0.0
			_shape.set_deferred("disabled", false)
			Sfx.play_at("clank_small", global_position, -10.0)
		queue_redraw()
		return
	var weight := 0.0
	var top := Rect2(_home.x - size.x * 0.5 - 4.0, _home.y - size.y * 0.5 - 16.0, size.x + 8.0, 14.0)
	for p in get_tree().get_nodes_in_group("player"):
		if top.has_point(p.global_position):
			weight += p.total_mass()
		elif p.hook_state == Player.Hook.ATTACHED and p.anchor_body == self and p.rope_taut:
			weight += p.total_mass() * 0.6
	for c in get_tree().get_nodes_in_group("crate"):
		if not c.carried and top.has_point(c.global_position):
			weight += c.load_mass
	if weight > 0.0:
		_load_time += delta * (weight / Player.BASE_MASS)
		if _load_time > 0.15 and fmod(_load_time, 0.35) < delta * 2.0:
			Sfx.play_at("clank_small", global_position, -16.0, 0.6)
		if _load_time > HOLD_TIME * 0.45 and _load_time - delta * (weight / Player.BASE_MASS) <= HOLD_TIME * 0.45:
			get_tree().call_group("inner_voice", "event", "crumble")
	else:
		_load_time = maxf(0.0, _load_time - delta * 0.5)
	if _load_time >= HOLD_TIME:
		_fallen = true
		_fall_t = 0.0
		_respawn = RESPAWN_TIME
		_shape.set_deferred("disabled", true)
		Sfx.play_at("crumble", global_position, 0.0)
		get_tree().call_group("fx", "dust_burst", global_position, Color(0.5, 0.42, 0.32), 24)
	queue_redraw()


func _draw() -> void:
	var off := Vector2.ZERO
	var rot := 0.0
	var alpha := 1.0
	if _fallen:
		if _respawn < 1.0:
			alpha = 1.0 - _respawn  # rebuilding
		else:
			off = Vector2(0, 0.5 * 900.0 * _fall_t * _fall_t)
			rot = _fall_t * 1.4
			alpha = clampf(1.5 - _fall_t, 0.0, 1.0)
			if alpha <= 0.0:
				return
	elif _load_time > 0.0:
		var k := _load_time / HOLD_TIME
		off = Vector2(_rng.randf_range(-1.5, 1.5) * k, _rng.randf_range(0.0, 1.5) * k)
	draw_set_transform(off, rot, Vector2.ONE)
	var r := Rect2(-size * 0.5, size)
	var planks := int(size.x / 22.0) + 1
	var pw := size.x / planks
	for i in planks:
		var pr := Rect2(r.position.x + i * pw, r.position.y + (1.0 if i % 2 else 0.0), pw - 1.5, size.y - 1.0)
		draw_rect(pr, Color(0.34, 0.27, 0.19, alpha))
		draw_line(pr.position + Vector2(2, 4), pr.position + Vector2(pw - 5, 5), Color(0.2, 0.15, 0.1, alpha), 1.0)
	draw_line(Vector2(r.position.x, r.position.y + 0.5), Vector2(r.end.x, r.position.y + 0.5), Color(0.55, 0.92, 1.0, 0.5 * alpha), 1.0)
	# crack marks to read as fragile
	draw_line(Vector2(-6, r.position.y), Vector2(-2, r.end.y), Color(0.08, 0.05, 0.03, alpha), 1.4)
	draw_line(Vector2(size.x * 0.25, r.position.y), Vector2(size.x * 0.2, r.end.y - 4), Color(0.08, 0.05, 0.03, alpha), 1.2)
	# support struts
	draw_line(Vector2(r.position.x + 6, r.end.y), Vector2(r.position.x + 14, r.end.y + 12), Color(0.3, 0.24, 0.17, alpha), 2.0)
	draw_line(Vector2(r.end.x - 6, r.end.y), Vector2(r.end.x - 14, r.end.y + 12), Color(0.3, 0.24, 0.17, alpha), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
