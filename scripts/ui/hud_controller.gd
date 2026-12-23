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


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	_sync_viewport_size()
	get_viewport().size_changed.connect(_sync_viewport_size)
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


func _sync_viewport_size() -> void:
	size = get_viewport().get_visible_rect().size


func update_hud(delta: float, player_pos: Vector3, player_dir: Vector3, enemies: Array) -> void:
	if minimap != null:
		minimap.update_radar(player_pos, player_dir, enemies)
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


func _build_top_left() -> void:
	var col := VBoxContainer.new()
	col.position = Vector2(18, 16)
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	col.add_child(top_row)

	# Circular Level Crest
	var lv_circle := PanelContainer.new()
	lv_circle.custom_minimum_size = Vector2(54, 54)
	lv_circle.add_theme_stylebox_override("panel", UiTheme.make_box(Color("#323a32"), Color("#e8c96b"), 27, 2, 4, 4))
	_lv_label = Label.new()
	_lv_label.text = "Lv.1"
	_lv_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lv_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lv_label.add_theme_font_size_override("font_size", 15)
	_lv_label.add_theme_color_override("font_color", Color("#ffe99c"))
	lv_circle.add_child(_lv_label)
	top_row.add_child(lv_circle)

	# HP / MP / Thin Gold XP / Gold Stack
	var bars := VBoxContainer.new()
	bars.add_theme_constant_override("separation", 4)
	top_row.add_child(bars)

	var hp_holder := _make_bar(210, 17, Color("#d94841"), "106 / 106")
	_hp_fill = hp_holder["fill"]
	_hp_text = hp_holder["label"]
	bars.add_child(hp_holder["root"])

	var mp_holder := _make_bar(192, 14, Color("#3aa8cf"), "47 / 47")
	_mp_fill = mp_holder["fill"]
	_mp_text = mp_holder["label"]
	bars.add_child(mp_holder["root"])

	# Ultra-thin Golden XP strip
	var xp_bg := Control.new()
	xp_bg.custom_minimum_size = Vector2(210, 5)
	var xp_back := ColorRect.new()
	xp_back.color = Color(0.1, 0.12, 0.12, 0.72)
	xp_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	xp_bg.add_child(xp_back)
	_xp_fill = ColorRect.new()
	_xp_fill.color = Color("#f5d158")
	_xp_fill.size = Vector2(0, 5)
	xp_bg.add_child(_xp_fill)
	bars.add_child(xp_bg)

	# Gold Pill
	var gold_panel := PanelContainer.new()
	gold_panel.add_theme_stylebox_override("panel", UiTheme.make_dark_frosted_card(10, 3))
	_gold_label = Label.new()
	_gold_label.text = "🪙 金币 4"
	_gold_label.add_theme_font_size_override("font_size", 13)
	_gold_label.add_theme_color_override("font_color", Color("#ffe27a"))
	gold_panel.add_child(_gold_label)
	var gold_wrap := HBoxContainer.new()
	gold_wrap.add_child(gold_panel)
	bars.add_child(gold_wrap)

	# Conditional First-Time Alert Tutorial Card (exact GDD copy!)
	_tutorial_card = PanelContainer.new()
	_tutorial_card.visible = false
	_tutorial_card.custom_minimum_size = Vector2(315, 0)
	_tutorial_card.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.13, 0.14, 0.16, 0.88), Color("#e64a3e"), 8, 2, 12, 8))
	var t_row := HBoxContainer.new()
	t_row.add_theme_constant_override("separation", 8)
	var t_lbl := Label.new()
	t_lbl.text = "❗ 提示：怪物头上冒出红色菱形的“！”，说明它盯上你了。"
	t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.add_theme_font_size_override("font_size", 13)
	t_lbl.add_theme_color_override("font_color", Color("#ffebd6"))
	t_row.add_child(t_lbl)
	var close_b := Button.new()
	close_b.text = "×"
	close_b.custom_minimum_size = Vector2(24, 24)
	close_b.pressed.connect(func(): _tutorial_card.visible = false)
	t_row.add_child(close_b)
	_tutorial_card.add_child(t_row)
	col.add_child(_tutorial_card)


