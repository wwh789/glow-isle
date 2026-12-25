class_name HudController
extends Control

## 1:1 GDD 5-Region Pastoral Fantasy HUD:
## Top-Left: Lv badge, HP/MP bars, thin gold XP strip, Gold, conditional Alert Tutorial Card
## Top-Right: Circular Minimap, Day/Clock, Parchment Commission Tracker Card
## Bottom-Left: Merged Pickup Feed + 4 Weapon Slots (1-4) + 4 Circular Skills (Q/E/G/R) + 2 Consumables
## Bottom-Right: 6 System Buttons (I/C/M/L/N/Esc)
## Bottom-Center: Queued Non-Blocking Event Toast Banner

signal panel_requested(panel_id: String)

var minimap: MinimapWidget

var _lv_label: Label
var _hp_fill: ColorRect
var _hp_text: Label
var _mp_fill: ColorRect
var _mp_text: Label
var _xp_fill: ColorRect
var _gold_label: Label
var _tutorial_card: PanelContainer
var _tutorial_timer: float = 0.0

var _clock_label: Label
var _zone_label: Label
var _quest_list_box: VBoxContainer

var _weapon_btns: Dictionary = {}
var _skill_nodes: Dictionary = {}
var _potion_count_lbl: Label
var _berry_count_lbl: Label
var _pickup_box: VBoxContainer
var _pickup_entries: Array[Dictionary] = []

var _toast_card: PanelContainer
var _toast_title: Label
var _toast_sub: Label
var _toast_queue: Array[Dictionary] = []
var _toast_active_timer: float = 0.0

var _hud_hit_controls: Array[Control] = []
var _sys_btns: Dictionary = {}
var _autosave_lbl: Label
var _autosave_timer: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()

	_build_top_left()
	_build_top_right()
	_build_bottom_left()
	_build_bottom_right()
	_build_bottom_center_toast()

	GameState.stats_changed.connect(_refresh_stats)
	GameState.inventory_changed.connect(_refresh_inventory)
	GameState.quests_changed.connect(_refresh_quests)
	GameState.talents_changed.connect(_refresh_skills)
	GameState.weapon_changed.connect(_refresh_weapons)
	GameState.elements_changed.connect(func(): _refresh_weapons(GameState.active_slot))
	GameState.time_changed.connect(_refresh_clock)
	GameState.toast_requested.connect(_enqueue_toast)
	GameState.pickup_notified.connect(_on_pickup_notified)
	GameState.alert_tutorial_triggered.connect(_show_alert_tutorial)

	_refresh_stats()
	_refresh_inventory()
	_refresh_quests()
	_refresh_skills()
	_refresh_weapons(GameState.active_slot)
	_refresh_clock()


func is_point_over_hud(screen_pt: Vector2) -> bool:
	if not visible:
		return false
	for ctrl in _hud_hit_controls:
		if not is_instance_valid(ctrl) or not ctrl.is_visible_in_tree():
			continue
		if ctrl == minimap:
			var r := minimap.get_global_rect()
			if screen_pt.distance_to(r.position + r.size * 0.5) <= MinimapWidget.MAP_RADIUS + 4.0:
				return true
		elif ctrl.get_global_rect().has_point(screen_pt):
			return true
	return false


func get_system_button_rect(panel_id: String) -> Rect2:
	if _sys_btns.has(panel_id):
		var b: Button = _sys_btns[panel_id]
		if is_instance_valid(b):
			return b.get_global_rect()
	return Rect2()


func show_autosave_badge() -> void:
	if _autosave_lbl == null:
		return
	_autosave_lbl.visible = true
	_autosave_lbl.modulate.a = 1.0
	_autosave_timer = 2.0


