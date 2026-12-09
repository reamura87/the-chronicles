class_name UIStyle
extends RefCounted
# Helper gaya UI bersama untuk MainMenu & LoadingScreen (tema purba: cokelat tanah, emas, bara).

const GOLD: Color = Color("#fbbf24")
const AMBER: Color = Color("#d97706")
const EMBER: Color = Color("#f97316")
const CREAM: Color = Color("#fef3c7")
const MUTED: Color = Color("#b8a58c")
const DIM: Color = Color("#7c6a55")
const MOSS: Color = Color("#a3e635")
const SKY: Color = Color("#38bdf8")
const EDGE: Color = Color("#6b4a2a")


static func box(bg: Color, border: Color = Color(0, 0, 0, 0), border_w: int = 0, radius: int = 8,
		pad_x: float = -1.0, pad_y: float = -1.0, shadow: int = 0,
		shadow_col: Color = Color(0, 0, 0, 0.4)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	if pad_x >= 0.0:
		sb.content_margin_left = pad_x
		sb.content_margin_right = pad_x
	if pad_y >= 0.0:
		sb.content_margin_top = pad_y
		sb.content_margin_bottom = pad_y
	if shadow > 0:
		sb.shadow_size = shadow
		sb.shadow_color = shadow_col
		sb.shadow_offset = Vector2(0, 3)
	return sb


static func panel(accent: Color = EDGE, alpha: float = 0.86, pad_x: float = 18.0, pad_y: float = 16.0) -> StyleBoxFlat:
	return box(Color(0.09, 0.065, 0.045, alpha), accent, 2, 14, pad_x, pad_y, 18, Color(0, 0, 0, 0.55))


static func make_label(text: String, font_size: int = 14, color: Color = CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


static func divider(color: Color = Color(0.42, 0.29, 0.16, 0.75)) -> HSeparator:
	var s := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = color
	line.thickness = 1
	s.add_theme_stylebox_override("separator", line)
	return s


static func section_header(title: String, subtitle: String = "", title_size: int = 16) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	var t := make_label(title, title_size, GOLD)
	t.clip_text = true
	v.add_child(t)
	if subtitle != "":
		var sub := make_label(subtitle, 11, MUTED)
		sub.clip_text = true
		v.add_child(sub)
	v.add_child(divider())
	return v


static func pill(text: String, color: Color, font_size: int = 12) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel",
		box(Color(color.r, color.g, color.b, 0.16), Color(color.r, color.g, color.b, 0.65), 1, 14, 10.0, 3.0))
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color.lightened(0.25))
	p.add_child(l)
	return p


static func style_button(btn: Button, kind: String = "secondary", font_size: int = 14, compact: bool = false) -> void:
	var px: float = 8.0 if compact else 14.0
	var py: float = 4.0 if compact else 8.0
	var bg: Color = Color("#2b2018")
	var edge: Color = EDGE
	var txt: Color = CREAM
	var bg_h: Color = Color("#3d2c1d")
	var edge_h: Color = GOLD
	var bg_p: Color = Color("#1d140e")
	var glow: int = 0
	match kind:
		"primary":
			bg = Color("#d97706"); edge = Color("#fbbf24"); txt = Color("#1c1008")
			bg_h = Color("#f59e0b"); edge_h = Color("#fde68a"); bg_p = Color("#b45309")
			glow = 14
		"danger":
			bg = Color("#3b1414"); edge = Color("#7f1d1d"); txt = Color("#fca5a5")
			bg_h = Color("#7f1d1d"); edge_h = Color("#f87171"); bg_p = Color("#5f1111")
		"tab":
			bg = Color(0, 0, 0, 0); edge = Color(0, 0, 0, 0); txt = MUTED
			bg_h = Color("#2b2018"); edge_h = EDGE; bg_p = Color("#1d140e")
		"tab_active":
			bg = Color("#47300f"); edge = GOLD; txt = GOLD
			bg_h = Color("#53380f"); edge_h = Color("#fde68a"); bg_p = Color("#3a280c")
	btn.add_theme_stylebox_override("normal", box(bg, edge, 2, 9, px, py, glow, Color(0.98, 0.45, 0.05, 0.35)))
	btn.add_theme_stylebox_override("hover", box(bg_h, edge_h, 2, 9, px, py, glow, Color(0.98, 0.55, 0.1, 0.5)))
	btn.add_theme_stylebox_override("pressed", box(bg_p, edge_h, 2, 9, px, py))
	btn.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), GOLD, 2, 9))
	btn.add_theme_stylebox_override("disabled", box(Color(0.12, 0.1, 0.08, 0.6), Color(0.25, 0.2, 0.15), 1, 9, px, py))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(c, txt)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_attach_hover(btn)


static func _attach_hover(btn: Button) -> void:
	if btn.has_meta("ui_hover"):
		return
	btn.set_meta("ui_hover", true)
	btn.resized.connect(func() -> void: btn.pivot_offset = btn.size * 0.5)
	btn.mouse_entered.connect(func() -> void:
		if btn.disabled:
			return
		var tw := btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(1.04, 1.04), 0.10).set_trans(Tween.TRANS_SINE)
	)
	btn.mouse_exited.connect(func() -> void:
		var tw := btn.create_tween()
		tw.tween_property(btn, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_SINE)
	)


static func style_line_edit(le: LineEdit, font_size: int = 14) -> void:
	le.add_theme_stylebox_override("normal", box(Color("#1a120c"), Color("#5a3f26"), 2, 8, 10.0, 6.0))
	le.add_theme_stylebox_override("focus", box(Color("#241810"), GOLD, 2, 8, 10.0, 6.0))
	le.add_theme_stylebox_override("read_only", box(Color("#15100b"), Color("#3a2b1d"), 2, 8, 10.0, 6.0))
	le.add_theme_color_override("font_color", CREAM)
	le.add_theme_color_override("font_placeholder_color", DIM)
	le.add_theme_color_override("caret_color", GOLD)
	le.add_theme_color_override("selection_color", Color(0.85, 0.47, 0.02, 0.5))
	le.add_theme_font_size_override("font_size", font_size)
