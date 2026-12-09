class_name FX
extends Node2D
## World-space effects manager: glows, one-shot particle bursts.
## Lives in group "fx" so any object can call_group("fx", ...).

static var _glow_tex: Texture2D
var _add_mat: CanvasItemMaterial


static func glow_texture() -> Texture2D:
	if _glow_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.35))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 128
		t.height = 128
		_glow_tex = t
	return _glow_tex


static var _surface_mat: ShaderMaterial
static var _light_tex: Texture2D


## Shared material giving every machine surface world-space grime and rust detail.
static func surface_material() -> ShaderMaterial:
	if _surface_mat == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.012
		n.fractal_octaves = 4
		var tex := NoiseTexture2D.new()
		tex.width = 256
		tex.height = 256
		tex.seamless = true
		tex.noise = n
		_surface_mat = ShaderMaterial.new()
		_surface_mat.shader = load("res://scripts/fx/surface.gdshader")
		_surface_mat.set_shader_parameter("noise_tex", tex)
	return _surface_mat


## Soft falloff texture for PointLight2D (smoother than the glow sprite).
static func light_texture() -> Texture2D:
	if _light_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(0, 0, 0, 1))
		g.add_point(0.25, Color(0.7, 0.7, 0.7, 1))
		g.add_point(0.6, Color(0.18, 0.18, 0.18, 1))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 256
		t.height = 256
		_light_tex = t
	return _light_tex


static var _dot_tex: Texture2D


## Soft round particle sprite (replaces default square particles).
static func dot_texture() -> Texture2D:
	if _dot_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.8))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 8
		t.height = 8
		_dot_tex = t
	return _dot_tex


## Gives a CPUParticles2D round soft particles at roughly the same on-screen size.
static func soften(p: CPUParticles2D) -> void:
	p.texture = dot_texture()
	p.scale_amount_min *= 0.3
	p.scale_amount_max *= 0.3


static func make_light(color: Color, radius: float, energy: float) -> PointLight2D:
	var l := PointLight2D.new()
	l.texture = light_texture()
	l.texture_scale = radius * 2.0 / 256.0
	l.color = color
	l.energy = energy
	l.blend_mode = Light2D.BLEND_MODE_ADD
	return l


static func make_glow(pos: Vector2, color: Color, radius: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = glow_texture()
	s.position = pos
	s.modulate = color
	s.scale = Vector2.ONE * (radius * 2.0 / 128.0)
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	s.material = m
	s.z_index = 8
	return s


func _ready() -> void:
	add_to_group("fx")
	z_index = 9


func sparks(pos: Vector2, normal: Vector2, color := Color(1.0, 0.8, 0.4), count := 14) -> void:
	var p := _burst(pos, count, 0.45)
	p.direction = normal if normal.length() > 0.1 else Vector2.UP
	p.spread = 55.0
	p.gravity = Vector2(0, 900)
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 320.0
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.0
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 0.9, 1))
	g.set_color(1, Color(color.r, color.g * 0.6, color.b * 0.3, 0))
	p.color_ramp = g
	soften(p)
	add_child(p)
	p.emitting = true
	var glow := make_glow(pos, Color(color.r, color.g, color.b, 0.6), 22.0)
	add_child(glow)
	var tw := create_tween()
	tw.tween_property(glow, "modulate:a", 0.0, 0.25)
	tw.tween_callback(glow.queue_free)


func dust_burst(pos: Vector2, color: Color, count := 16, normal := Vector2.UP) -> void:
	var p := _burst(pos, count, 0.9)
	p.direction = normal
	p.spread = 80.0
	p.gravity = Vector2(0, 120)
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 140.0
	p.damping_min = 60.0
	p.damping_max = 120.0
	p.scale_amount_min = 2.0
	p.scale_amount_max = 5.0
	var g := Gradient.new()
	g.set_color(0, Color(color.r, color.g, color.b, 0.6))
	g.set_color(1, Color(color.r, color.g, color.b, 0.0))
	p.color_ramp = g
	soften(p)
	add_child(p)
	p.emitting = true


func _burst(pos: Vector2, count: int, life: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.position = pos
	p.amount = maxi(1, count)
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = false
	p.finished.connect(p.queue_free)
	return p