func _make_bar(w: int, h: int, fill_col: Color, init_txt: String) -> Dictionary:
	var root := Control.new()
	root.custom_minimum_size = Vector2(w, h)
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.14, 0.14, 0.8)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)

	var fill := ColorRect.new()
	fill.color = fill_col
	fill.position = Vector2(1, 1)
	fill.size = Vector2(w - 2, h - 2)
	root.add_child(fill)

	var lbl := Label.new()
	lbl.text = init_txt
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 11 if h <= 15 else 12)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	root.add_child(lbl)

	return {"root": root, "fill": fill, "label": lbl}


func _build_top_right() -> void:
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	col.offset_left = -228
	col.offset_right = -16
	col.offset_top = 14
	col.offset_bottom = 360
	col.alignment = BoxContainer.ALIGNMENT_BEGIN
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)

	var map_center := CenterContainer.new()
	map_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap = MinimapWidget.new()
	map_center.add_child(minimap)
	col.add_child(map_center)

	# Date & Clock Pill (☀ 1日 15:30)
	var clock_card := PanelContainer.new()
	clock_card.add_theme_stylebox_override("panel", UiTheme.make_dark_frosted_card(10, 4))
	var cbox := VBoxContainer.new()
	cbox.add_theme_constant_override("separation", 1)
	_clock_label = Label.new()
	_clock_label.text = "☀ 1日 15:30"
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock_label.add_theme_font_size_override("font_size", 13)
	_clock_label.add_theme_color_override("font_color", Color("#ffebb0"))
	cbox.add_child(_clock_label)
	_zone_label = Label.new()
	_zone_label.text = "新手暖阳草甸"
	_zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zone_label.add_theme_font_size_override("font_size", 11)
	_zone_label.add_theme_color_override("font_color", Color("#cde8be"))
	cbox.add_child(_zone_label)
	clock_card.add_child(cbox)
	col.add_child(clock_card)

	# Warm Parchment Commission Tracker Card
	var quest_card := PanelContainer.new()
	quest_card.add_theme_stylebox_override("panel", UiTheme.make_parchment_card(10, 8))
	var qwrap := VBoxContainer.new()
	qwrap.add_theme_constant_override("separation", 4)
	var qhdr := Label.new()
	qhdr.text = "委托追踪"
	qhdr.add_theme_font_size_override("font_size", 13)
	qhdr.add_theme_color_override("font_color", Color("#5e4120"))
	qwrap.add_child(qhdr)

	_quest_list_box = VBoxContainer.new()
	_quest_list_box.add_theme_constant_override("separation", 4)
	qwrap.add_child(_quest_list_box)
	quest_card.add_child(qwrap)
	col.add_child(quest_card)