func update_hud(delta: float, player_pos: Vector3, player_dir: Vector3, enemies: Array, town_npcs: Array = []) -> void:
	if minimap != null:
		minimap.update_radar(player_pos, player_dir, enemies, town_npcs)
	if _zone_label != null:
		_zone_label.text = WorldMath.get_zone_name(player_pos.x, player_pos.z)

	# Refresh cooldown overlays on Q/E/G/R circular skill slots
	for key in _skill_nodes.keys():
		var cd := float(GameState.skill_cooldowns.get(key, 0.0))
		var cd_lbl: Label = _skill_nodes[key]["cd_lbl"]
		var unlocked := GameState.is_skill_unlocked(key)
		var panel: PanelContainer = _skill_nodes[key]["panel"]
		var vb: Control = _skill_nodes[key]["vb"]
		if not unlocked:
			cd_lbl.visible = false
			vb.visible = true
			panel.modulate = Color(0.68, 0.72, 0.70, 0.78)
		elif cd > 0.05:
			cd_lbl.text = "%.1f" % cd
			cd_lbl.visible = true
			vb.visible = false
			panel.modulate = Color(0.75, 0.78, 0.85, 0.94)
		else:
			cd_lbl.visible = false
			vb.visible = true
			panel.modulate = Color.WHITE

	# Auto-fade tutorial card
	if _tutorial_timer > 0.0:
		_tutorial_timer -= delta
		if _tutorial_timer <= 0.0:
			_tutorial_card.visible = false

	# Silent bottom-right autosave badge fade
	if _autosave_timer > 0.0 and _autosave_lbl != null:
		_autosave_timer -= delta
		if _autosave_timer <= 0.0:
			_autosave_lbl.visible = false
		elif _autosave_timer < 0.6:
			_autosave_lbl.modulate.a = clampf(_autosave_timer / 0.6, 0.0, 1.0)

	# Update pickup feed timeouts
	var dirty_pickup := false
	for i in range(_pickup_entries.size() - 1, -1, -1):
		_pickup_entries[i]["timer"] = float(_pickup_entries[i]["timer"]) - delta
		if float(_pickup_entries[i]["timer"]) <= 0.0:
			_pickup_entries.remove_at(i)
			dirty_pickup = true
	if dirty_pickup:
		_rebuild_pickup_feed()

	# Queued bottom-center event banner
	if _toast_active_timer > 0.0:
		_toast_active_timer -= delta
		if _toast_active_timer <= 0.0:
			_toast_card.visible = false
	if _toast_active_timer <= 0.0 and not _toast_queue.is_empty():
		var next_t: Dictionary = _toast_queue.pop_front()
		_toast_title.text = String(next_t["title"])
		_toast_sub.text = String(next_t["sub"])
		_toast_sub.visible = not String(next_t["sub"]).is_empty()
		var sb := _toast_card.get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null:
			sb.border_color = next_t["accent"] as Color
		_toast_card.visible = true
		_toast_active_timer = 3.2


func _style_shadow_label(lbl: Label, col: Color, fsize: int) -> void:
	lbl.add_theme_font_size_override("font_size", fsize)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_shadow_color", Color(0.08, 0.14, 0.10, 0.78))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)


