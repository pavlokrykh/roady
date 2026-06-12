class_name Palette
## Central color palette + cached flat materials, so the whole game shares
## one cohesive warm-desert look and materials are never duplicated.

const SAND := Color(0.83, 0.69, 0.47)
const SAND_DARK := Color(0.72, 0.57, 0.38)
const ASPHALT := Color(0.18, 0.17, 0.18)
const ASPHALT_LINE := Color(0.85, 0.8, 0.6)
const RUST := Color(0.45, 0.25, 0.15)
const METAL_DARK := Color(0.22, 0.23, 0.25)
const METAL_GREY := Color(0.55, 0.56, 0.58)
const TIRE := Color(0.12, 0.12, 0.13)
const GLASS := Color(0.55, 0.75, 0.8, 0.45)
const WOOD := Color(0.5, 0.36, 0.22)
const WOOD_DARK := Color(0.36, 0.25, 0.15)
const CACTUS := Color(0.3, 0.5, 0.25)
const BRUSH := Color(0.55, 0.5, 0.3)
const CONCRETE := Color(0.62, 0.6, 0.55)
const BRICK := Color(0.55, 0.32, 0.24)
const ROOF := Color(0.4, 0.32, 0.28)

const CAR_COLORS: Array[Color] = [
	Color(0.65, 0.2, 0.15),   # faded red
	Color(0.25, 0.4, 0.55),   # steel blue
	Color(0.75, 0.65, 0.3),   # mustard
	Color(0.35, 0.45, 0.3),   # army green
	Color(0.8, 0.78, 0.7),    # cream
	Color(0.5, 0.3, 0.45),    # plum
	Color(0.85, 0.45, 0.15),  # orange
	Color(0.4, 0.4, 0.42),    # primer grey
]

static var _mats: Dictionary = {}


static func mat(color: Color, metallic := 0.0, roughness := 0.9) -> StandardMaterial3D:
	var key := "%s_%.2f_%.2f" % [color.to_html(), metallic, roughness]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.metallic = metallic
		m.roughness = roughness
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mats[key] = m
	return _mats[key]


static func glow_mat(color: Color, energy := 1.6) -> StandardMaterial3D:
	var key := "glow_%s_%.1f" % [color.to_html(), energy]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.emission_enabled = true
		m.emission = Color(color.r, color.g, color.b)
		m.emission_energy_multiplier = energy
		_mats[key] = m
	return _mats[key]
