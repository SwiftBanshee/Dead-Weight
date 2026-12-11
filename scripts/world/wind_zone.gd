class_name WindZone
extends Node2D
## Gusting crosswind. Its rhythm is slow and regular so it can be read and timed.
## Drawn as streaks and grit swirling around the worker so a push is never a surprise.

const WINDOW := Vector2(1700, 1100)   # streaks live in a box that follows the worker

var rect := Rect2()
var strength := 1100.0
var _t := 0.0
var gust := 0.0
var _streaks: Array = []   # Vector3(x offset, y offset, depth)
var _grit: Array = []
var _center := Vector2.ZERO
var _rng := RandomNumberGenerator.new()


func setup(r: Rect2, s: float) -> WindZone:
	rect = r
	strength = s
	return self


func _ready() -> void:
	add_to_group("wind_zone")
	z_index = 7
	_rng.seed = int(rect.position.y)
	for i in 110:
		_streaks.append(Vector3(_rng.randf_range(0.0, WINDOW.x), _rng.randf_range(0.0, WINDOW.y), _rng.randf_range(0.4, 1.0)))
	for i in 60:
		_grit.append(Vector3(_rng.randf_range(0.0, WINDOW.x), _rng.randf_range(0.0, WINDOW.y), _rng.randf_range(0.0, TAU)))


func _physics_process(delta: float) -> void:
	_t += delta
	# two overlapping slow waves -> readable, learnable gust rhythm
	gust = sin(_t * 0.55) * 0.75 + sin(_t * 1.37 + 1.3) * 0.25
	var f := Vector2(strength * gust, 0)
	for p in get_tree().get_nodes_in_group("player"):
		_center = p.global_position
		if rect.has_point(p.global_position):
			p.add_external_force(f)
	for c in get_tree().get_nodes_in_group("crate"):
		if not c.carried and rect.has_point(c.global_position):
			c.apply_central_force(f * 0.5)
	for i in _streaks.size():
		var s: Vector3 = _streaks[i]
		s.x = fposmod(s.x + gust * 900.0 * s.z * delta, WINDOW.x)
		_streaks[i] = s
	for i in _grit.size():
		var g: Vector3 = _grit[i]
		g.x = fposmod(g.x + gust * 650.0 * delta, WINDOW.x)
		g.y = fposmod(g.y + sin(_t * 2.0 + g.z) * 30.0 * delta, WINDOW.y)
		_grit[i] = g
	queue_redraw()


func _draw() -> void:
	var a := absf(gust)
	if a < 0.06:
		return
	var origin := _center - WINDOW * 0.5
	# keep the box aligned to its own grid so streaks don't slide when the worker moves
	var snapped_o := Vector2(floorf(origin.x / WINDOW.x) * WINDOW.x, floorf(origin.y / WINDOW.y) * WINDOW.y)
	var dirx := signf(gust)
	for s: Vector3 in _streaks:
		for ox in [0.0, WINDOW.x]:
			for oy in [0.0, WINDOW.y]:
				var p := snapped_o + Vector2(s.x + ox, s.y + oy)
				if not rect.has_point(p) or p.distance_to(_center) > 900.0:
					continue
				var streak := 50.0 + 140.0 * a * s.z
				draw_line(p, p - Vector2(dirx * streak, 0), Color(0.82, 0.88, 1.0, 0.32 * a * s.z), 1.6, true)
	for g: Vector3 in _grit:
		for ox in [0.0, WINDOW.x]:
			for oy in [0.0, WINDOW.y]:
				var q := snapped_o + Vector2(g.x + ox, g.y + oy)
				if not rect.has_point(q) or q.distance_to(_center) > 900.0:
					continue
				draw_line(q, q - Vector2(dirx * 8.0 * a, 0), Color(0.75, 0.7, 0.62, 0.55 * a), 2.2, true)