func _build_top_left() -> void:
	var col := VBoxContainer.new()
	col.position = Vector2(18, 16)
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	top_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	top_row.mouse_filter = Control.MOUSE_FILTER_STOP
	col.add_child(top_row)
	_hud_hit_controls.append(top_row)

	# Sleek compact charcoal Level Crest ('1' matching reference screenshot!)
	var lv_wrap := VBoxContainer.new()
	lv_wrap.alignment = BoxContainer.ALIGNMENT_BEGIN
	var lv_circle := PanelContainer.new()
	lv_circle.custom_minimum_size = Vector2(34, 34)
	lv_circle.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.11, 0.14, 0.13, 0.88), Color(0.86, 0.84, 0.72, 0.65), 17, 1, 2, 2))
	_lv_label = Label.new()
	_lv_label.text = "1"
	_lv_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lv_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lv_label.add_theme_font_size_override("font_size", 15)
	_lv_label.add_theme_color_override("font_color", Color("#f8f3e4"))
	lv_circle.add_child(_lv_label)
	lv_wrap.add_child(lv_circle)
	top_row.add_child(lv_wrap)

	# Frameless ultra-slim HP / MP / XP lines with floating numbers beside them (1:1 reference!)
	var bars := VBoxContainer.new()
	bars.add_theme_constant_override("separation", 4)
	top_row.add_child(bars)

	var hp_holder := _make_slim_bar(156, 7, Color("#db5b52"), "106 / 106", 13, Color("#fffaf0"))
	_hp_fill = hp_holder["fill"]
	_hp_text = hp_holder["label"]
	bars.add_child(hp_holder["root"])

	var mp_holder := _make_slim_bar(156, 5, Color("#5ebdca"), "47 / 47", 11, Color("#dff4f8"))
	_mp_fill = mp_holder["fill"]
	_mp_text = mp_holder["label"]
	bars.add_child(mp_holder["root"])

	# Hairline XP bar + compact floating gold badge on the right (like reference!)
	var bottom_meta := HBoxContainer.new()
	bottom_meta.add_theme_constant_override("separation", 10)
	bottom_meta.alignment = BoxContainer.ALIGNMENT_CENTER

	var xp_bg := Control.new()
	xp_bg.custom_minimum_size = Vector2(156, 4)
	xp_bg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var xp_back := ColorRect.new()
	xp_back.color = Color(0.10, 0.15, 0.13, 0.55)
	xp_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	xp_bg.add_child(xp_back)
	_xp_fill = ColorRect.new()
	_xp_fill.color = Color("#e8c864")
	_xp_fill.size = Vector2(0, 4)
	xp_bg.add_child(_xp_fill)
	bottom_meta.add_child(xp_bg)

	var gold_panel := PanelContainer.new()
	gold_panel.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.12, 0.16, 0.14, 0.68), Color(0.72, 0.72, 0.58, 0.30), 4, 1, 7, 2))
	_gold_label = Label.new()
	_gold_label.text = "金币 4   天赋 1"
	_style_shadow_label(_gold_label, Color("#f7e79c"), 11)
	gold_panel.add_child(_gold_label)
	bottom_meta.add_child(gold_panel)
	bars.add_child(bottom_meta)

	# Conditional First-Time Alert Tutorial Card (exact GDD copy!)
	_tutorial_card = PanelContainer.new()
	_tutorial_card.visible = false
	_tutorial_card.custom_minimum_size = Vector2(315, 0)
	_tutorial_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_tutorial_card.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.13, 0.15, 0.16, 0.86), Color("#e64a3e"), 8, 2, 12, 8))
	var t_row := HBoxContainer.new()
	t_row.add_theme_constant_override("separation", 8)
	var t_lbl := Label.new()
	t_lbl.text = "[提示] 怪物头上冒出红色菱形的“！”，说明它盯上你了。"
	t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.add_theme_font_size_override("font_size", 13)
	t_lbl.add_theme_color_override("font_color", Color("#ffebd6"))
	t_row.add_child(t_lbl)
	var close_b := Button.new()
	close_b.text = "×"
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.custom_minimum_size = Vector2(24, 24)
	close_b.pressed.connect(func(): _tutorial_card.visible = false)
	t_row.add_child(close_b)
	_tutorial_card.add_child(t_row)
	col.add_child(_tutorial_card)
	_hud_hit_controls.append(_tutorial_card)


func _make_slim_bar(w: int, h: int, fill_col: Color, init_txt: String, font_sz: int, txt_col: Color) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN

	var track_wrap := CenterContainer.new()
	var track := Control.new()
	track.custom_minimum_size = Vector2(w, h)
	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.16, 0.14, 0.56)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	track.add_child(bg)

	var fill := ColorRect.new()
	fill.color = fill_col
	fill.position = Vector2(0, 0)
	fill.size = Vector2(w, h)
	track.add_child(fill)
	track_wrap.add_child(track)
	row.add_child(track_wrap)

	var lbl := Label.new()
	lbl.text = init_txt
	_style_shadow_label(lbl, txt_col, font_sz)
	row.add_child(lbl)

	return {"root": row, "fill": fill, "label": lbl}


