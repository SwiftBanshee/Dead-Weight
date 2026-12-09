class_name UITheme
## Shared fonts and theme for the minimal industrial UI.

static var _font: Font
static var _theme: Theme


static func font() -> Font:
	if _font == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Bahnschrift", "DIN Alternate", "Arial Narrow", "Segoe UI", "Sans-Serif"])
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_font = f
	return _font


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 20
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.06, 0.06, 0.07, 0.6)
	normal.border_color = Color(0.45, 0.42, 0.38, 0.5)
	normal.set_border_width_all(1)
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.2, 0.11, 0.05, 0.85)
	hover.border_color = Color(1.0, 0.55, 0.2, 0.9)
	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.35, 0.16, 0.05, 0.9)
	var focus := hover.duplicate() as StyleBoxFlat
	focus.bg_color = Color(0, 0, 0, 0)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb: StyleBoxFlat = normal
		match st:
			"hover": sb = hover
			"pressed": sb = pressed
			"focus": sb = focus
		t.set_stylebox(st, "Button", sb)
	t.set_color("font_color", "Button", Color(0.85, 0.82, 0.76))
	t.set_color("font_hover_color", "Button", Color(1.0, 0.8, 0.55))
	t.set_color("font_pressed_color", "Button", Color(1.0, 0.9, 0.7))
	t.set_color("font_focus_color", "Button", Color(1.0, 0.8, 0.55))
	t.set_color("font_disabled_color", "Button", Color(0.4, 0.4, 0.4))
	t.set_font_size("font_size", "Button", 22)
	t.set_color("font_color", "Label", Color(0.82, 0.8, 0.75))
	var slider_bg := StyleBoxFlat.new()
	slider_bg.bg_color = Color(0.2, 0.2, 0.22)
	slider_bg.content_margin_top = 3
	slider_bg.content_margin_bottom = 3
	var slider_fill := StyleBoxFlat.new()
	slider_fill.bg_color = Color(0.95, 0.5, 0.15)
	slider_fill.content_margin_top = 3
	slider_fill.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", slider_bg)
	t.set_stylebox("grabber_area", "HSlider", slider_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", slider_fill)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.03, 0.03, 0.04, 0.88)
	panel.border_color = Color(0.4, 0.3, 0.2, 0.6)
	panel.set_border_width_all(1)
	panel.set_content_margin_all(28)
	t.set_stylebox("panel", "PanelContainer", panel)
	_theme = t
	return t
