class_name Lamp
extends Node2D
## Caged work lamp or furnace glow. Purely visual light source (additive glow).

var color := Color(0.6, 0.85, 1.0)
var radius := 160.0
var flicker := 0.1
var fixture := true
var _glow: Sprite2D
var _light: PointLight2D
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func setup(pos: Vector2, c: Color, r: float, flick := 0.1, show_fixture := true) -> Lamp:
	position = pos
	color = c
	radius = r
	flicker = flick
	fixture = show_fixture
	return self


func _ready() -> void:
	_rng.seed = int(position.x * 3.0 + position.y)
	_t = _rng.randf() * 10.0
	_glow = FX.make_glow(Vector2.ZERO, Color(color.r, color.g, color.b, 0.3), radius * 0.8)
	add_child(_glow)
	_light = FX.make_light(color, radius * 1.7, 1.05)
	add_child(_light)
	z_index = 2


func _process(delta: float) -> void:
	_t += delta
	var f := 1.0 - flicker * (0.5 + 0.5 * sin(_t * 7.0 + sin(_t * 23.0)))
	if flicker > 0.2 and _rng.randf() < 0.01:
		f *= 0.3
	_glow.modulate.a = 0.3 * f
	_light.energy = 1.05 * f


func _draw() -> void:
	if not fixture:
		return
	draw_line(Vector2(0, -12), Vector2(0, -4), Color(0.15, 0.15, 0.15), 2.0)
	draw_circle(Vector2.ZERO, 5.0, Color(color.r, color.g, color.b, 0.95))
	draw_arc(Vector2.ZERO, 6.5, 0, TAU, 10, Color(0.12, 0.12, 0.12), 1.5)
	draw_line(Vector2(-6, 0), Vector2(6, 0), Color(0.12, 0.12, 0.12), 1.2)
	draw_line(Vector2(0, -6), Vector2(0, 6), Color(0.12, 0.12, 0.12), 1.2)