func _build_top_right() -> void:
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	col.offset_left = -246
	col.offset_right = -16
	col.offset_top = 14
	col.offset_bottom = 340
	col.alignment = BoxContainer.ALIGNMENT_BEGIN
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)

	# Right-aligned circular minimap + floating clock (no heavy black box, exact reference look!)
	var top_align := HBoxContainer.new()
	top_align.alignment = BoxContainer.ALIGNMENT_END
	top_align.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var map_col := VBoxContainer.new()
	map_col.alignment = BoxContainer.ALIGNMENT_CENTER
	map_col.add_theme_constant_override("separation", 2)
	map_col.mouse_filter = Control.MOUSE_FILTER_IGNORE

	minimap = MinimapWidget.new()
	map_col.add_child(minimap)
	_hud_hit_controls.append(minimap)

	_clock_label = Label.new()
	_clock_label.text = "春 晴 1日  15:30"
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_shadow_label(_clock_label, Color("#faf6e8"), 13)
	map_col.add_child(_clock_label)

	_zone_label = Label.new()
	_zone_label.text = "新手暖阳草甸"
	_zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_shadow_label(_zone_label, Color("#e4f0cf"), 11)
	map_col.add_child(_zone_label)

	top_align.add_child(map_col)
	col.add_child(top_align)

	# Torn-edge handmade apricot parchment scroll card (PainterlyTextures!)
	var quest_card := PanelContainer.new()
	var sb_tex := StyleBoxTexture.new()
	sb_tex.texture = PainterlyTextures.get_parchment_card_texture()
	sb_tex.texture_margin_left = 18.0
	sb_tex.texture_margin_right = 18.0
	sb_tex.texture_margin_top = 12.0
	sb_tex.texture_margin_bottom = 12.0
	sb_tex.content_margin_left = 18.0
	sb_tex.content_margin_right = 18.0
	sb_tex.content_margin_top = 12.0
	sb_tex.content_margin_bottom = 12.0
	quest_card.add_theme_stylebox_override("panel", sb_tex)
	quest_card.custom_minimum_size = Vector2(226, 78)
	quest_card.mouse_filter = Control.MOUSE_FILTER_STOP

	_quest_list_box = VBoxContainer.new()
	_quest_list_box.add_theme_constant_override("separation", 5)
	_quest_list_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_card.add_child(_quest_list_box)
	col.add_child(quest_card)
	_hud_hit_controls.append(quest_card)


func _build_bottom_left() -> void:
	var wrap := VBoxContainer.new()
	wrap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	wrap.offset_left = 16
	wrap.offset_right = 495
	wrap.offset_top = -200
	wrap.offset_bottom = -12
	wrap.alignment = BoxContainer.ALIGNMENT_END
	wrap.add_theme_constant_override("separation", 6)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wrap)

	# Pickup Feed directly above bottom-left bar
	_pickup_box = VBoxContainer.new()
	_pickup_box.add_theme_constant_override("separation", 4)
	_pickup_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(_pickup_box)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	wrap.add_child(bar)
	_hud_hit_controls.append(bar)

	# 4 Sleek Dark Rounded-Square Weapon/Tool Slots (1-4)
	var w_group := HBoxContainer.new()
	w_group.add_theme_constant_override("separation", 5)
	for slot in [1, 2, 3, 4]:
		var info: Dictionary = GameState.WEAPON_SLOTS[slot]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(40, 40)
		btn.focus_mode = Control.FOCUS_NONE
		btn.text = "%d\n%s" % [slot, String(info["short"])]
		btn.add_theme_font_size_override("font_size", 11)
		btn.tooltip_text = "%s：%s" % [String(info["name"]), String(info["desc"])]
		var s_copy: int = slot
		btn.pressed.connect(func():
			AudioSynth.play_ui_click()
			GameState.set_active_slot(s_copy)
		)
		w_group.add_child(btn)
		_weapon_btns[slot] = btn
	bar.add_child(w_group)

	# 4 Minimal Translucent Circular Active Skill Slots (Q / E / G / R)
	var s_group := HBoxContainer.new()
	s_group.add_theme_constant_override("separation", 6)
	var skill_meta := [
		["Q", "多重"],
		["E", "后跃"],
		["G", "愈合"],
		["R", "贯日"]
	]
	for sm in skill_meta:
		var k: String = sm[0]
		var title: String = sm[1]
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(40, 40)
		p.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.14, 0.18, 0.16, 0.72), Color(0.84, 0.86, 0.68, 0.38), 20, 1, 2, 2))
		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 0)
		var l1 := Label.new()
		l1.text = k
		l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l1.add_theme_font_size_override("font_size", 10)
		l1.add_theme_color_override("font_color", Color("#f2e4a0"))
		var l2 := Label.new()
		l2.text = title
		l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l2.add_theme_font_size_override("font_size", 9)
		vb.add_child(l1)
		vb.add_child(l2)
		p.add_child(vb)

		var cd_lbl := Label.new()
		cd_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		cd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cd_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cd_lbl.add_theme_font_size_override("font_size", 12)
		cd_lbl.add_theme_color_override("font_color", Color("#ffd66b"))
		p.add_child(cd_lbl)

		s_group.add_child(p)
		_skill_nodes[k] = {"panel": p, "cd_lbl": cd_lbl, "vb": vb, "title_lbl": l2}
	bar.add_child(s_group)

	# 2 Slim Consumable Slots (Red Potion [F] + Berry)
	var c_group := HBoxContainer.new()
	c_group.add_theme_constant_override("separation", 5)

	var pot_btn := Button.new()
	pot_btn.custom_minimum_size = Vector2(46, 40)
	pot_btn.focus_mode = Control.FOCUS_NONE
	pot_btn.tooltip_text = "按 F 饮用活力红药水（回复 45 HP）"
	pot_btn.add_theme_stylebox_override("normal", UiTheme.make_box(Color(0.16, 0.17, 0.15, 0.72), Color(0.86, 0.44, 0.40, 0.48), 8, 1, 2, 2))
	pot_btn.pressed.connect(func(): GameState.use_red_potion())
	var pot_v := VBoxContainer.new()
	pot_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	pot_v.alignment = BoxContainer.ALIGNMENT_CENTER
	pot_v.add_theme_constant_override("separation", 0)
	var pot_t := Label.new()
	pot_t.text = "红药 F"
	pot_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pot_t.add_theme_font_size_override("font_size", 10)
	pot_t.add_theme_color_override("font_color", Color("#ff8f8a"))
	_potion_count_lbl = Label.new()
	_potion_count_lbl.text = "×3"
	_potion_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_potion_count_lbl.add_theme_font_size_override("font_size", 11)
	pot_v.add_child(pot_t)
	pot_v.add_child(_potion_count_lbl)
	pot_btn.add_child(pot_v)
	c_group.add_child(pot_btn)

	var ber_btn := Button.new()
	ber_btn.custom_minimum_size = Vector2(44, 40)
	ber_btn.focus_mode = Control.FOCUS_NONE
	ber_btn.tooltip_text = "点击食用林间甜莓（回复 18 HP）"
	ber_btn.add_theme_stylebox_override("normal", UiTheme.make_box(Color(0.16, 0.17, 0.15, 0.68), Color(0.76, 0.72, 0.56, 0.32), 8, 1, 2, 2))
	ber_btn.pressed.connect(func(): GameState.use_berry())
	var ber_v := VBoxContainer.new()
	ber_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	ber_v.alignment = BoxContainer.ALIGNMENT_CENTER
	ber_v.add_theme_constant_override("separation", 0)
	var ber_t := Label.new()
	ber_t.text = "甜莓"
	ber_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ber_t.add_theme_font_size_override("font_size", 10)
	ber_t.add_theme_color_override("font_color", Color("#ffadc0"))
	_berry_count_lbl = Label.new()
	_berry_count_lbl.text = "×0"
	_berry_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_berry_count_lbl.add_theme_font_size_override("font_size", 11)
	ber_v.add_child(ber_t)
	ber_v.add_child(_berry_count_lbl)
	ber_btn.add_child(ber_v)
	c_group.add_child(ber_btn)

	bar.add_child(c_group)


