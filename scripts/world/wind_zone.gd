class_name WindZone
extends Node2D
## Gusting crosswind in the upper shaft. Visible as streaks so you can read and time it.

var rect := Rect2()
var strength := 1100.0
var _t := 0.0
var gust := 0.0
var _streaks: Array = []
var _rng := RandomNumberGenerator.new()


func setup(r: Rect2, s: float) -> WindZone:
	rect = r
	strength = s
	return self


func _ready() -> void:
	add_to_group("wind_zone")
	z_index = 7
	_rng.seed = int(rect.position.y)
	for i in 40:
		_streaks.append(Vector3(_rng.randf_range(rect.position.x, rect.end.x),
			_rng.randf_range(rect.position.y, rect.end.y), _rng.randf_range(0.5, 1.0)))


func _physics_process(delta: float) -> void:
	_t += delta
	# two overlapping slow waves -> readable, learnable gust rhythm
	gust = sin(_t * 0.55) * 0.75 + sin(_t * 1.37 + 1.3) * 0.25
	var f := Vector2(strength * gust, 0)
	for p in get_tree().get_nodes_in_group("player"):
		if rect.has_point(p.global_position):
			p.add_external_force(f)
	for c in get_tree().get_nodes_in_group("crate"):
		if not c.carried and rect.has_point(c.global_position):
			c.apply_central_force(f * 0.5)
	for i in _streaks.size():
		var s: Vector3 = _streaks[i]
		s.x += gust * 520.0 * s.z * delta
		if s.x > rect.end.x:
			s.x = rect.position.x
		elif s.x < rect.position.x:
			s.x = rect.end.x
		_streaks[i] = s
	queue_redraw()


func _draw() -> void:
	var a := absf(gust)
	if a < 0.08:
		return
	for s: Vector3 in _streaks:
		var streak := 30.0 + 60.0 * a * s.z
		draw_line(Vector2(s.x, s.y), Vector2(s.x - signf(gust) * streak, s.y), Color(0.75, 0.82, 0.95, 0.10 * a * s.z), 1.0)