func _build_bottom_left() -> void:
	var wrap := VBoxContainer.new()
	wrap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	wrap.offset_left = 18
	wrap.offset_right = 640
	wrap.offset_top = -220
	wrap.offset_bottom = -16
	wrap.alignment = BoxContainer.ALIGNMENT_END
	wrap.add_theme_constant_override("separation", 8)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wrap)

	# Pickup Feed directly above bottom-left bar
	_pickup_box = VBoxContainer.new()
	_pickup_box.add_theme_constant_override("separation", 4)
	_pickup_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(_pickup_box)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	wrap.add_child(bar)

	# 4 Warm-Brown Square Weapon/Tool Slots (1-4)
	var w_group := HBoxContainer.new()
	w_group.add_theme_constant_override("separation", 5)
	for slot in [1, 2, 3, 4]:
		var info: Dictionary = GameState.WEAPON_SLOTS[slot]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(48, 48)
		btn.text = "%d\n%s" % [slot, String(info["short"])]
		btn.tooltip_text = "%s：%s" % [String(info["name"]), String(info["desc"])]
		var s_copy: int = slot
		btn.pressed.connect(func():
			AudioSynth.play_ui_click()
			GameState.set_active_slot(s_copy)
		)
		w_group.add_child(btn)
		_weapon_btns[slot] = btn
	bar.add_child(w_group)

	# 4 Circular Active Skill Slots (Q / E / G / R)
	var s_group := HBoxContainer.new()
	s_group.add_theme_constant_override("separation", 7)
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
		p.custom_minimum_size = Vector2(48, 48)
		p.add_theme_stylebox_override("panel", UiTheme.make_box(Color("#26352e"), Color("#a6cf6b"), 24, 2, 2, 2))
		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 0)
		var l1 := Label.new()
		l1.text = k
		l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l1.add_theme_font_size_override("font_size", 11)
		l1.add_theme_color_override("font_color", Color("#ffe994"))
		var l2 := Label.new()
		l2.text = title
		l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l2.add_theme_font_size_override("font_size", 10)
		vb.add_child(l1)
		vb.add_child(l2)
		p.add_child(vb)

		var cd_lbl := Label.new()
		cd_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		cd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cd_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cd_lbl.add_theme_font_size_override("font_size", 13)
		cd_lbl.add_theme_color_override("font_color", Color("#ffd66b"))
		p.add_child(cd_lbl)

		s_group.add_child(p)
		_skill_nodes[k] = {"panel": p, "cd_lbl": cd_lbl, "vb": vb}
	bar.add_child(s_group)

	# 2 Consumable Slots (Red Potion [F] + Berry)
	var c_group := HBoxContainer.new()
	c_group.add_theme_constant_override("separation", 5)

	var pot_btn := Button.new()
	pot_btn.custom_minimum_size = Vector2(54, 48)
	pot_btn.tooltip_text = "按 F 饮用活力红药水（回复 45 HP）"
	pot_btn.pressed.connect(func(): GameState.use_red_potion())
	var pot_v := VBoxContainer.new()
	pot_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	pot_v.alignment = BoxContainer.ALIGNMENT_CENTER
	var pot_t := Label.new()
	pot_t.text = "红药 F"
	pot_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pot_t.add_theme_font_size_override("font_size", 11)
	pot_t.add_theme_color_override("font_color", Color("#ff8a8a"))
	_potion_count_lbl = Label.new()
	_potion_count_lbl.text = "×3"
	_potion_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_potion_count_lbl.add_theme_font_size_override("font_size", 12)
	pot_v.add_child(pot_t)
	pot_v.add_child(_potion_count_lbl)
	pot_btn.add_child(pot_v)
	c_group.add_child(pot_btn)

	var ber_btn := Button.new()
	ber_btn.custom_minimum_size = Vector2(54, 48)
	ber_btn.tooltip_text = "点击食用林间甜莓（回复 18 HP）"
	ber_btn.pressed.connect(func(): GameState.use_berry())
	var ber_v := VBoxContainer.new()
	ber_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	ber_v.alignment = BoxContainer.ALIGNMENT_CENTER
	var ber_t := Label.new()
	ber_t.text = "甜莓"
	ber_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ber_t.add_theme_font_size_override("font_size", 11)
	ber_t.add_theme_color_override("font_color", Color("#ff9cb0"))
	_berry_count_lbl = Label.new()
	_berry_count_lbl.text = "×0"
	_berry_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_berry_count_lbl.add_theme_font_size_override("font_size", 12)
	ber_v.add_child(ber_t)
	ber_v.add_child(_berry_count_lbl)
	ber_btn.add_child(ber_v)
	c_group.add_child(ber_btn)

	bar.add_child(c_group)


func _build_bottom_right() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	row.offset_left = -360
	row.offset_right = -16
	row.offset_top = -62
	row.offset_bottom = -16
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 6)
	add_child(row)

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
		btn.custom_minimum_size = Vector2(52, 44)
		btn.text = "%s\n[%s]" % [name_lbl, key_lbl]
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(func():
			AudioSynth.play_ui_click()
			panel_requested.emit(pid)
		)
		row.add_child(btn)