func _build_bottom_right() -> void:
	var holder := VBoxContainer.new()
	holder.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	holder.offset_left = -310
	holder.offset_right = -14
	holder.offset_top = -78
	holder.offset_bottom = -12
	holder.alignment = BoxContainer.ALIGNMENT_END
	holder.add_theme_constant_override("separation", 4)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)

	_autosave_lbl = Label.new()
	_autosave_lbl.text = "已自动存档"
	_autosave_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_autosave_lbl.visible = false
	_autosave_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_shadow_label(_autosave_lbl, Color("#d4f0a8"), 11)
	holder.add_child(_autosave_lbl)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(row)
	_hud_hit_controls.append(row)

	var sys_items := [
		["inventory", "I", "背包"],
		["character", "C", "角色"],
		["map", "M", "地图"],
		["quests", "L", "委托"],
		["talents", "N", "天赋"],
		["settings", "Esc", "设置"]
	]
	for item in sys_items:
		var pid: String = item[0]
		var key_lbl: String = item[1]
		var name_lbl: String = item[2]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(44, 38)
		btn.focus_mode = Control.FOCUS_NONE
		btn.text = "%s\n%s" % [name_lbl, key_lbl]
		btn.add_theme_font_size_override("font_size", 10)
		btn.add_theme_stylebox_override("normal", UiTheme.make_box(Color(0.14, 0.17, 0.14, 0.68), Color(0.84, 0.80, 0.62, 0.30), 8, 1, 2, 2))
		btn.pressed.connect(func():
			AudioSynth.play_ui_click()
			panel_requested.emit(pid)
		)
		row.add_child(btn)
		_sys_btns[pid] = btn


