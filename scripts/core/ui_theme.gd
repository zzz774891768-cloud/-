class_name UITheme
extends RefCounted

const BG_DARK := Color(0.04, 0.06, 0.09, 1.0)
const SURFACE := Color(0.08, 0.11, 0.16, 0.90)
const SURFACE_ALT := Color(0.11, 0.15, 0.22, 0.94)
const GLASS := Color(0.06, 0.08, 0.12, 0.72)
const GOLD := Color(0.96, 0.75, 0.22, 1.0)
const GOLD_DARK := Color(0.76, 0.56, 0.12, 1.0)
const EMERALD := Color(0.14, 0.62, 0.36, 1.0)
const CRIMSON := Color(0.84, 0.22, 0.20, 1.0)
const BLUE := Color(0.20, 0.52, 0.88, 1.0)
const ORANGE := Color(0.88, 0.44, 0.14, 1.0)
const SLATE := Color(0.18, 0.23, 0.31, 0.92)
const TEXT_MAIN := Color(0.96, 0.97, 0.99, 1.0)
const TEXT_MUTED := Color(0.68, 0.74, 0.84, 1.0)

static func build_theme() -> Theme:
	var t := Theme.new()
	t.set_stylebox("normal", "Button", make_button_style(SLATE))
	t.set_stylebox("hover", "Button", make_button_style(SLATE.lightened(0.12), GOLD))
	t.set_stylebox("pressed", "Button", make_button_style(SLATE.darkened(0.2), GOLD))
	t.set_stylebox("panel", "PanelContainer", make_panel_style())
	t.set_color("font_color", "Button", TEXT_MAIN)
	t.set_color("font_color", "Label", TEXT_MAIN)
	return t

static func make_panel_style(bg: Color = SURFACE, border: Color = Color(0.96, 0.75, 0.22, 0.25), radius: int = 16, border_w: int = 1, pad_h: int = 16, pad_v: int = 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	return s

static func make_button_style(bg: Color, border: Color = Color(1, 1, 1, 0.18), radius: int = 12, border_w: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s

static func style_button(b: Button, bg: Color, border: Color = Color(1, 1, 1, 0.18), radius: int = 12, border_w: int = 1) -> void:
	var n := make_button_style(bg, border, radius, border_w)
	var h := make_button_style(bg.lightened(0.10), border.lightened(0.18), radius, border_w)
	var p := make_button_style(bg.darkened(0.18), GOLD, radius, maxi(1, border_w))
	var d := make_button_style(Color(0.15, 0.17, 0.20, 0.5), Color(1, 1, 1, 0.08), radius, 1)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", p)
	b.add_theme_stylebox_override("disabled", d)
	b.add_theme_color_override("font_color", TEXT_MAIN)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color(1.0, 0.94, 0.72))

static func make_round_touch_button(txt: String, bg: Color, size_px: float, font_sz: int = 16) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(size_px, size_px)
	b.size = Vector2(size_px, size_px)
	b.add_theme_font_size_override("font_size", font_sz)
	var r := int(size_px * 0.5)
	style_button(b, bg, Color(1, 1, 1, 0.34), r, 2)
	return b

static func make_bar(bg_col: Color, fill_col: Color, height_px: float = 10.0) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, height_px)
	var bg := StyleBoxFlat.new()
	bg.bg_color = bg_col
	bg.set_corner_radius_all(int(height_px * 0.5))
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.set_corner_radius_all(int(height_px * 0.5))
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	return pb

static var _bar_styles: Dictionary = {}

static func set_bar_color(pb: ProgressBar, fill_col: Color) -> void:
	if not _bar_styles.has(fill_col):
		var made := StyleBoxFlat.new()
		made.bg_color = fill_col
		made.set_corner_radius_all(5)
		_bar_styles[fill_col] = made
	var fg: StyleBoxFlat = _bar_styles[fill_col]
	if pb.has_theme_stylebox_override("fill") and pb.get_theme_stylebox("fill") == fg:
		return
	pb.add_theme_stylebox_override("fill", fg)

static func make_label(txt: String, sz: int, col: Color = TEXT_MAIN, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	return l
