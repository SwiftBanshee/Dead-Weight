class_name Zones
## Section definitions for THE HOLLOW: vertical extents and atmosphere palettes.
## World y grows downward; heights are reported as -y / PX_PER_M.

const PX_PER_M := 16.0
const SUMMIT_Y := -23000.0   # the roof: standing on it means you got out

const LIST := [
	{
		"name": "THE SCRAPYARD", "sub": "where the machine sheds its skin",
		"bottom": 400.0, "top": -2400.0,
		"sky_top": Color(0.07, 0.085, 0.12), "sky_bottom": Color(0.16, 0.13, 0.12),
		"fog": Color(0.30, 0.30, 0.33), "accent": Color(0.55, 0.75, 1.0), "ember": 0.0, "dust": 1.0,
	},
	{
		"name": "THE FURNACE", "sub": "it never stopped burning",
		"bottom": -2400.0, "top": -5000.0,
		"sky_top": Color(0.16, 0.05, 0.03), "sky_bottom": Color(0.42, 0.13, 0.04),
		"fog": Color(0.62, 0.26, 0.08), "accent": Color(1.0, 0.5, 0.15), "ember": 1.0, "dust": 0.2,
	},
	{
		"name": "THE ENGINE ROOM", "sub": "every part still turning",
		"bottom": -5000.0, "top": -7800.0,
		"sky_top": Color(0.04, 0.07, 0.09), "sky_bottom": Color(0.1, 0.14, 0.14),
		"fog": Color(0.2, 0.28, 0.28), "accent": Color(1.0, 0.72, 0.3), "ember": 0.15, "dust": 0.6,
	},
	{
		"name": "THE SHAFT", "sub": "do not look down",
		"bottom": -7800.0, "top": -10800.0,
		"sky_top": Color(0.015, 0.02, 0.045), "sky_bottom": Color(0.05, 0.07, 0.12),
		"fog": Color(0.12, 0.16, 0.25), "accent": Color(0.5, 0.7, 1.0), "ember": 0.0, "dust": 0.8,
	},
	{
		"name": "THE CORE", "sub": "the heart is higher than you thought",
		"bottom": -10800.0, "top": -13800.0,
		"sky_top": Color(0.05, 0.02, 0.07), "sky_bottom": Color(0.26, 0.09, 0.06),
		"fog": Color(0.45, 0.16, 0.12), "accent": Color(1.0, 0.65, 0.35), "ember": 0.7, "dust": 0.2,
	},
	{
		"name": "THE GOVERNOR", "sub": "it decides how fast everything turns",
		"bottom": -13800.0, "top": -16800.0,
		"sky_top": Color(0.03, 0.05, 0.03), "sky_bottom": Color(0.14, 0.16, 0.07),
		"fog": Color(0.3, 0.34, 0.16), "accent": Color(0.85, 1.0, 0.45), "ember": 0.25, "dust": 0.7,
	},
	{
		"name": "THE CROWN", "sub": "nothing above it but the dark",
		"bottom": -16800.0, "top": -20000.0,
		"sky_top": Color(0.02, 0.02, 0.05), "sky_bottom": Color(0.12, 0.1, 0.18),
		"fog": Color(0.3, 0.28, 0.42), "accent": Color(0.8, 0.7, 1.0), "ember": 0.0, "dust": 1.0,
	},
	{
		"name": "THE RAFTERS", "sub": "condemned",
		"bottom": -20000.0, "top": -23000.0,
		"sky_top": Color(0.03, 0.025, 0.02), "sky_bottom": Color(0.13, 0.1, 0.07),
		"fog": Color(0.3, 0.25, 0.18), "accent": Color(0.95, 0.75, 0.5), "ember": 0.0, "dust": 1.0,
	},
	{
		"name": "OUTSIDE", "sub": "first light",
		"bottom": -23000.0, "top": -27000.0,
		"sky_top": Color(0.16, 0.22, 0.42), "sky_bottom": Color(0.95, 0.58, 0.36),
		"fog": Color(0.75, 0.55, 0.45), "accent": Color(1.0, 0.75, 0.5), "ember": 0.0, "dust": 0.1,
	},
]


static func index_at(y: float) -> int:
	for i in LIST.size():
		if y > LIST[i].top:
			return i
	return LIST.size() - 1


## Smoothly blended palette value at world height y.
static func blend(y: float, key: String) -> Variant:
	var i := index_at(y)
	var z: Dictionary = LIST[i]
	var edge := 350.0
	var top_y: float = z.top
	if i < LIST.size() - 1 and y - top_y < edge:
		var k := 0.5 - 0.5 * (y - top_y) / edge
		var a = z[key]
		var b = LIST[i + 1][key]
		if a is Color:
			return (a as Color).lerp(b, k)
		return lerpf(a, b, k)
	var bottom_y: float = z.bottom
	if i > 0 and bottom_y - y < edge:
		var k2 := 0.5 - 0.5 * (bottom_y - y) / edge
		var a2 = z[key]
		var b2 = LIST[i - 1][key]
		if a2 is Color:
			return (a2 as Color).lerp(b2, k2)
		return lerpf(a2, b2, k2)
	return z[key]


static func height_m(y: float) -> float:
	return maxf(0.0, -y / PX_PER_M)