func _build_bottom_center_toast() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	center.offset_top = -142
	center.offset_bottom = -78
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_toast_card = PanelContainer.new()
	_toast_card.visible = false
	_toast_card.custom_minimum_size = Vector2(360, 52)
	_toast_card.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.11, 0.13, 0.15, 0.88), Color("#f0d068"), 10, 2, 16, 8))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 2)
	_toast_title = Label.new()
	_toast_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_title.add_theme_font_size_override("font_size", 15)
	_toast_title.add_theme_color_override("font_color", Color("#ffefc2"))
	_toast_sub = Label.new()
	_toast_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_sub.add_theme_font_size_override("font_size", 12)
	_toast_sub.add_theme_color_override("font_color", Color("#d2e8c8"))
	vb.add_child(_toast_title)
	vb.add_child(_toast_sub)
	_toast_card.add_child(vb)
	center.add_child(_toast_card)


func _refresh_stats() -> void:
	_lv_label.text = "Lv.%d" % GameState.level
	var max_h := GameState.get_max_hp()
	var max_m := GameState.get_max_mp()
	var next_x := GameState.get_exp_to_next()
	_hp_fill.size.x = 208.0 * clampf(GameState.hp / float(max_h), 0.0, 1.0)
	_hp_text.text = "%d / %d" % [ceili(GameState.hp), max_h]
	_mp_fill.size.x = 190.0 * clampf(GameState.mp / float(max_m), 0.0, 1.0)
	_mp_text.text = "%d / %d" % [floori(GameState.mp), max_m]
	_xp_fill.size.x = 210.0 * clampf(float(GameState.xp) / float(maxi(1, next_x)), 0.0, 1.0)
	_gold_label.text = "🪙 金币 %d   ✦ 天赋点 %d" % [GameState.gold, GameState.talent_points]


func _refresh_inventory() -> void:
	_potion_count_lbl.text = "×%d" % GameState.get_item_count("red_potion")
	_berry_count_lbl.text = "×%d" % GameState.get_item_count("berry")


func _refresh_weapons(active_slot: int) -> void:
	for slot in _weapon_btns.keys():
		var btn: Button = _weapon_btns[slot]
		if int(slot) == active_slot:
			btn.add_theme_stylebox_override("normal", UiTheme.make_box(Color("#543f26"), Color("#ffe073"), 7, 2, 4, 4))
		else:
			btn.add_theme_stylebox_override("normal", UiTheme.make_box(Color(0.24, 0.19, 0.14, 0.88), Color(0.58, 0.48, 0.34, 0.78), 7, 1, 4, 4))


func _refresh_skills() -> void:
	pass # Driven continuously in update_hud


func _refresh_clock() -> void:
	_clock_label.text = GameState.get_formatted_clock()


func _refresh_quests() -> void:
	for child in _quest_list_box.get_children():
		child.queue_free()

	var shown := 0
	for qid in GameState.active_quests.keys():
		if shown >= 3:
			break
		var q: Dictionary = GameState.active_quests[qid]
		var tpl: Dictionary = GameState.QUEST_TEMPLATES[qid]
		var icon := "🚩" if tpl["kind"] == "main" else "📜"
		var prog := int(q["progress"])
		var req := int(tpl["required"])
		var suffix := " (%d/%d)" % [prog, req] if req > 1 else ""
		var done_tag := " [可交付]" if prog >= req and not bool(tpl["auto_complete"]) else ""

		var lbl := Label.new()
		lbl.text = "%s %s%s%s" % [icon, String(tpl["title"]), suffix, done_tag]
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color("#2a5e32") if done_tag != "" else Color("#3c2d1c"))
		_quest_list_box.add_child(lbl)
		shown += 1

	if shown == 0:
		var empty := Label.new()
		empty.text = "前往小镇公告板接取新委托"
		empty.add_theme_font_size_override("font_size", 11)
		empty.add_theme_color_override("font_color", Color("#6b5940"))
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
