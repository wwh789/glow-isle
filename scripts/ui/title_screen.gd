class_name TitleScreen
extends Control

## Cozy Ghibli-style title overlay shown over the live sunlit meadow panorama.
## Provides Continue / New Game (with inline overwrite confirmation) and a compact
## Graphics & Audio settings entry, fully responsive across 1280x720 and 640x360.

signal continue_requested
signal new_game_requested
signal settings_requested

var _card: PanelContainer
var _summary_lbl: Label
var _continue_btn: Button
var _new_btn: Button
var _confirm_new: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiTheme.get_theme()
	get_viewport().size_changed.connect(_sync_card_layout)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.08, 0.14, 0.12, 0.34)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(360, 260)
	_card.clip_contents = true
	_card.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.96, 0.92, 0.82, 0.95), Color("#7a623f"), 16, 3, 24, 16))
	center.add_child(_card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 8)
	_card.add_child(vb)

	var title := Label.new()
	title.text = "伊尔薇亚"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color("#3b2814"))
	vb.add_child(title)

	var subtitle := Label.new()
	subtitle.name = "SubtitleLabel"
	subtitle.text = "吉卜力小镇 · 养宠 · 种田 · 治愈漫游   v0.6.1"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.custom_minimum_size = Vector2(240, 0)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color("#5e4b30"))
	vb.add_child(subtitle)

	var sep := HSeparator.new()
	vb.add_child(sep)

	_summary_lbl = Label.new()
	_summary_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_lbl.custom_minimum_size = Vector2(240, 0)
	_summary_lbl.add_theme_font_size_override("font_size", 12)
	_summary_lbl.add_theme_color_override("font_color", Color("#426136"))
	vb.add_child(_summary_lbl)

	_continue_btn = Button.new()
	_continue_btn.text = "继续游戏"
	_continue_btn.custom_minimum_size = Vector2(220, 38)
	_continue_btn.focus_mode = Control.FOCUS_NONE
	_continue_btn.add_theme_font_size_override("font_size", 15)
	_continue_btn.add_theme_stylebox_override("normal", UiTheme.make_box(Color("#466e3b"), Color("#e8d376"), 8, 2, 16, 8))
	_continue_btn.add_theme_stylebox_override("hover", UiTheme.make_box(Color("#548247"), Color("#fff0a6"), 8, 2, 16, 8))
	_continue_btn.pressed.connect(func():
		AudioSynth.play_ui_click()
		_confirm_new = false
		continue_requested.emit()
	)
	vb.add_child(_continue_btn)

	_new_btn = Button.new()
	_new_btn.text = "新游戏"
	_new_btn.custom_minimum_size = Vector2(220, 36)
	_new_btn.focus_mode = Control.FOCUS_NONE
	_new_btn.add_theme_font_size_override("font_size", 14)
	_new_btn.pressed.connect(_on_new_pressed)
	vb.add_child(_new_btn)

	var settings_btn := Button.new()
	settings_btn.text = "画质与音效设置"
	settings_btn.custom_minimum_size = Vector2(220, 32)
	settings_btn.focus_mode = Control.FOCUS_NONE
	settings_btn.add_theme_font_size_override("font_size", 12)
	settings_btn.pressed.connect(func():
		AudioSynth.play_ui_click()
		_confirm_new = false
		refresh_state()
		settings_requested.emit()
	)
	vb.add_child(settings_btn)

	refresh_state()
	_sync_card_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _card != null:
		_sync_card_layout()


func _sync_card_layout() -> void:
	if _card == null or not is_inside_tree():
		return
	var vp := size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = get_viewport_rect().size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = Vector2(1280.0, 720.0)
	var target_w := clampf(vp.x - 40.0, 280.0, 400.0)
	var target_h := clampf(vp.y - 32.0, 220.0, 290.0)
	var inner_w := maxf(220.0, target_w - 56.0)
	var sub := _card.find_child("SubtitleLabel", true, false) as Label
	if sub != null:
		sub.custom_minimum_size = Vector2(inner_w, 0)
	if _summary_lbl != null:
		_summary_lbl.custom_minimum_size = Vector2(inner_w, 0)
	_card.custom_minimum_size = Vector2(target_w, target_h)
	_card.size = Vector2(target_w, target_h)


func refresh_state() -> void:
	var summary := GameState.get_save_summary()
	var has_save := bool(summary.get("exists", false))
	_continue_btn.disabled = not has_save
	if has_save:
		_summary_lbl.text = "本地存档：第 %d 日 · Lv.%d · 金币 %d" % [
			int(summary.get("day", 1)), int(summary.get("level", 1)), int(summary.get("gold", 0))
		]
	else:
		_summary_lbl.text = "尚无本地存档，点击「新游戏」开启旅程"
	if not _confirm_new:
		_new_btn.text = "新游戏"
		_new_btn.add_theme_stylebox_override("normal", UiTheme.make_box(Color(0.24, 0.21, 0.17, 0.92), Color(0.68, 0.58, 0.42, 0.85), 6, 1, 8, 5))


func _on_new_pressed() -> void:
	AudioSynth.play_ui_click()
	if GameState.has_save_file() and not _confirm_new:
		_confirm_new = true
		_new_btn.text = "再点确认开始（将覆盖旧存档）"
		_new_btn.add_theme_stylebox_override("normal", UiTheme.make_box(Color("#8c3e32"), Color("#f2c179"), 6, 2, 8, 5))
		return
	_confirm_new = false
	refresh_state()
	new_game_requested.emit()


func get_card_rect() -> Rect2:
	return _card.get_global_rect() if _card != null else Rect2()