func _build_bottom_center_toast() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	center.offset_top = -126
	center.offset_bottom = -68
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_toast_card = PanelContainer.new()
	_toast_card.visible = false
	_toast_card.custom_minimum_size = Vector2(340, 48)
	_toast_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_card.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.11, 0.14, 0.14, 0.82), Color("#e6cb6e"), 10, 1, 16, 7))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 2)
	_toast_title = Label.new()
	_toast_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_title.add_theme_font_size_override("font_size", 14)
	_toast_title.add_theme_color_override("font_color", Color("#ffefc2"))
	_toast_sub = Label.new()
	_toast_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_sub.add_theme_font_size_override("font_size", 11)
	_toast_sub.add_theme_color_override("font_color", Color("#d2e8c8"))
	vb.add_child(_toast_title)
	vb.add_child(_toast_sub)
	_toast_card.add_child(vb)
	center.add_child(_toast_card)


func _refresh_stats() -> void:
	_lv_label.text = "%d" % GameState.level
	var max_h := GameState.get_max_hp()
	var max_m := GameState.get_max_mp()
	var next_x := GameState.get_exp_to_next()
	_hp_fill.size.x = 156.0 * clampf(GameState.hp / float(max_h), 0.0, 1.0)
	_hp_text.text = "%d / %d" % [ceili(GameState.hp), max_h]
	_mp_fill.size.x = 156.0 * clampf(GameState.mp / float(max_m), 0.0, 1.0)
	_mp_text.text = "%d / %d" % [floori(GameState.mp), max_m]
	_xp_fill.size.x = 156.0 * clampf(float(GameState.xp) / float(maxi(1, next_x)), 0.0, 1.0)
	_gold_label.text = "金币 %d   天赋 %d" % [GameState.gold, GameState.talent_points]


func _refresh_inventory() -> void:
	_potion_count_lbl.text = "×%d" % GameState.get_item_count("red_potion")
	_berry_count_lbl.text = "×%d" % GameState.get_item_count("berry")


func _refresh_weapons(active_slot: int) -> void:
	for slot_v in _weapon_btns.keys():
		var slot: int = int(slot_v)
		var btn: Button = _weapon_btns[slot]
		var info: Dictionary = GameState.WEAPON_SLOTS[slot]
		var elem := GameState.get_weapon_element(slot)
		var has_elem := elem != "" and elem != "none"
		if has_elem:
			btn.custom_minimum_size = Vector2(46, 40)
			btn.text = "%d\n%s·%s" % [slot, String(info["short"]), GameState.get_element_label(elem)]
			btn.tooltip_text = "%s [%s灵石]：%s" % [String(info["name"]), GameState.get_element_label(elem), String(info["desc"])]
		else:
			btn.custom_minimum_size = Vector2(42, 40)
			btn.text = "%d\n%s" % [slot, String(info["short"])]
			btn.tooltip_text = "%s：%s" % [String(info["name"]), String(info["desc"])]

		var elem_col := GameState.get_element_color(elem, Color("#f5d76e"))
		if slot == active_slot:
			var border_col := elem_col if has_elem else Color("#f5d76e")
			btn.add_theme_stylebox_override("normal", UiTheme.make_box(Color(0.32, 0.25, 0.16, 0.88), border_col, 8, 2, 2, 2))
		else:
			var border_col := elem_col.darkened(0.20) if has_elem else Color(0.76, 0.74, 0.58, 0.30)
			btn.add_theme_stylebox_override("normal", UiTheme.make_box(Color(0.14, 0.17, 0.14, 0.70), border_col, 8, 2 if has_elem else 1, 2, 2))
	_refresh_skills()


func _refresh_skills() -> void:
	for key in _skill_nodes.keys():
		var info := GameState.get_skill_hud_info(String(key))
		var title_lbl: Label = _skill_nodes[key]["title_lbl"]
		var panel: PanelContainer = _skill_nodes[key]["panel"]
		title_lbl.text = String(info.get("short", ""))
		panel.tooltip_text = "%s (%s)\n%s" % [String(info.get("name", "")), String(key), String(info.get("desc", ""))]


func _refresh_clock() -> void:
	_clock_label.text = "春 " + GameState.get_formatted_clock()


