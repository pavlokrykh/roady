extends RefCounted
## Shared retro-terminal styling for the HUD and menus.
## Everything is flat StyleBoxFlat work (no textures): chunky borders,
## warm amber-on-dark, big readable text at 1440x810.

const INK := Color(0.93, 0.87, 0.72)            # main text
const INK_DIM := Color(0.62, 0.57, 0.46)        # secondary text
const AMBER := Color(1.0, 0.72, 0.25)           # highlights / gauges
const GREEN := Color(0.45, 0.88, 0.45)          # good states
const RED := Color(0.95, 0.3, 0.2)              # warnings
const BLUE := Color(0.38, 0.68, 0.95)
const BG := Color(0.07, 0.06, 0.05, 0.78)       # translucent panel
const BG_SOLID := Color(0.09, 0.08, 0.06, 0.96) # menu panel
const EDGE := Color(0.55, 0.45, 0.28, 0.9)      # panel border
const EDGE_BRIGHT := Color(1.0, 0.72, 0.25, 0.95)

static var _mono_font: Font = null


static func panel(bg := BG, edge := EDGE, border := 2, corner := 3, pad := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(border)
	sb.set_corner_radius_all(corner)
	sb.set_content_margin_all(pad)
	return sb


static func label(txt: String, size: int, color := INK, outline := true) -> Label:
	var l := Label.new()
	l.text = txt
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline:
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("outline_size", maxi(2, size / 8))
	return l


static func button(txt: String, size := 22) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(280, 46)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_focus_color", AMBER)
	b.add_theme_color_override("font_hover_color", Color(0.1, 0.08, 0.05))
	b.add_theme_color_override("font_pressed_color", Color(0.1, 0.08, 0.05))
	b.add_theme_color_override("font_hover_pressed_color", Color(0.1, 0.08, 0.05))
	b.add_theme_stylebox_override("normal", panel(Color(0.13, 0.11, 0.08, 0.92), EDGE, 2, 3, 8))
	b.add_theme_stylebox_override("hover", panel(Color(1.0, 0.72, 0.25, 0.92), EDGE_BRIGHT, 2, 3, 8))
	b.add_theme_stylebox_override("pressed", panel(Color(0.85, 0.55, 0.15, 0.95), EDGE_BRIGHT, 2, 3, 8))
	b.add_theme_stylebox_override("focus", panel(Color(0, 0, 0, 0), EDGE_BRIGHT, 2, 3, 8))
	return b


## Monospace-ish font for the inspect panel / controls table.
## SystemFont silently falls back to the default font if nothing matches.
static func mono() -> Font:
	if _mono_font == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Menlo", "Consolas", "DejaVu Sans Mono", "Courier New", "monospace"])
		_mono_font = f
	return _mono_font


## 12345 -> "12 345"
static func group_int(n: int) -> String:
	var neg := n < 0
	var s := str(absi(n))
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = " " + out
	return ("-" + out) if neg else out
