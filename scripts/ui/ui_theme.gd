class_name UiTheme
extends RefCounted

## Crisp CJK SystemFont Theme, parchment/charcoal styles, and custom sharp dark arrow cursor.

static var _cached_theme: Theme = null
static var _cached_font: SystemFont = null


static func get_cjk_font() -> SystemFont:
	if _cached_font != null:
		return _cached_font
	var f := SystemFont.new()
	f.font_names = PackedStringArray([
		"Microsoft YaHei UI",
		"Microsoft YaHei",
		"PingFang SC",
		"Hiragino Sans GB",
		"Noto Sans CJK SC",
		"Noto Sans Mono CJK SC",
		"Noto Serif CJK SC",
		"WenQuanYi Micro Hei",
		"Source Han Sans CN",
		"Heiti SC",
		"SimHei",
		"sans-serif"
	])
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	_cached_font = f
	return _cached_font


static func get_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme
	var t := Theme.new()
	var font := get_cjk_font()
	t.default_font = font
	t.default_font_size = 14
	t.set_color("font_color", "Label", Color("#f5f0e1"))
	t.set_color("font_color", "Button", Color("#f8f3e6"))
	t.set_stylebox("normal", "Button", make_box(Color(0.24, 0.21, 0.17, 0.92), Color(0.68, 0.58, 0.42, 0.85), 6, 1, 8, 5))
	t.set_stylebox("hover", "Button", make_box(Color(0.32, 0.28, 0.22, 0.96), Color(0.95, 0.84, 0.52, 0.95), 6, 1, 8, 5))
	t.set_stylebox("pressed", "Button", make_box(Color(0.18, 0.16, 0.13, 0.96), Color(0.95, 0.84, 0.52, 1.0), 6, 1, 8, 5))
	t.set_stylebox("disabled", "Button", make_box(Color(0.16, 0.16, 0.16, 0.65), Color(0.4, 0.4, 0.4, 0.5), 6, 1, 8, 5))
	_cached_theme = t
	return _cached_theme


static func make_box(
	bg: Color,
	border: Color,
	radius: int = 8,
	border_w: int = 2,
	pad_x: int = 10,
	pad_y: int = 8
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.shadow_color = Color(0.05, 0.06, 0.05, 0.28)
	sb.shadow_size = 4
	return sb


static func make_parchment_card(pad_x: int = 12, pad_y: int = 10) -> StyleBoxFlat:
	return make_box(
		Color(0.94, 0.89, 0.76, 0.88),
		Color(0.62, 0.51, 0.34, 0.9),
		10,
		2,
		pad_x,
		pad_y
	)


static func make_dark_frosted_card(pad_x: int = 12, pad_y: int = 8) -> StyleBoxFlat:
	return make_box(
		Color(0.11, 0.13, 0.15, 0.82),
		Color(0.84, 0.76, 0.58, 0.45),
		8,
		1,
		pad_x,
		pad_y
	)


static func create_arrow_cursor() -> ImageTexture:
	# Crisp dark sharp arrow cursor with pale outline matching GDD Section 3.1
	var s := 24
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var outline := Color("#f5f0dc")
	var fill := Color("#1d262b")
	var accent := Color("#c5e66a")

	for y in range(1, 20):
		var max_x := mini(y + 1, 15 - int(maxf(0.0, float(y - 12)) * 1.4))
		for x in range(1, max_x + 1):
			var is_edge := (x == 1 or x == max_x or y == 1 or y >= 18)
			img.set_pixel(x, y, outline if is_edge else fill)
	img.set_pixel(2, 2, accent)
	img.set_pixel(3, 4, accent)
	img.set_pixel(4, 6, accent)
	return ImageTexture.create_from_image(img)