func _refresh_quests() -> void:
	for child in _quest_list_box.get_children():
		_quest_list_box.remove_child(child)
		child.queue_free()

	# Priority order: active main -> available main -> active side/commission -> available side/commission
	var active_main: Array[String] = []
	var active_other: Array[String] = []
	for qid_v in GameState.active_quests.keys():
		var qid := String(qid_v)
		if not GameState.QUEST_TEMPLATES.has(qid):
			continue
		if String(GameState.QUEST_TEMPLATES[qid].get("kind", "commission")) == "main":
			active_main.append(qid)
		else:
			active_other.append(qid)

	var avail_main: Array[String] = []
	var avail_other: Array[String] = []
	for qid_v in GameState.available_quests.keys():
		var qid := String(qid_v)
		if not GameState.QUEST_TEMPLATES.has(qid):
			continue
		if String(GameState.QUEST_TEMPLATES[qid].get("kind", "commission")) == "main":
			avail_main.append(qid)
		else:
			avail_other.append(qid)

	var shown := 0
	for qid in active_main + active_other:
		if shown >= 3:
			break
		var q: Dictionary = GameState.active_quests[qid]
		var tpl: Dictionary = GameState.QUEST_TEMPLATES[qid]
		var qkind := String(tpl.get("kind", "commission"))
		var is_main := qkind == "main"
		var prefix := "[主线]" if is_main else ("[支线]" if qkind == "side" else "[委托]")
		var prog := int(q["progress"])
		var req := int(tpl["required"])
		var suffix := " (%d/%d)" % [prog, req] if req > 1 else ""
		var ready := GameState.is_quest_ready_to_turn_in(qid)
		var done_tag := " [可交付]" if ready and not bool(tpl.get("auto_complete", false)) else ""

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.text = "%s %s%s%s" % [prefix, String(tpl["title"]), suffix, done_tag]
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color("#2a5e32") if done_tag != "" else (Color("#3b2814") if is_main else Color("#5e4a35")))
		row.add_child(lbl)
		_quest_list_box.add_child(row)
		shown += 1

	for qid in avail_main + avail_other:
		if shown >= 3:
			break
		var tpl: Dictionary = GameState.QUEST_TEMPLATES[qid]
		var is_main := String(tpl.get("kind", "")) == "main"
		var giver_name := GameState.get_npc_display_name(String(tpl.get("giver_npc", "")))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.text = "%s %s (找%s)" % ["[主线]" if is_main else "◆", String(tpl["title"]), giver_name]
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color("#1e6156"))
		row.add_child(lbl)
		var tag := Label.new()
		tag.text = "可接"
		tag.add_theme_font_size_override("font_size", 10)
		tag.add_theme_color_override("font_color", Color("#247868"))
		row.add_child(tag)
		_quest_list_box.add_child(row)
		shown += 1

	if shown == 0:
		var empty := Label.new()
		empty.text = "前往小镇公告板或与居民交谈"
		empty.add_theme_font_size_override("font_size", 11)
		empty.add_theme_color_override("font_color", Color("#7c6248"))
		_quest_list_box.add_child(empty)


func _enqueue_toast(title: String, subtitle: String, accent: Color) -> void:
	_toast_queue.append({"title": title, "sub": subtitle, "accent": accent})


func _on_pickup_notified(item_id: String, count: int) -> void:
	# Merge identical item pickups within short window (matching GDD Section 6.2!)
	for entry in _pickup_entries:
		if entry["id"] == item_id:
			entry["count"] = int(entry["count"]) + count
			entry["timer"] = 3.5
			_rebuild_pickup_feed()
			return
	_pickup_entries.append({"id": item_id, "count": count, "timer": 3.5})
	if _pickup_entries.size() > 4:
		_pickup_entries.pop_front()
	_rebuild_pickup_feed()


func _rebuild_pickup_feed() -> void:
	for child in _pickup_box.get_children():
		child.queue_free()
	for entry in _pickup_entries:
		var info: Dictionary = GameState.ITEM_DB.get(entry["id"], {"name": entry["id"], "color": Color.WHITE})
		var pill := PanelContainer.new()
		pill.add_theme_stylebox_override("panel", UiTheme.make_dark_frosted_card(10, 4))
		var lbl := Label.new()
		lbl.text = "● %s ×%d" % [String(info["name"]), int(entry["count"])]
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", info.get("color", Color.WHITE) as Color)
		pill.add_child(lbl)
		var wrap := HBoxContainer.new()
		wrap.add_child(pill)
		_pickup_box.add_child(wrap)


func _show_alert_tutorial() -> void:
	_tutorial_card.visible = true
	_tutorial_timer = 9.0
