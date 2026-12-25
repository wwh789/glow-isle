class_name ModalPanels
extends Control

## Full Modal Suite for all 6 System Screens (I/C/M/L/N/Esc) + Town Modals
## (Commission Notice Board, Blacksmith/Shop, NPC Dialogue, Campfire Rest).

signal closed
signal new_game_requested
signal load_game_requested
signal save_game_requested
signal pet_interacted

var active_panel: String = ""

var _dimmer: ColorRect
var _center: CenterContainer
var _window: PanelContainer
var _title_lbl: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _map_canvas: Control

var _player_pos: Vector3 = Vector3.ZERO
var _enemies_ref: Array = []
var _npcs_ref: Array = []
var _talent_filter: String = "all"
var _social_feedback: Dictionary = {}
var _pending_purchase_key: String = ""
var _last_vp_size: Vector2 = Vector2(1280.0, 720.0)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	get_viewport().size_changed.connect(_sync_window_bounds)
	visible = false
	theme = UiTheme.get_theme()

	_dimmer = ColorRect.new()
	_dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	_dimmer.color = Color(0.06, 0.08, 0.07, 0.56)
	add_child(_dimmer)
	_dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_center = CenterContainer.new()
	_center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_center)
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_window = PanelContainer.new()
	_window.custom_minimum_size = Vector2(820, 520)
	_window.clip_contents = true
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	_window.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.95, 0.91, 0.80, 0.96), Color("#7a623f"), 14, 3, 18, 14))
	_center.add_child(_window)

	var root_v := VBoxContainer.new()
	root_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.add_theme_constant_override("separation", 10)
	_window.add_child(root_v)

	# Header Row
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.max_lines_visible = 2
	_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_lbl.add_theme_font_size_override("font_size", 18)
	_title_lbl.add_theme_color_override("font_color", Color("#47331a"))
	hdr.add_child(_title_lbl)

	var close_btn := Button.new()
	close_btn.text = "关闭 [Esc]"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(close_panel)
	hdr.add_child(close_btn)
	root_v.add_child(hdr)

	var sep := HSeparator.new()
	root_v.add_child(sep)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	_scroll.add_child(_body)
	root_v.add_child(_scroll)

	_sync_window_bounds()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _window != null:
		_sync_window_bounds()


func _get_effective_viewport_size() -> Vector2:
	var vp := size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = get_viewport_rect().size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = Vector2(1280.0, 720.0)
	return vp


func _is_narrow_viewport() -> bool:
	return _get_effective_viewport_size().x < 860.0


func _sync_window_bounds() -> void:
	if _window == null or not is_inside_tree():
		return
	var vp := _get_effective_viewport_size()
	var margin := Vector2(28.0, 24.0)
	var target_w := clampf(vp.x - margin.x, 300.0, 820.0)
	var target_h := clampf(vp.y - margin.y, 240.0, 520.0)
	_window.custom_minimum_size = Vector2(target_w, target_h)
	_window.size = Vector2(target_w, target_h)
	if _title_lbl != null:
		_title_lbl.custom_minimum_size = Vector2(maxf(140.0, target_w - 160.0), 0.0)
		_title_lbl.add_theme_font_size_override("font_size", 15 if target_w < 680.0 else 18)
	var size_changed := absf(vp.x - _last_vp_size.x) > 4.0 or absf(vp.y - _last_vp_size.y) > 4.0
	_last_vp_size = vp
	if size_changed and visible and active_panel != "":
		_rebuild()


func get_window_rect() -> Rect2:
	return _window.get_global_rect() if _window != null else Rect2()


func get_visible_buttons() -> Array[Button]:
	var out: Array[Button] = []
	if _window != null:
		_collect_buttons(_window, out)
	return out


func _collect_buttons(node: Node, out: Array[Button]) -> void:
	if node is Button and (node as Control).visible:
		out.append(node as Button)
	for child in node.get_children():
		_collect_buttons(child, out)


func is_open() -> bool:
	return visible


func set_world_context(p_pos: Vector3, enemies: Array, npcs: Array = []) -> void:
	_player_pos = p_pos
	_enemies_ref = enemies
	_npcs_ref = npcs
	if _map_canvas != null and is_instance_valid(_map_canvas):
		_map_canvas.queue_redraw()


func toggle_panel(panel_id: String) -> void:
	if visible and active_panel == panel_id:
		close_panel()
	else:
		open_panel(panel_id)


func close_panel() -> void:
	visible = false
	active_panel = ""
	_map_canvas = null
	_pending_purchase_key = ""
	_social_feedback.clear()
	closed.emit()


func open_panel(panel_id: String) -> void:
	if active_panel != panel_id:
		_social_feedback.clear()
		_pending_purchase_key = ""
	active_panel = panel_id
	visible = true
	_sync_window_bounds()
	if _scroll != null:
		_scroll.scroll_vertical = 0
	_rebuild()


func set_social_feedback(raw_npc_id: String, tag: String, line: String, bg_col: Color = Color("#fff5da"), is_loved: bool = false) -> void:
	var cid := GameState.canonical_npc_id(raw_npc_id)
	_social_feedback[cid] = {"tag": tag, "line": line, "bg": bg_col, "loved": is_loved}


func _rebuild() -> void:
	_map_canvas = null
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()

	match active_panel:
		"inventory": _build_inventory()
		"character": _build_character()
		"map": _build_world_map()
		"quests": _build_quest_log()
		"talents": _build_talent_tree()
		"settings": _build_settings()
		"board": _build_town_board()
		"shop": _build_town_shop()
		"mayor": _build_town_mayor()
		"inn": _build_town_inn()
		"lilian", "selena", "freya": _build_story_npc(active_panel)
		"farm": _build_farm_garden()
		"well_fox": _build_well_fox()
		"campfire": _build_town_campfire()
		"sign": _build_road_sign()


func _lbl(text: String, size_px: int = 14, col: Color = Color("#3a2b1a")) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	return l


func _card(bg: Color = Color(0.98, 0.95, 0.87, 0.92), border_col: Color = Color("#b8a076"), border_w: int = 1) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.make_box(bg, border_col, 8, border_w, 12, 8))
	return p


func _make_guarded_buy_button(key: String, label: String, cost: int, action: Callable) -> Button:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 12)
	if GameState.gold < cost:
		btn.text = "%s（金币不足）" % label
		btn.disabled = true
		return btn
	if cost >= 14:
		if _pending_purchase_key == key:
			btn.text = "再点确认 (-%d币)" % cost
			btn.add_theme_stylebox_override("normal", UiTheme.make_box(Color("#a84632"), Color("#ffe082"), 6, 2, 10, 5))
			btn.add_theme_stylebox_override("hover", UiTheme.make_box(Color("#be523b"), Color("#fff2b2"), 6, 2, 10, 5))
			btn.pressed.connect(func():
				_pending_purchase_key = ""
				action.call()
				_rebuild()
			)
		else:
			btn.text = label
			btn.pressed.connect(func():
				AudioSynth.play_ui_click()
				_pending_purchase_key = key
				_rebuild()
			)
	else:
		btn.text = label
		btn.pressed.connect(func():
			_pending_purchase_key = ""
			action.call()
			_rebuild()
		)
	return btn


# --- I: Inventory ---
func _build_inventory() -> void:
	_title_lbl.text = "行囊背包 [I]   ｜   金币：%d" % GameState.gold
	if GameState.inventory.is_empty():
		_body.add_child(_lbl("背包目前空空如也。击败草甸史莱姆、野蜂或采集浆果可获得素材！"))
		return

	for item_id_v in GameState.inventory.keys():
		var item_id := String(item_id_v)
		var count: int = GameState.get_item_count(item_id)
		if count <= 0:
			continue
		var info: Dictionary = GameState.ITEM_DB.get(item_id, {"name": item_id, "category": "物品", "sell_price": 1, "desc": "", "element": "none", "effect": {}})
		var c := _card()
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var elem := String(info.get("element", "none"))
		var elem_tag := " [%s]" % GameState.get_element_label(elem) if (elem != "" and elem != "none") else ""
		var sell_p := int(info.get("sell_price", 0))
		var price_txt := "售价：%d 金币" % sell_p if sell_p > 0 else "不可出售"
		vb.add_child(_lbl("%s ×%d   [%s]%s   %s" % [String(info["name"]), count, String(info["category"]), elem_tag, price_txt], 15, Color("#3a2a16")))
		vb.add_child(_lbl(String(info.get("desc", "")), 12, Color("#6b5941")))
		row.add_child(vb)

		var eff: Dictionary = info.get("effect", {}) if typeof(info.get("effect", null)) == TYPE_DICTIONARY else {}
		var heal_hp := int(eff.get("heal_hp", 0))
		if heal_hp > 0:
			var b := Button.new()
			b.text = ("饮用 (+%d HP)" if item_id == "red_potion" else "食用 (+%d HP)") % heal_hp
			b.focus_mode = Control.FOCUS_NONE
			var iid_copy := item_id
			b.pressed.connect(func():
				GameState.use_consumable_item(iid_copy)
				_rebuild()
			)
			row.add_child(b)
		c.add_child(row)
		_body.add_child(c)


# --- C: Character & Equipment ---
func _build_character() -> void:
	_title_lbl.text = "旅人角色与装备 [C]"
	var stat_card := _card()
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 6)
	sv.add_child(_lbl("等级：Lv.%d   ｜   经验：%d / %d" % [GameState.level, GameState.xp, GameState.get_exp_to_next()], 16, Color("#402d16")))
	sv.add_child(_lbl("生命上限：%d / %d   ｜   法力上限：%d / %d" % [ceili(GameState.hp), GameState.get_max_hp(), floori(GameState.mp), GameState.get_max_mp()]))
	sv.add_child(_lbl("综合攻击力：%d（基础 %d + 铁匠强化 +%d）" % [GameState.get_base_atk(), 16 + (GameState.level - 1) * 3, GameState.weapon_upgrade * 4]))
	sv.add_child(_lbl("移动速度倍率：%.0f%%   ｜   跳跃高度倍率：%.0f%%" % [GameState.get_move_speed_mult() * 100.0, GameState.get_jump_mult() * 100.0]))
	sv.add_child(_lbl("掉落率加成：+%.0f%%   ｜   磁吸拾取半径：%.1f 米   ｜   委托奖励倍率：%.0f%%" % [
		GameState.get_drop_rate_bonus() * 100.0, GameState.get_pickup_radius(), GameState.get_commission_mult() * 100.0
	]))
	stat_card.add_child(sv)
	_body.add_child(stat_card)

	var gear_card := _card()
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 4)
	gv.add_child(_lbl("当前装备武器与元素灵石（强阶 +%d ｜ 五属性相克：风→木→水→火→冰→风）" % GameState.weapon_upgrade, 14, Color("#4c371d")))
	for slot in [1, 2, 3, 4]:
		var info: Dictionary = GameState.WEAPON_SLOTS[slot]
		var elem := GameState.get_weapon_element(slot)
		var elem_txt := " [%s灵石]" % GameState.get_element_label(elem) if elem != "none" else " [无属性]"
		var active_mark := "  [当前手持]" if slot == GameState.active_slot else ""
		gv.add_child(_lbl("[%d] %s +%d%s — %s%s" % [slot, String(info["name"]), GameState.weapon_upgrade, elem_txt, String(info["desc"]), active_mark], 13))
	gear_card.add_child(gv)
	_body.add_child(gear_card)

	var pass_card := _card()
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 4)
	pv.add_child(_lbl("已激活武器与通用被动", 15, Color("#4c371d")))
	var pass_lines: Array[String] = []
	if GameState.has_talent("keen_edge"): pass_lines.append("● [铁剑] 锋锐连斩：攻速 +20%、暴击 +15%、命中回 3 MP")
	if GameState.has_talent("swift_wind"): pass_lines.append("● [长弓] 疾风迅步：移速 +12%、拉弓减速惩罚减半")
	if GameState.has_talent("lumberjack_vigor"): pass_lines.append("● [手斧] 伐木蛮力：伤害 +22%、采集效率翻倍、击杀回 6 HP")
	if GameState.has_talent("ore_prospector"): pass_lines.append("● [矿镐] 探矿专家：伤害 +25%、普攻附带迟缓、采矿双倍产铁")
	if GameState.has_talent("nimble_leap"): pass_lines.append("● [通用] 健步越篱：跳跃 +15%、落地回 3 MP")
	if GameState.has_talent("treasure_sense"): pass_lines.append("● [通用] 寻宝直觉：掉落率 +20%、磁吸拾取半径 +40%")
	if GameState.has_talent("bounty_hunter"): pass_lines.append("● [通用] 赏金猎人：委托经验与金币 +20%")
	if pass_lines.is_empty():
		pv.add_child(_lbl("尚未解锁被动天赋，按 N 打开天赋树分配天赋点！", 12, Color("#6b5941")))
	else:
		for line in pass_lines:
			pv.add_child(_lbl(line, 12, Color("#2f5c34")))
	pass_card.add_child(pv)
	_body.add_child(pass_card)

	# Companion Pet Care & Deployment Section (shared with Freya modal!)
	_append_pet_companion_section()

	# All 6 Town Villagers Affection Roster
	var bond_card := _card(Color("#f7eee0"))
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 5)
	bv.add_child(_lbl("小镇全员好感度与每日社交（第 %d 日）" % GameState.day, 14, Color("#6e3b3b")))
	var grid := GridContainer.new()
	grid.columns = 1 if _is_narrow_viewport() else 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 4)
	for nid in GameState.ALL_TOWN_NPC_IDS:
		var aff := GameState.get_affection(nid)
		var rank := GameState.get_affection_rank(nid)
		var chat_s := "可闲聊" if GameState.can_chat_npc_today(nid) else "已闲聊"
		var gift_s := "可赠礼" if GameState.can_gift_npc_today(nid) else "已赠礼"
		var rom_mark := " [可攻略]" if GameState.is_npc_romanceable(nid) else ""
		grid.add_child(_lbl("● %s%s：好感 %d（%s）｜ %s / %s" % [
			GameState.get_npc_display_name(nid), rom_mark, aff, rank, chat_s, gift_s
		], 12, Color("#4a3326")))
	bv.add_child(grid)
	bond_card.add_child(bv)
	_body.add_child(bond_card)


# --- M: Interactive Parchment World Map ---
func _build_world_map() -> void:
	_title_lbl.text = "伊尔薇亚大地图 [M]"
	var vp := _get_effective_viewport_size()
	var avail_w := clampf(vp.x - 96.0, 260.0, 640.0)
	var avail_h := clampf(vp.y - 140.0, 148.0, 355.0)
	var aspect := 640.0 / 355.0
	var map_w := avail_w
	var map_h := map_w / aspect
	if map_h > avail_h:
		map_h = avail_h
		map_w = map_h * aspect
	var holder := CenterContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var canvas := _WorldMapCanvas.new()
	canvas.custom_minimum_size = Vector2(map_w, map_h)
	canvas.setup(func() -> Vector3: return _player_pos, func() -> Array: return _enemies_ref, func() -> Array: return _npcs_ref)
	_map_canvas = canvas
	holder.add_child(canvas)
	_body.add_child(holder)
	_body.add_child(_lbl("图例：白点 = 旅人  ｜  彩色字标（艾/巴/米/莉/赛/芙）= 城镇居民实时位置  ｜  蓝线 = 穿镇小溪  ｜  红点 = 怪物", 12, Color("#5c4a32")))


# --- L: Quest Log ---
func _build_quest_log() -> void:
	_title_lbl.text = "冒险委托日志 [L]"

	if not GameState.available_quests.is_empty():
		_body.add_child(_lbl("待接取的新剧情与支线", 15, Color("#246358")))
		for qid_v in GameState.available_quests.keys():
			var qid := String(qid_v)
			if not GameState.QUEST_TEMPLATES.has(qid):
				continue
			var tpl: Dictionary = GameState.QUEST_TEMPLATES[qid]
			var c := _card(Color("#e7f4ef"))
			var vb := VBoxContainer.new()
			var tag := "主线" if String(tpl.get("kind", "")) == "main" else "支线事件"
			var giver := GameState.get_npc_display_name(String(tpl.get("giver_npc", "")))
			vb.add_child(_lbl("◆ [%s] %s   —   请前往与「%s」交谈接取" % [tag, String(tpl["title"]), giver], 14, Color("#1f4e46")))
			var tip := String(tpl.get("auto_trigger_toast", tpl.get("desc", "")))
			if tip != "":
				vb.add_child(_lbl(tip, 12, Color("#4a665f")))
			c.add_child(vb)
			_body.add_child(c)

	_body.add_child(_lbl("进行中的主线与委托", 15, Color("#4e381c")))
	if GameState.active_quests.is_empty():
		_body.add_child(_lbl("暂无进行中的任务，前往东北方向伊尔薇亚小镇的委托公告板或与居民交谈接取新任务吧！", 13, Color("#6e5c44")))
	# Sort active quests: main first
	var ordered_active: Array[String] = []
	for qid_v in GameState.active_quests.keys():
		var qid := String(qid_v)
		if GameState.QUEST_TEMPLATES.has(qid) and String(GameState.QUEST_TEMPLATES[qid].get("kind", "")) == "main":
			ordered_active.append(qid)
	for qid_v in GameState.active_quests.keys():
		var qid := String(qid_v)
		if GameState.QUEST_TEMPLATES.has(qid) and not ordered_active.has(qid):
			ordered_active.append(qid)

	for qid in ordered_active:
		var q: Dictionary = GameState.active_quests[qid]
		var tpl: Dictionary = GameState.QUEST_TEMPLATES[qid]
		var c := _card()
		var vb := VBoxContainer.new()
		var qk := String(tpl.get("kind", "commission"))
		var tag := "主线" if qk == "main" else ("支线" if qk == "side" else "委托")
		var ready := GameState.is_quest_ready_to_turn_in(qid)
		var ready_txt := "   ★ 可前往「%s」交付" % GameState.get_npc_display_name(String(tpl.get("turn_in_npc", ""))) if (ready and String(tpl.get("turn_in_npc", "")) != "" and not bool(tpl.get("auto_complete", false))) else ""
		vb.add_child(_lbl("[%s] %s   进度：%d / %d%s" % [tag, String(tpl["title"]), int(q["progress"]), int(tpl["required"]), ready_txt], 15, Color("#245c30") if ready else Color("#3a2b1a")))
		if tpl.has("objectives") and typeof(tpl["objectives"]) == TYPE_ARRAY and not (tpl["objectives"] as Array).is_empty():
			var objs: Array = tpl["objectives"]
			var prog_arr: Array = q.get("obj_progress", [])
			for i in objs.size():
				var obj: Dictionary = objs[i] as Dictionary
				var cur := int(prog_arr[i]) if i < prog_arr.size() else 0
				var need := maxi(1, int(obj.get("count", 1)))
				var mark := "●" if cur >= need else "○"
				vb.add_child(_lbl("  %s %s (%d/%d)" % [mark, String(obj.get("desc", "")), cur, need], 12, Color("#3b6637") if cur >= need else Color("#614f38")))
		else:
			vb.add_child(_lbl(String(tpl["desc"]), 12, Color("#614f38")))
		vb.add_child(_lbl("报酬：经验 +%d ｜ 金币 +%d" % [int(tpl["reward_xp"]), int(tpl["reward_gold"])], 12, Color("#496e35")))
		c.add_child(vb)
		_body.add_child(c)

	if not GameState.completed_quests.is_empty():
		_body.add_child(_lbl("已完成的委托与剧情（%d）" % GameState.completed_quests.size(), 15, Color("#496e35")))
		for qid_v in GameState.completed_quests.keys():
			var qid := String(qid_v)
			if GameState.QUEST_TEMPLATES.has(qid):
				var tpl: Dictionary = GameState.QUEST_TEMPLATES[qid]
				_body.add_child(_lbl("● [已完成] %s" % String(tpl["title"]), 13, Color("#556e4b")))


# --- N: 4-Weapon + Universal Talent Tree (6 Branches, 17 Talents) ---
func _build_talent_tree() -> void:
	_title_lbl.text = "武器与旅人天赋树 [N]   ｜   可用天赋点：%d" % GameState.talent_points

	# Responsive HFlowContainer Filter Toolbar + Free Talent Reset Button
	var toolbar := HFlowContainer.new()
	toolbar.add_theme_constant_override("h_separation", 6)
	toolbar.add_theme_constant_override("v_separation", 6)
	var filters := [
		["all", "全部"],
		["sword", "铁剑"],
		["bow", "长弓"],
		["axe", "手斧"],
		["pick", "矿镐"],
		["common", "通用"]
	]
	for fl in filters:
		var fid: String = fl[0]
		var btn := Button.new()
		btn.text = String(fl[1])
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 12)
		if _talent_filter == fid:
			btn.add_theme_stylebox_override("normal", UiTheme.make_box(Color("#4c6e3b"), Color("#e8d376"), 6, 2, 10, 4))
			btn.add_theme_color_override("font_color", Color("#fff9e8"))
		else:
			btn.add_theme_stylebox_override("normal", UiTheme.make_box(Color("#e8dcc0"), Color("#9e865c"), 6, 1, 10, 4))
			btn.add_theme_color_override("font_color", Color("#47331a"))
		btn.pressed.connect(func():
			AudioSynth.play_ui_click()
			_talent_filter = fid
			_rebuild()
		)
		toolbar.add_child(btn)

	var reset_btn := Button.new()
	reset_btn.text = "重置天赋"
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.add_theme_font_size_override("font_size", 12)
	reset_btn.disabled = GameState.unlocked_talents.is_empty()
	reset_btn.pressed.connect(func():
		AudioSynth.play_ui_click()
		GameState.reset_talents()
		_rebuild()
	)
	toolbar.add_child(reset_btn)
	_body.add_child(toolbar)

	var all_branches := [
		["sword", "[铁剑] 银锋铁剑 · 剑术", Color("#3b648f"), ["whirlwind_slash", "keen_edge", "sword_wave"]],
		["bow", "[长弓] 风语长弓 · 风矢", Color("#46753b"), ["multishot", "swift_wind", "piercing_sun"]],
		["axe", "[手斧] 林务手斧 · 狂林", Color("#8c4d2e"), ["timber_cleave", "lumberjack_vigor", "throwing_axe"]],
		["pick", "[矿镐] 旅人矿镐 · 碎岩", Color("#735a30"), ["earth_shatter", "ore_prospector", "meteor_strike"]],
		["common", "[通用] 守林灵动", Color("#3a705b"), ["backflip_shot", "nimble_leap", "nature_heal"]],
		["common", "[通用] 旅人财富", Color("#7a622e"), ["treasure_sense", "bounty_hunter"]]
	]

	var shown_branches: Array = []
	for br in all_branches:
		if _talent_filter == "all" or String(br[0]) == _talent_filter:
			shown_branches.append(br)

	var grid := GridContainer.new()
	grid.columns = 1 if (_is_narrow_viewport() or shown_branches.size() <= 1) else 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	for br in shown_branches:
		var b_panel := _card(Color(0.93, 0.88, 0.76, 0.94))
		b_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bv := VBoxContainer.new()
		bv.add_theme_constant_override("separation", 6)
		bv.add_child(_lbl(String(br[1]), 14, br[2] as Color))

		var nodes_box: BoxContainer
		if not _is_narrow_viewport() and _talent_filter != "all" and shown_branches.size() == 1:
			nodes_box = HBoxContainer.new()
		else:
			nodes_box = VBoxContainer.new()
		nodes_box.add_theme_constant_override("separation", 6)
		nodes_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		for tid in br[3]:
			var info: Dictionary = GameState.TALENT_DB[tid]
			var unlocked := GameState.has_talent(tid)
			var can_learn := GameState.can_unlock_talent(tid)
			var node_c := _card(Color("#dff0cc") if unlocked else Color("#faf5e6"))
			node_c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var nv := VBoxContainer.new()
			nv.add_theme_constant_override("separation", 3)
			var skill_key := String(info["skill_key"])
			var skill_tag := " [%s技能]" % skill_key if skill_key != "" else " [被动]"
			nv.add_child(_lbl("%s%s" % [String(info["name"]), skill_tag], 13, Color("#295c2d") if unlocked else Color("#3c2b18")))
			nv.add_child(_lbl(String(info["desc"]), 11, Color("#5f4e39")))
			var btn := Button.new()
			btn.focus_mode = Control.FOCUS_NONE
			btn.add_theme_font_size_override("font_size", 11)
			if unlocked:
				btn.text = "已掌握"
				btn.disabled = true
			elif can_learn:
				btn.text = "消耗 1 天赋点解锁"
				var id_copy: String = tid
				btn.pressed.connect(func():
					AudioSynth.play_level_up()
					GameState.unlock_talent(id_copy)
					_rebuild()
				)
			else:
				btn.text = "需前置天赋或天赋点"
				btn.disabled = true
			nv.add_child(btn)
			node_c.add_child(nv)
			nodes_box.add_child(node_c)

		bv.add_child(nodes_box)
		b_panel.add_child(bv)
		grid.add_child(b_panel)

	_body.add_child(grid)


# --- Esc: Settings, Graphics & Local Save/Load ---
func _build_settings() -> void:
	_title_lbl.text = "系统设置与本地存档 [Esc]"

	var save_card := _card()
	var sv := HFlowContainer.new()
	sv.add_theme_constant_override("h_separation", 8)
	sv.add_theme_constant_override("v_separation", 6)
	var b_save := Button.new()
	b_save.text = "立即保存存档 (JSON)"
	b_save.focus_mode = Control.FOCUS_NONE
	b_save.pressed.connect(func():
		AudioSynth.play_ui_click()
		save_game_requested.emit()
		_rebuild()
	)
	var b_load := Button.new()
	b_load.text = "读取上次存档"
	b_load.focus_mode = Control.FOCUS_NONE
	b_load.disabled = not GameState.has_save_file()
	b_load.pressed.connect(func():
		AudioSynth.play_ui_click()
		load_game_requested.emit()
		close_panel()
	)
	var b_new := Button.new()
	b_new.text = "重新开始新冒险"
	b_new.focus_mode = Control.FOCUS_NONE
	b_new.pressed.connect(func():
		AudioSynth.play_ui_click()
		new_game_requested.emit()
		close_panel()
	)
	sv.add_child(b_save)
	sv.add_child(b_load)
	sv.add_child(b_new)
	save_card.add_child(sv)
	_body.add_child(save_card)

	# Graphics & Performance Settings Card (Grass Density High/Medium/Low + Shadows Toggle)
	var gfx_card := _card(Color("#eef5df"))
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 6)
	gv.add_child(_lbl("画质与性能（设置独立保存，新游戏不会重置）", 14, Color("#2f5426")))
	var gflow := HFlowContainer.new()
	gflow.add_theme_constant_override("h_separation", 8)
	gflow.add_theme_constant_override("v_separation", 6)
	gflow.add_child(_lbl("草海密度：", 13, Color("#3a4f2f")))
	for entry in [["high", "高"], ["medium", "中"], ["low", "低"]]:
		var key_d: String = entry[0]
		var lbl_d: String = entry[1]
		var db := Button.new()
		db.text = lbl_d
		db.focus_mode = Control.FOCUS_NONE
		db.custom_minimum_size = Vector2(52, 30)
		if GameState.graphics_grass_density == key_d:
			db.add_theme_stylebox_override("normal", UiTheme.make_box(Color("#4c6e3b"), Color("#e8d376"), 6, 2, 10, 4))
			db.add_theme_color_override("font_color", Color("#fff9e8"))
		else:
			db.add_theme_stylebox_override("normal", UiTheme.make_box(Color("#e8dcc0"), Color("#9e865c"), 6, 1, 10, 4))
			db.add_theme_color_override("font_color", Color("#47331a"))
		var key_copy := key_d
		db.pressed.connect(func():
			AudioSynth.play_ui_click()
			GameState.set_grass_density(key_copy)
			_rebuild()
		)
		gflow.add_child(db)

	var b_shadow := Button.new()
	b_shadow.text = "实时阴影：开" if GameState.graphics_shadows_enabled else "实时阴影：关"
	b_shadow.focus_mode = Control.FOCUS_NONE
	b_shadow.pressed.connect(func():
		AudioSynth.play_ui_click()
		GameState.set_shadows_enabled(not GameState.graphics_shadows_enabled)
		_rebuild()
	)
	gflow.add_child(b_shadow)
	gv.add_child(gflow)
	gfx_card.add_child(gv)
	_body.add_child(gfx_card)

	var audio_card := _card()
	var av := HFlowContainer.new()
	av.add_theme_constant_override("h_separation", 10)
	av.add_theme_constant_override("v_separation", 6)
	var b_bgm := Button.new()
	b_bgm.text = "背景音乐：开" if AudioSynth.bgm_enabled else "背景音乐：关"
	b_bgm.focus_mode = Control.FOCUS_NONE
	b_bgm.pressed.connect(func():
		AudioSynth.set_bgm_enabled(not AudioSynth.bgm_enabled)
		GameState.save_user_settings()
		_rebuild()
	)
	var b_mute := Button.new()
	b_mute.text = "全部静音：关" if not AudioSynth.muted else "全部静音：开"
	b_mute.focus_mode = Control.FOCUS_NONE
	b_mute.pressed.connect(func():
		AudioSynth.set_muted(not AudioSynth.muted)
		GameState.save_user_settings()
		_rebuild()
	)
	var b_time := Button.new()
	b_time.text = "切换时段 (清晨→午后→傍晚)"
	b_time.focus_mode = Control.FOCUS_NONE
	b_time.pressed.connect(func():
		GameState.time_hours = 14.0 if GameState.time_hours < 13.5 else (19.5 if GameState.time_hours < 19.0 else 7.5)
		GameState.time_changed.emit()
		AudioSynth.play_ui_click()
	)
	av.add_child(b_bgm)
	av.add_child(b_mute)
	av.add_child(b_time)
	audio_card.add_child(av)
	_body.add_child(audio_card)

	var help_card := _card()
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 4)
	hv.add_child(_lbl("键鼠操作指南", 15, Color("#4a3319")))
	hv.add_child(_lbl("● WASD：360° 自由移动（独立于瞄准，可边退边射风筝怪物）｜ Shift：短距冲刺", 13))
	hv.add_child(_lbl("● 鼠标左键：普通射击 / 近战挥砍与采集（箭矢会被树干、岩石、花篱与房屋阻挡并插在表面）", 13))
	hv.add_child(_lbl("● 鼠标右键：蓄力风箭 / 与城镇 NPC 和设施交互 ｜ Space：抛物线跳跃（跳射可越过低矮花篱）", 13))
	hv.add_child(_lbl("● 1~4：切换铁剑 / 风语长弓 / 伐木斧 / 矿镐 ｜ Q / R：随武器切换专属天赋技能 ｜ E / G：通用技能", 13))
	hv.add_child(_lbl("● I 背包 ｜ C 角色 ｜ M 大地图 ｜ L 委托 ｜ N 武器天赋树（支持免费重置）｜ F 红药 ｜ Esc 设置", 13))
	help_card.add_child(hv)
	_body.add_child(help_card)


# --- Town Modals ---
func _build_town_board() -> void:
	_title_lbl.text = "伊尔薇亚小镇 · 委托公告板"
	_body.add_child(_lbl("这里张贴着可选区域委托与小镇守护悬赏。闲暇时接取或交付素材，可领取额外经验与金币！", 13, Color("#594731")))

	var board_ids := ["clear_slimes", "collect_stingers", "find_bee_crystals", "clear_woodland_boss"]
	for qid in board_ids:
		var tpl: Dictionary = GameState.QUEST_TEMPLATES[qid]
		var c := _card()
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 10)
		row.add_theme_constant_override("v_separation", 6)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_child(_lbl("[可选委托] %s  （奖励：经验 +%d，金币 +%d）" % [String(tpl["title"]), int(tpl["reward_xp"]), int(tpl["reward_gold"])], 15))
		vb.add_child(_lbl(String(tpl["desc"]), 12, Color("#63513a")))
		row.add_child(vb)

		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		if GameState.completed_quests.has(qid):
			btn.text = "已完成"
			btn.disabled = true
		elif GameState.is_quest_ready_to_turn_in(qid):
			btn.text = "★ 交付领奖"
			var qcopy: String = qid
			btn.pressed.connect(func():
				GameState.complete_quest(qcopy)
				_rebuild()
			)
		elif GameState.active_quests.has(qid):
			var prog := int(GameState.active_quests[qid]["progress"])
			btn.text = "进行中 %d/%d" % [prog, int(tpl["required"])]
			btn.disabled = true
		else:
			btn.text = "接取委托"
			var qcopy: String = qid
			btn.pressed.connect(func():
				AudioSynth.play_ui_click()
				GameState.accept_quest(qcopy)
				_rebuild()
			)
		row.add_child(btn)
		c.add_child(row)
		_body.add_child(c)


func _format_quest_rewards(tpl: Dictionary) -> String:
	var parts: Array[String] = []
	var rxp := int(tpl.get("reward_xp", 0))
	var rgold := int(tpl.get("reward_gold", 0))
	if rxp > 0: parts.append("经验 +%d" % rxp)
	if rgold > 0: parts.append("金币 +%d" % rgold)
	var rew: Dictionary = tpl.get("rewards", {}) if typeof(tpl.get("rewards", null)) == TYPE_DICTIONARY else {}
	for ri_v in rew.get("items", []):
		if typeof(ri_v) == TYPE_DICTIONARY:
			var ri: Dictionary = ri_v as Dictionary
			var iid := String(ri.get("item_id", ""))
			var iname := String(GameState.ITEM_DB.get(iid, {"name": iid})["name"])
			parts.append("%s ×%d" % [iname, int(ri.get("count", 1))])
	var aff: Dictionary = rew.get("affection", {}) if typeof(rew.get("affection", null)) == TYPE_DICTIONARY else {}
	for nk in aff.keys():
		parts.append("%s好感 +%d" % [GameState.get_npc_display_name(String(nk)), int(aff[nk])])
	return " ｜ ".join(parts)


func _append_npc_quest_section(raw_npc_id: String) -> void:
	# Opening dialogue with an NPC immediately advances any matching "talk" objective (e.g. showing bee_crystal to Selena)
	GameState.notify_quest_event("talk", raw_npc_id)
	var qmap := GameState.get_npc_quests(raw_npc_id)

	for qid in qmap["turn_in"]:
		var tpl: Dictionary = GameState.QUEST_TEMPLATES[qid]
		var dlgs: Dictionary = tpl.get("dialogues", {})
		var c := _card(Color("#e2f2d2"))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		var qtag := "主线" if String(tpl.get("kind", "")) == "main" else "支线"
		vb.add_child(_lbl("★ [%s可交付] %s" % [qtag, String(tpl["title"])], 15, Color("#24592b")))
		var comp_txt := String(dlgs.get("on_complete", ""))
		if comp_txt != "":
			vb.add_child(_lbl("“%s”" % comp_txt, 13, Color("#3a4d32")))
		var rew_txt := _format_quest_rewards(tpl)
		if rew_txt != "":
			vb.add_child(_lbl("任务奖励：%s" % rew_txt, 12, Color("#3f6e33")))
		var btn := Button.new()
		btn.text = "★ 交付任务领取奖励"
		btn.focus_mode = Control.FOCUS_NONE
		var qcopy: String = qid
		btn.pressed.connect(func():
			GameState.complete_quest(qcopy)
			_rebuild()
		)
		vb.add_child(btn)
		c.add_child(vb)
		_body.add_child(c)

	for qid in qmap["available"]:
		var tpl: Dictionary = GameState.QUEST_TEMPLATES[qid]
		var dlgs: Dictionary = tpl.get("dialogues", {})
		var c := _card(Color("#e4f3ef"))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		var qtag := "主线剧情" if String(tpl.get("kind", "")) == "main" else "支线事件"
		vb.add_child(_lbl("◆ [%s] %s" % [qtag, String(tpl["title"])], 15, Color("#1c524a")))
		var acc_txt := String(dlgs.get("on_accept", ""))
		if acc_txt != "":
			vb.add_child(_lbl("“%s”" % acc_txt, 13, Color("#2f4a45")))
		vb.add_child(_lbl("目标：%s" % String(tpl.get("desc", "")), 12, Color("#49635d")))
		var rew_txt := _format_quest_rewards(tpl)
		if rew_txt != "":
			vb.add_child(_lbl("预计奖励：%s" % rew_txt, 12, Color("#3c6e46")))
		var btn := Button.new()
		btn.text = "◆ 接取任务"
		btn.focus_mode = Control.FOCUS_NONE
		var qcopy: String = qid
		btn.pressed.connect(func():
			AudioSynth.play_ui_click()
			GameState.accept_quest(qcopy)
			_rebuild()
		)
		vb.add_child(btn)
		c.add_child(vb)
		_body.add_child(c)

	for qid in qmap["in_progress"]:
		var tpl: Dictionary = GameState.QUEST_TEMPLATES[qid]
		var q: Dictionary = GameState.active_quests[qid]
		var dlgs: Dictionary = tpl.get("dialogues", {})
		var c := _card(Color("#f4ead4"))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		vb.add_child(_lbl("· [进行中] %s" % String(tpl["title"]), 14, Color("#634922")))
		var prog_txt := String(dlgs.get("in_progress", ""))
		if prog_txt != "":
			vb.add_child(_lbl("“%s”" % prog_txt, 12, Color("#5c4a32")))
		if tpl.has("objectives") and typeof(tpl["objectives"]) == TYPE_ARRAY:
			var objs: Array = tpl["objectives"]
			var prog_arr: Array = q.get("obj_progress", [])
			for i in objs.size():
				var obj: Dictionary = objs[i] as Dictionary
				var cur := int(prog_arr[i]) if i < prog_arr.size() else 0
				var need := maxi(1, int(obj.get("count", 1)))
				var mark := "●" if cur >= need else "○"
				var req_item := String(obj.get("required_item", ""))
				var hint := ""
				if req_item != "" and String(obj.get("type", "")) != "craft_infuse" and String(obj.get("type", "")) != "pet_feed" and GameState.get_item_count(req_item) < 1:
					var iname := String(GameState.ITEM_DB.get(req_item, {"name": req_item})["name"])
					hint = "（需携带「%s」）" % iname
				vb.add_child(_lbl("  %s %s (%d/%d)%s" % [mark, String(obj.get("desc", "")), cur, need, hint], 12, Color("#3b6637") if cur >= need else Color("#6e573b")))
		c.add_child(vb)
		_body.add_child(c)


func _append_npc_social_section(raw_npc_id: String) -> void:
	var cid := GameState.canonical_npc_id(raw_npc_id)
	var dname := GameState.get_npc_display_name(cid)
	var aff := GameState.get_affection(cid)
	var rank := GameState.get_affection_rank(cid)
	var can_chat := GameState.can_chat_npc_today(cid)
	var can_gift := GameState.can_gift_npc_today(cid)

	var scard := _card(Color("#fbf2e3"))
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 8)

	var top_row := HFlowContainer.new()
	top_row.add_theme_constant_override("h_separation", 10)
	top_row.add_theme_constant_override("v_separation", 6)
	var status_lbl := _lbl("好感度：%d（%s）   ｜   今日闲聊：%s   ｜   今日赠礼：%s" % [
		aff, rank, "可进行 (+5)" if can_chat else "已完成", "可赠送" if can_gift else "已完成"
	], 14, Color("#6e3535"))
	status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(status_lbl)

	var chat_btn := Button.new()
	chat_btn.text = "每日闲聊 (+5 好感)" if can_chat else "今日已闲聊"
	chat_btn.focus_mode = Control.FOCUS_NONE
	chat_btn.disabled = not can_chat
	var cid_copy := cid
	chat_btn.pressed.connect(func():
		var res := GameState.chat_with_npc(cid_copy)
		if bool(res.get("ok", false)):
			set_social_feedback(cid_copy, "每日闲聊 · 好感度 +5", String(res.get("line", "")), Color("#eef6e4"), false)
		_rebuild()
	)
	top_row.add_child(chat_btn)
	sv.add_child(top_row)

	if _social_feedback.has(cid):
		var fb: Dictionary = _social_feedback[cid]
		var loved_fb := bool(fb.get("loved", false))
		var fb_card := _card(Color("#fff1df"), Color("#d4745a"), 2) if loved_fb else _card(fb.get("bg", Color("#fff5da")) as Color)
		var fv := VBoxContainer.new()
		fv.add_theme_constant_override("separation", 3)
		fv.add_child(_lbl(String(fb.get("tag", "")), 13, Color("#a63c2e") if loved_fb else Color("#4c3318")))
		fv.add_child(_lbl("“%s”" % String(fb.get("line", "")), 13, Color("#3a2a16")))
		fb_card.add_child(fv)
		sv.add_child(fb_card)

	var hint_txt := GameState.get_npc_gift_hint(cid)
	if hint_txt != "":
		var hint_card := _card(Color("#f7ebd2"), Color("#c99d56"), 1)
		hint_card.add_child(_lbl("喜好线索：" + hint_txt, 12, Color("#6e491c")))
		sv.add_child(hint_card)

	# Daily Gift Selector (strictly filtered via GameState.get_giftable_inventory_items()!)
	if can_gift:
		var giftables := GameState.get_giftable_inventory_items()
		sv.add_child(_lbl("每日赠礼（最爱 +20 ｜ 喜欢 +10 ｜ 普通 +5 ｜ 不喜欢 -5；关键道具/任务物品/元素灵石已自动保护）：", 12, Color("#5e4830")))
		if giftables.is_empty():
			sv.add_child(_lbl("当前背包中暂无可赠送的普通物品（采摘林间甜莓、农园作物、素材或烘焙甜莓派后即可赠礼）。", 12, Color("#7a6449")))
		else:
			var flow := HFlowContainer.new()
			flow.add_theme_constant_override("h_separation", 6)
			flow.add_theme_constant_override("v_separation", 6)
			for iid in giftables:
				var qty := GameState.get_item_count(iid)
				var info: Dictionary = GameState.ITEM_DB.get(iid, {"name": iid, "desc": ""})
				var gb := Button.new()
				gb.text = "赠礼 · %s ×%d" % [String(info.get("name", iid)), qty]
				gb.focus_mode = Control.FOCUS_NONE
				gb.add_theme_font_size_override("font_size", 12)
				gb.tooltip_text = "赠送「%s」给 %s\n%s" % [String(info.get("name", iid)), dname, String(info.get("desc", ""))]
				var iid_copy := iid
				gb.pressed.connect(func():
					var res := GameState.give_gift_to_npc(cid_copy, iid_copy)
					if bool(res.get("ok", false)):
						var dlt := int(res.get("delta", 0))
						var stxt := "+%d" % dlt if dlt >= 0 else "%d" % dlt
						var is_loved := (String(res.get("tier", "")) == "loved")
						var bg := Color("#fff1df") if is_loved else (Color("#e8f5df") if dlt > 0 else Color("#f7e3de"))
						var tag_txt := "★ 最爱礼物反馈（好感 +20）" if is_loved else ("赠礼反馈（%s %s 好感）" % [String(res.get("label", "")), stxt])
						set_social_feedback(cid_copy, tag_txt, String(res.get("line", "")), bg, is_loved)
					_rebuild()
				)
				flow.add_child(gb)
			sv.add_child(flow)
	else:
		sv.add_child(_lbl("今日已向 %s 赠送过礼物，明天清晨或篝火休整后可再次赠礼。" % dname, 12, Color("#566e46")))

	# Romanceable reservation strictly limited to Lilian / Selena / Freya (romanceable: true)
	if GameState.is_npc_romanceable(cid):
		sv.add_child(_lbl("· 羁绊预留：约会与告白事件已为可攻略伙伴「%s」预留，敬请期待后续章节。" % dname, 11, Color("#8c4d66")))

	scard.add_child(sv)
	_body.add_child(scard)


func _append_pet_companion_section() -> void:
	var has_fox := GameState.has_pet(GameState.PET_WIND_FOX_ID)
	var deployed := GameState.is_pet_deployed()
	var treat_cnt := GameState.get_item_count("pet_treat_berry")

	var pcard := _card(Color("#e8f5f1") if has_fox else Color("#f4efe2"))
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 7)

	if not has_fox:
		var feeds := GameState.get_well_fox_feeds()
		pv.add_child(_lbl("随行宠物伙伴 · 幼年风铃狐（尚未收养 ｜ 井边喂食进度：%d / 2）" % feeds, 14, Color("#24594f")))
		pv.add_child(_lbl("提示：前往广场中央「青苔古石井」，在井边甜莓丛直接拾取 2 颗甜莓喂食幼年风铃狐即可收养！", 12, Color("#4d635d")))
		var buy_row := HFlowContainer.new()
		buy_row.add_theme_constant_override("h_separation", 8)
		buy_row.add_theme_constant_override("v_separation", 6)
		var buy_b := _make_guarded_buy_button("buy_pet_treat", "购买甜莓宠物饼干 (18币)", 18, func(): GameState.buy_pet_treat(1))
		buy_row.add_child(buy_b)
		buy_row.add_child(_lbl("当前持有饼干 ×%d" % treat_cnt, 12, Color("#566b64")))
		pv.add_child(buy_row)
	else:
		var aff := GameState.get_pet_affection(GameState.PET_WIND_FOX_ID)
		var can_pet := GameState.can_pet_companion_today()
		var state_txt := "随行出战中" if deployed else "营地休息中"
		pv.add_child(_lbl("随行伙伴：幼年风铃狐   ｜   亲密度：%d   ｜   状态：%s" % [aff, state_txt], 15, Color("#1d544b")))
		pv.add_child(_lbl("随行增益：磁吸拾取半径 %.1f 米（风铃狐加成 +%.1f 米）｜ 主动叼回范围：%.1f 米（支持跟随上下南北拱桥）" % [
			GameState.get_pickup_radius(), GameState.get_pet_pickup_bonus(), GameState.get_pet_fetch_radius()
		], 12, Color("#355e57")))

		var btn_row := HFlowContainer.new()
		btn_row.add_theme_constant_override("h_separation", 8)
		btn_row.add_theme_constant_override("v_separation", 6)

		var pet_btn := Button.new()
		pet_btn.text = "每日抚摸 (+5 亲密)" if can_pet else "今日已抚摸"
		pet_btn.focus_mode = Control.FOCUS_NONE
		pet_btn.disabled = not can_pet
		pet_btn.pressed.connect(func():
			if GameState.pet_companion_daily():
				pet_interacted.emit()
			_rebuild()
		)
		btn_row.add_child(pet_btn)

		var feed_btn := Button.new()
		feed_btn.text = "喂甜莓宠物饼干 (+15 亲密 ｜ 持有 ×%d)" % treat_cnt
		feed_btn.focus_mode = Control.FOCUS_NONE
		feed_btn.disabled = treat_cnt < 1
		feed_btn.pressed.connect(func():
			if GameState.feed_pet_treat():
				pet_interacted.emit()
			_rebuild()
		)
		btn_row.add_child(feed_btn)

		var buy_btn := _make_guarded_buy_button("buy_pet_treat", "购买甜莓宠物饼干 (18币)", 18, func(): GameState.buy_pet_treat(1))
		btn_row.add_child(buy_btn)

		var toggle_btn := Button.new()
		toggle_btn.text = "切换为休息" if deployed else "召唤随行出战"
		toggle_btn.focus_mode = Control.FOCUS_NONE
		toggle_btn.pressed.connect(func():
			AudioSynth.play_ui_click()
			GameState.set_pet_deployed(not deployed)
			pet_interacted.emit()
			_rebuild()
		)
		btn_row.add_child(toggle_btn)

		pv.add_child(btn_row)

	pcard.add_child(pv)
	_body.add_child(pcard)


func _build_farm_garden() -> void:
	var unlocked_cnt := GameState.get_unlocked_farm_plot_count()
	var berry_seeds := GameState.get_item_count("sweet_berry_seed")
	var melon_seeds := GameState.get_item_count("jade_melon_seed")
	var ready_cnt := GameState.get_ready_farm_plot_count()
	_title_lbl.text = "暖阳农园（已解锁 %d/6 块）   ｜   第 %d 日   ｜   金币：%d" % [unlocked_cnt, GameState.day, GameState.gold]

	# Top Quick Action Toolbar
	var bar_card := _card(Color("#edf5df"))
	var bar_v := VBoxContainer.new()
	bar_v.add_theme_constant_override("separation", 6)
	bar_v.add_child(_lbl("种子库存：甜莓种子 ×%d（1天产3~4甜莓）   ｜   翡翠藤瓜种子 ×%d（3天产1~2翡翠藤瓜）   ｜   成熟待收：%d 块" % [
		berry_seeds, melon_seeds, ready_cnt
	], 13, Color("#2f5426")))

	var act_row := HFlowContainer.new()
	act_row.add_theme_constant_override("h_separation", 10)
	act_row.add_theme_constant_override("v_separation", 6)
	var b_water_all := Button.new()
	b_water_all.text = "一键浇水"
	b_water_all.focus_mode = Control.FOCUS_NONE
	b_water_all.pressed.connect(func():
		GameState.water_all_farm_plots()
		_rebuild()
	)
	act_row.add_child(b_water_all)

	var b_harvest_all := Button.new()
	b_harvest_all.text = "一键收获 (%d)" % ready_cnt
	b_harvest_all.focus_mode = Control.FOCUS_NONE
	b_harvest_all.disabled = ready_cnt <= 0
	b_harvest_all.pressed.connect(func():
		GameState.harvest_all_farm_plots()
		_rebuild()
	)
	act_row.add_child(b_harvest_all)

	var b_shop := Button.new()
	b_shop.text = "莉莉安种子铺 & 烘焙"
	b_shop.focus_mode = Control.FOCUS_NONE
	b_shop.pressed.connect(func():
		AudioSynth.play_ui_click()
		open_panel("lilian")
	)
	act_row.add_child(b_shop)
	bar_v.add_child(act_row)
	bar_card.add_child(bar_v)
	_body.add_child(bar_card)

	# Responsive Raised Planter Plot Grid
	var grid := GridContainer.new()
	grid.columns = 2 if _is_narrow_viewport() else 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	for idx in 6:
		var unlocked := GameState.is_farm_plot_unlocked(idx)
		var plot: Dictionary = GameState.farm_plots[idx] if idx < GameState.farm_plots.size() else {}
		var sid := String(plot.get("seed_id", ""))
		var days_g := int(plot.get("days_grown", 0))
		var watered := bool(plot.get("watered_today", false))
		var ready := bool(plot.get("ready", false))

		var bg := Color("#ebe3d3")
		if not unlocked:
			bg = Color("#dfd8cb")
		elif ready:
			bg = Color("#dff2c8")
		elif sid != "" and watered:
			bg = Color("#e0eff5")
		elif sid != "":
			bg = Color("#f6edd8")

		var pc := _card(bg)
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", 5)

		var plot_title := "1 号体验田" if idx == 0 else "%d 号菜畦" % (idx + 1)
		if not unlocked:
			pv.add_child(_lbl("[未解锁] %s" % plot_title, 14, Color("#6b5f50")))
			pv.add_child(_lbl("完成主线《停转的暖橙风车》后解锁全部 6 块菜畦。", 11, Color("#7d705e")))
		elif sid == "":
			pv.add_child(_lbl("● %s · 空土" % plot_title, 14, Color("#4c351e")))
			pv.add_child(_lbl("土壤松软，可以立即播种！", 11, Color("#6b5539")))
			var b1 := Button.new()
			b1.text = "播甜莓种子 (×%d)" % berry_seeds
			b1.focus_mode = Control.FOCUS_NONE
			b1.add_theme_font_size_override("font_size", 12)
			b1.disabled = berry_seeds < 1
			var idx_copy := idx
			b1.pressed.connect(func():
				GameState.plant_farm_plot(idx_copy, "sweet_berry_seed")
				_rebuild()
			)
			pv.add_child(b1)

			var b2 := Button.new()
			b2.text = "播翡翠藤瓜 (×%d)" % melon_seeds
			b2.focus_mode = Control.FOCUS_NONE
			b2.add_theme_font_size_override("font_size", 12)
			b2.disabled = melon_seeds < 1
			b2.pressed.connect(func():
				GameState.plant_farm_plot(idx_copy, "jade_melon_seed")
				_rebuild()
			)
			pv.add_child(b2)
		elif ready:
			var crop_name := "翡翠藤瓜" if sid == "jade_melon_seed" else "林间甜莓"
			pv.add_child(_lbl("★ %s · %s" % [plot_title, crop_name], 14, Color("#225c28")))
			pv.add_child(_lbl("已成熟挂果！快趁新鲜采收吧！", 12, Color("#2f6e34")))
			var hb := Button.new()
			hb.text = "立即收获"
			hb.focus_mode = Control.FOCUS_NONE
			var idx_copy := idx
			hb.pressed.connect(func():
				GameState.harvest_farm_plot(idx_copy)
				_rebuild()
			)
			pv.add_child(hb)
		else:
			var seed_name := String(GameState.ITEM_DB.get(sid, {"name": sid}).get("name", sid))
			var need_d := GameState.get_seed_grow_days(sid)
			var stage_txt := "嫩绿幼苗" if days_g >= 1 else ("湿润种芽" if watered else "刚播干土")
			pv.add_child(_lbl("◆ %s · %s" % [plot_title, seed_name], 14, Color("#2c4f35")))
			pv.add_child(_lbl("生长：%d / %d 天（%s）" % [days_g, need_d, stage_txt], 12, Color("#486145")))
			pv.add_child(_lbl("今日已浇水（湿土）" if watered else "今日尚未浇水", 11, Color("#246885") if watered else Color("#8a5d29")))
			var wb := Button.new()
			wb.text = "今日已浇水" if watered else "浇水"
			wb.focus_mode = Control.FOCUS_NONE
			wb.disabled = watered
			var idx_copy := idx
			wb.pressed.connect(func():
				GameState.water_farm_plot(idx_copy)
				_rebuild()
			)
			pv.add_child(wb)

		pc.add_child(pv)
		grid.add_child(pc)

	_body.add_child(grid)
	_body.add_child(_lbl("提示：浇水后在广场篝火休整至次日 07:00，或自然跨过 24:00 均会推进 1 天生长，并同步刷新 3D 菜畦模型！", 12, Color("#5e4d36")))


func _build_well_fox() -> void:
	_title_lbl.text = "古石井旁的幼年风铃狐"
	var has_fox := GameState.has_pet(GameState.PET_WIND_FOX_ID)
	var feeds := GameState.get_well_fox_feeds()
	var berries := GameState.get_item_count("berry")

	var c := _card(Color("#e9f6f2") if has_fox else Color("#faf2e0"))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)

	if has_fox:
		vb.add_child(_lbl("★ 小家伙已经认你为主人，正欢快地跟在你身旁！", 15, Color("#1f594c")))
		vb.add_child(_lbl("幼年风铃狐会随你自由穿梭小镇与双拱桥，扩大地面战利品拾取半径并主动跑去叼回掉落物。", 13, Color("#3a5951")))
		vb.add_child(_lbl("可随时在芙蕾雅弹窗或按 [C] 打开角色面板，对它进行每日抚摸、投喂饼干或切换出战/休息。", 12, Color("#4b635c")))
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 8)
		var b_char := Button.new()
		b_char.text = "打开 [C] 角色与伙伴面板"
		b_char.focus_mode = Control.FOCUS_NONE
		b_char.pressed.connect(func():
			AudioSynth.play_ui_click()
			open_panel("character")
		)
		row.add_child(b_char)
		vb.add_child(row)
	else:
		vb.add_child(_lbl("一只脖颈系着青碧风带与小金铃的毛茸茸幼狐，正好奇地嗅着古石井边的微风。", 14, Color("#3e2d1a")))
		vb.add_child(_lbl("安抚进度：%d / 2 颗林间甜莓   ｜   当前持有林间甜莓：×%d" % [feeds, berries], 14, Color("#245c4c")))
		vb.add_child(_lbl("（可在古石井东侧甜莓丛直接拾取 2 颗林间甜莓！与主线《古井旁的毛球》进度互通，绝不会重复扣减甜莓。）", 12, Color("#66533b")))
		var feed_btn := Button.new()
		feed_btn.text = "喂食 1 颗林间甜莓 (%d/2)" % feeds if berries >= 1 else "缺少林间甜莓（可在井畔甜莓丛直接拾取）"
		feed_btn.focus_mode = Control.FOCUS_NONE
		feed_btn.disabled = berries < 1
		feed_btn.pressed.connect(func():
			var res := GameState.feed_well_fox()
			if bool(res.get("ok", false)):
				pet_interacted.emit()
			if visible and not bool(res.get("adopted", false)):
				_rebuild()
		)
		vb.add_child(feed_btn)

	c.add_child(vb)
	_body.add_child(c)


func _build_town_shop() -> void:
	_title_lbl.text = "铁匠巴顿 & 杂货铺   ｜   持有金币：%d   ｜   好感：%d（%s）" % [
		GameState.gold, GameState.get_affection("barton"), GameState.get_affection_rank("barton")
	]
	_append_npc_quest_section("shop")
	_append_npc_social_section("barton")

	# 1. Existing +0..+5 Blacksmith Upgrade Card (preserved 100%)
	var up_card := _card(Color("#f7eccd"))
	var up_row := HFlowContainer.new()
	up_row.add_theme_constant_override("h_separation", 10)
	up_row.add_theme_constant_override("v_separation", 6)
	var uv := VBoxContainer.new()
	uv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var next_lv := GameState.weapon_upgrade + 1
	var crystal_cost := 1 + int(GameState.weapon_upgrade / 2)
	var gold_cost := 18 + GameState.weapon_upgrade * 14
	uv.add_child(_lbl("武器锻造强化（当前 +%d → +%d，攻击 +4）" % [GameState.weapon_upgrade, mini(5, next_lv)], 15))
	uv.add_child(_lbl("所需：野蜂的结晶 ×%d（持有 %d） + 金币 %d" % [crystal_cost, GameState.get_item_count("bee_crystal"), gold_cost], 12, Color("#664f33")))
	up_row.add_child(uv)
	var up_btn := Button.new()
	up_btn.text = "已满级" if GameState.weapon_upgrade >= 5 else "强化武器"
	up_btn.focus_mode = Control.FOCUS_NONE
	up_btn.disabled = GameState.weapon_upgrade >= 5
	up_btn.pressed.connect(func():
		GameState.upgrade_weapons()
		_rebuild()
	)
	up_row.add_child(up_btn)
	up_card.add_child(up_row)
	_body.add_child(up_card)

	# 2. v0.6.0 Elemental Infusion Slot Card (reusable gems, coexists with +5 upgrade!)
	var inf_card := _card(Color("#e8f4f1"))
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 6)
	iv.add_child(_lbl("◆ 元素灵石附魔槽（与 +5 强化独立共存，灵石解锁后可自由反复切换）", 14, Color("#1b544d")))
	iv.add_child(_lbl("五属性相克：风 → 木 → 水 → 火 → 冰 → 风（克制 1.5× 伤害 ｜ 同属性或被克 0.6×）", 12, Color("#3a635d")))

	# Forge Element Gem rows (always show wind gem recipe if not yet unlocked, plus any element whose core the player owns)
	var forge_elems: Array[String] = []
	for e_v in GameState.ELEMENT_SYSTEM.get("elements", ["wind", "wood", "water", "fire", "ice"]):
		var elem := String(e_v)
		if GameState.is_element_unlocked(elem):
			continue
		if elem == "wind" or GameState.get_item_count("%s_core" % elem) > 0:
			forge_elems.append(elem)
	for elem in forge_elems:
		var core_id := "%s_core" % elem
		var core_name := String(GameState.ITEM_DB.get(core_id, {"name": core_id})["name"])
		var elbl := GameState.get_element_label(elem)
		var frow := HFlowContainer.new()
		frow.add_theme_constant_override("h_separation", 8)
		frow.add_theme_constant_override("v_separation", 6)
		var flbl := _lbl("锻造「%s之灵石」：需 %s ×1（持有 %d） + 原铁矿石 ×3（持有 %d）" % [
			elbl, core_name, GameState.get_item_count(core_id), GameState.get_item_count("ore_chunk")
		], 12, Color("#2b4f4a"))
		flbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		frow.add_child(flbl)
		var fbtn := Button.new()
		fbtn.text = "锻造%s灵石" % elbl
		fbtn.focus_mode = Control.FOCUS_NONE
		var ecopy: String = elem
		fbtn.pressed.connect(func():
			GameState.craft_element_gem(ecopy)
			_rebuild()
		)
		frow.add_child(fbtn)
		iv.add_child(frow)

	var unlocked_elems := GameState.get_unlocked_element_list()
	if unlocked_elems.is_empty():
		iv.add_child(_lbl("提示：击败元素精英怪获取「核心」后在此锻造灵石，即可为四把武器分别镶嵌属性！", 12, Color("#56706a")))
	else:
		for slot in [1, 2, 3, 4]:
			var winfo: Dictionary = GameState.WEAPON_SLOTS[slot]
			var cur_e := GameState.get_weapon_element(slot)
			var wrow := HFlowContainer.new()
			wrow.add_theme_constant_override("h_separation", 6)
			wrow.add_theme_constant_override("v_separation", 5)
			var wlbl := _lbl("[%d] %s（当前：%s）" % [slot, String(winfo["name"]), GameState.get_element_label(cur_e)], 13, Color("#244540"))
			wlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			wrow.add_child(wlbl)

			var clear_b := Button.new()
			clear_b.text = "无属性"
			clear_b.focus_mode = Control.FOCUS_NONE
			clear_b.disabled = cur_e == "none"
			var scopy: int = slot
			clear_b.pressed.connect(func():
				AudioSynth.play_ui_click()
				GameState.set_weapon_element(scopy, "none")
				_rebuild()
			)
			wrow.add_child(clear_b)

			for ue in unlocked_elems:
				var eb := Button.new()
				eb.text = "镶嵌·%s" % GameState.get_element_label(ue)
				eb.focus_mode = Control.FOCUS_NONE
				eb.disabled = cur_e == ue
				var ucopy: String = ue
				eb.pressed.connect(func():
					AudioSynth.play_level_up()
					GameState.set_weapon_element(scopy, ucopy)
					_rebuild()
				)
				wrow.add_child(eb)
			iv.add_child(wrow)

	inf_card.add_child(iv)
	_body.add_child(inf_card)

	# 3. Buy & Craft Red Potion
	var pot_card := _card()
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	pv.add_child(_lbl("活力红药水（持有 ×%d）— 按 F 恢复 45 HP" % GameState.get_item_count("red_potion"), 15))
	pv.add_child(_lbl("可直接购买（12 金币），或用 史莱姆黏液 ×2 + 4 金币现场熬制！", 12, Color("#66533b")))
	var pr := HFlowContainer.new()
	pr.add_theme_constant_override("h_separation", 10)
	pr.add_theme_constant_override("v_separation", 6)
	var buy_b := Button.new()
	buy_b.text = "购买 (12币)"
	buy_b.focus_mode = Control.FOCUS_NONE
	buy_b.pressed.connect(func():
		if GameState.spend_gold(12):
			GameState.add_item("red_potion", 1, true)
			AudioSynth.play_coin()
			_rebuild()
		else:
			GameState.toast_requested.emit("金币不足", "购买活力红药水需要 12 金币", Color(0.95, 0.5, 0.4))
	)
	var craft_b := Button.new()
	craft_b.text = "黏液合成 (2黏液+4币)"
	craft_b.focus_mode = Control.FOCUS_NONE
	craft_b.pressed.connect(func():
		GameState.craft_red_potion()
		_rebuild()
	)
	pr.add_child(buy_b)
	pr.add_child(craft_b)
	pv.add_child(pr)
	pot_card.add_child(pv)
	_body.add_child(pot_card)

	# 4. Sell Monster Materials & Harvested Crops
	_body.add_child(_lbl("出售素材与农作物换取金币", 14, Color("#4f381c")))
	var blocked_cats := ["key_item", "quest_item", "element_gem", "consumable"]
	for sid_v in GameState.inventory.keys():
		var sid := String(sid_v)
		var qty := GameState.get_item_count(sid)
		if qty <= 0 or not GameState.ITEM_DB.has(sid):
			continue
		var info: Dictionary = GameState.ITEM_DB[sid]
		var price: int = int(info.get("sell_price", 0))
		var raw_cat := String(info.get("raw_category", "material"))
		if price <= 0 or blocked_cats.has(raw_cat):
			continue
		var sc := _card()
		var sr := HFlowContainer.new()
		sr.add_theme_constant_override("h_separation", 8)
		sr.add_theme_constant_override("v_separation", 4)
		var sl := _lbl("%s ×%d  （单价 %d 金币）" % [String(info["name"]), qty, price], 14)
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sr.add_child(sl)
		var b1 := Button.new()
		b1.text = "卖 1 个 (+%d币)" % price
		b1.focus_mode = Control.FOCUS_NONE
		var id_copy: String = sid
		b1.pressed.connect(func():
			if GameState.remove_item(id_copy, 1):
				GameState.add_gold(price)
				AudioSynth.play_coin()
				_rebuild()
		)
		sr.add_child(b1)
		sc.add_child(sr)
		_body.add_child(sc)


func _build_town_mayor() -> void:
	_title_lbl.text = "镇长 艾琳 · 伊尔薇亚小镇   ｜   好感：%d（%s）" % [
		GameState.get_affection("erin"), GameState.get_affection_rank("erin")
	]
	GameState.notify_town_visited()
	_append_npc_quest_section("mayor")
	_append_npc_social_section("erin")
	var c := _card()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.add_child(_lbl("“欢迎回到伊尔薇亚，年轻的旅人！今天阳光格外柔和，先去广场中央安顿下来吧。”", 15))
	vb.add_child(_lbl("“古石井旁最近躲着一只毛茸茸的幼年风铃狐，井边甜莓丛就能直接采到 2 颗甜莓喂它。收养后再去磨坊找莉莉安种下 1 天就熟的甜莓，烤一份香喷喷的甜莓派！”", 13, Color("#594731")))
	vb.add_child(_lbl("“如果你想活动筋骨，公告板与东南花篱的野蜂悬赏都是可选的小镇守护事件，什么时候想去都可以。”", 13, Color("#594731")))
	c.add_child(vb)
	_body.add_child(c)


func _build_town_inn() -> void:
	_title_lbl.text = "旅馆老板 米拉   ｜   好感：%d（%s）" % [
		GameState.get_affection("mira"), GameState.get_affection_rank("mira")
	]
	_append_npc_quest_section("inn")
	_append_npc_social_section("mira")
	var c := _card()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.add_child(_lbl("“走累了就在广场中央的篝火旁休息吧，睡到明天清晨 07:00 就能彻底恢复精神，我们也会帮你把旅行笔记好好保存下来！”", 14))
	var b := Button.new()
	b.text = "立即在篝火旁休整过夜（推进农田生长、刷新社交并存档）"
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		GameState.rest_at_campfire()
		close_panel()
	)
	vb.add_child(b)
	c.add_child(vb)
	_body.add_child(c)


func _build_story_npc(npc_id: String) -> void:
	var info := GameState.get_npc_info(npc_id)
	var aff := GameState.get_affection(npc_id)
	var rank := GameState.get_affection_rank(npc_id)
	_title_lbl.text = "%s · %s   ｜   好感度：%d（%s）" % [String(info.get("name", npc_id)), String(info.get("title", "")), aff, rank]
	_append_npc_quest_section(npc_id)
	_append_npc_social_section(npc_id)

	var c := _card()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.add_child(_lbl("“%s”" % String(info.get("default_greeting", "你好，旅人！")), 14, Color("#3a2b1a")))

	if npc_id == "lilian":
		var ucnt := GameState.get_unlocked_farm_plot_count()
		if ucnt >= 6:
			vb.add_child(_lbl("◆ 磨坊南侧「暖阳农园」全部 6 块菜畦均已开放，随时可以播种、浇水与收获！", 12, Color("#486935")))
		else:
			vb.add_child(_lbl("◆ 磨坊南侧「暖阳农园」当前已开放 %d / 6 块体验田，完成主线《停转的暖橙风车》后开放全部 6 块！" % ucnt, 12, Color("#486935")))
	elif npc_id == "selena":
		vb.add_child(_lbl("◆ 灵脉笔记：五元素循环为「风 → 木 → 水 → 火 → 冰 → 风」，克制造成 1.5× 伤害，同属性或被克为 0.6×。", 12, Color("#2f5c59")))
	elif npc_id == "freya":
		vb.add_child(_lbl("◆ 游侠札记：古石井旁的幼年风铃狐最喜欢林间甜莓，收养后不仅会跟着你走过南北拱桥，还会主动跑去叼回战利品哦！", 12, Color("#49633e")))

	c.add_child(vb)
	_body.add_child(c)

	# Lilian's Seed Shop & Sweet Berry Pie Bakery
	if npc_id == "lilian":
		var shop_c := _card(Color("#eef5df"))
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 8)
		sv.add_child(_lbl("莉莉安种子铺 & 暖橙烤炉   ｜   当前金币：%d（14 币及以上商品需二次点击确认）" % GameState.gold, 15, Color("#3a5926")))

		# Sweet Berry Seed (5 gold) — separated sub-card
		var berry_box := _card(Color("#f7fbed"), Color("#a8c284"), 1)
		var bv1 := VBoxContainer.new()
		bv1.add_theme_constant_override("separation", 6)
		bv1.add_child(_lbl("甜莓种子（5 币 ｜ 持有 ×%d）— 浇水 1 天收获 3~4 颗林间甜莓" % GameState.get_item_count("sweet_berry_seed"), 13, Color("#334f24")))
		var r1 := HFlowContainer.new()
		r1.add_theme_constant_override("h_separation", 16)
		r1.add_theme_constant_override("v_separation", 6)
		r1.add_child(_make_guarded_buy_button("buy_berry_seed_1", "买 1 粒 (5币)", 5, func(): GameState.buy_lilian_seed("sweet_berry_seed", 1)))
		r1.add_child(_make_guarded_buy_button("buy_berry_seed_3", "买 3 粒 (15币)", 15, func(): GameState.buy_lilian_seed("sweet_berry_seed", 3)))
		bv1.add_child(r1)
		berry_box.add_child(bv1)
		sv.add_child(berry_box)

		sv.add_child(HSeparator.new())
		var spacer := Control.new()
		spacer.custom_minimum_size = Vector2(0, 8)
		sv.add_child(spacer)

		# Jade Melon Seed (14 gold) — high-price separated sub-card
		var melon_box := _card(Color("#f4f6eb"), Color("#99ad87"), 1)
		var bv2 := VBoxContainer.new()
		bv2.add_theme_constant_override("separation", 6)
		bv2.add_child(_lbl("翡翠藤瓜种子（14 币 ｜ 持有 ×%d）— 浇水 3 天收获 1~2 颗翡翠藤瓜" % GameState.get_item_count("jade_melon_seed"), 13, Color("#2f4a3c")))
		var r2 := HFlowContainer.new()
		r2.add_theme_constant_override("h_separation", 16)
		r2.add_theme_constant_override("v_separation", 6)
		r2.add_child(_make_guarded_buy_button("buy_melon_seed_1", "买 1 粒 (14币)", 14, func(): GameState.buy_lilian_seed("jade_melon_seed", 1)))
		r2.add_child(_make_guarded_buy_button("buy_melon_seed_3", "买 3 粒 (42币)", 42, func(): GameState.buy_lilian_seed("jade_melon_seed", 3)))
		bv2.add_child(r2)
		melon_box.add_child(bv2)
		sv.add_child(melon_box)

		sv.add_child(HSeparator.new())

		# Sweet Berry Pie Baking
		var r3 := HFlowContainer.new()
		r3.add_theme_constant_override("h_separation", 10)
		r3.add_theme_constant_override("v_separation", 6)
		var l3 := _lbl("暖炉甜莓派烘焙（持有 ×%d）— 配方：林间甜莓 ×%d（有 %d）+ %d 金币 ｜ 回 70 HP + 10%% 移速" % [
			GameState.get_item_count("sweet_berry_pie"), GameState.PIE_RECIPE_BERRIES, GameState.get_item_count("berry"), GameState.PIE_RECIPE_GOLD
		], 13, Color("#6e3e1c"))
		l3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r3.add_child(l3)
		var b_bake := Button.new()
		b_bake.text = "烘焙甜莓派"
		b_bake.focus_mode = Control.FOCUS_NONE
		b_bake.pressed.connect(func(): GameState.bake_sweet_berry_pie(); _rebuild())
		r3.add_child(b_bake)
		sv.add_child(r3)

		var b_garden := Button.new()
		b_garden.text = "打开暖阳农园面板（%d/6 块已解锁）" % GameState.get_unlocked_farm_plot_count()
		b_garden.focus_mode = Control.FOCUS_NONE
		b_garden.pressed.connect(func():
			AudioSynth.play_ui_click()
			open_panel("farm")
		)
		sv.add_child(b_garden)

		shop_c.add_child(sv)
		_body.add_child(shop_c)
	elif npc_id == "freya":
		_append_pet_companion_section()


func _build_town_campfire() -> void:
	_title_lbl.text = "伊尔薇亚广场篝火"
	var c := _card()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.add_child(_lbl("温暖的木柴噼啪作响。在此休息可推进时间至次日清晨 07:00，完全恢复生命与法力并自动保存本地存档。", 14))
	var b := Button.new()
	b.text = "休整至次日清晨 07:00（回满 HP / MP 并存档）"
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		GameState.rest_at_campfire()
		close_panel()
	)
	vb.add_child(b)
	c.add_child(vb)
	_body.add_child(c)


func _build_road_sign() -> void:
	_title_lbl.text = "乡间路标牌"
	var c := _card()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.add_child(_lbl("[东北] 伊尔薇亚小镇（委托公告板 / 铁匠铺 / 磨坊农园 / 广场石井 / 篝火）", 15, Color("#402d16")))
	vb.add_child(_lbl("[东南] 篱笆野蜂林地（Lv.2 野蜂与 Lv.3 精英蜂王，可空格跳过花篱）", 14, Color("#63491c")))
	vb.add_child(_lbl("[西北] 幽绿林间小径（树冠树荫、浆果丛、树枝与原铁矿）", 14, Color("#355c37")))
	c.add_child(vb)
	_body.add_child(c)


## Inner parchment World Map Canvas for [M] panel
class _WorldMapCanvas extends Control:
	var _pos_cb: Callable
	var _enemies_cb: Callable
	var _npcs_cb: Callable

	func setup(pos_cb: Callable, enemies_cb: Callable, npcs_cb: Callable = Callable()) -> void:
		_pos_cb = pos_cb
		_enemies_cb = enemies_cb
		_npcs_cb = npcs_cb

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		var font := UiTheme.get_cjk_font()
		draw_rect(rect, Color("#98bd62"))
		draw_rect(rect, Color("#735a38"), false, 3.0)

		var map_pt := func(wx: float, wz: float) -> Vector2:
			return Vector2(
				((wx - WorldMath.WORLD_MIN.x) / WorldMath.WORLD_SIZE) * size.x,
				((wz - WorldMath.WORLD_MIN.y) / WorldMath.WORLD_SIZE) * size.y
			)

		# Wild Regions (exact coordinates preserved!)
		var wp: Vector2 = map_pt.call(WorldMath.WOODLAND_CENTER.x, WorldMath.WOODLAND_CENTER.y)
		draw_circle(wp, 64.0, Color(0.24, 0.44, 0.31, 0.55))

		var bp: Vector2 = map_pt.call(WorldMath.BEE_GLADE_CENTER.x, WorldMath.BEE_GLADE_CENTER.y)
		draw_rect(Rect2(bp - Vector2(54, 34), Vector2(108, 68)), Color(0.86, 0.89, 0.44, 0.48))
		draw_rect(Rect2(bp - Vector2(54, 34), Vector2(108, 68)), Color("#59804a"), false, 2.0)

		# 90m x 80m Pelican-Town Elvia Town lawn backdrop
		var t_tl: Vector2 = map_pt.call(WorldMath.TOWN_MIN.x, WorldMath.TOWN_MIN.y)
		var t_br: Vector2 = map_pt.call(WorldMath.TOWN_MAX.x, WorldMath.TOWN_MAX.y)
		var town_rect := Rect2(t_tl, t_br - t_tl)
		draw_rect(town_rect, Color("#b0d175"))
		draw_rect(town_rect, Color("#6b8c49"), false, 2.0)

		# Country Dirt Roads
		for road in [WorldMath.MAIN_ROAD, WorldMath.GLADE_ROAD, WorldMath.FOREST_TRAIL]:
			var pts := PackedVector2Array()
			for p in road:
				pts.append(map_pt.call(p.x, p.y))
			draw_polyline(pts, Color("#e5d5a7"), 5.0, true)

		# Winding Town Cobblestone Lanes
		for tpath in WorldMath.TOWN_PATHS:
			var tpts := PackedVector2Array()
			for p in tpath:
				tpts.append(map_pt.call((p as Vector2).x, (p as Vector2).y))
			draw_polyline(tpts, Color("#ded6bf"), 4.0, true)

		# NE -> SW Town Creek
		var cpts := PackedVector2Array()
		for cp in WorldMath.CREEK_PATH:
			cpts.append(map_pt.call(cp.x, cp.y))
		draw_polyline(cpts, Color("#49b6cf"), 6.5, true)

		# 2 Wood-Stone Arch Bridges across the creek
		for br in WorldMath.BRIDGES:
			var bc: Vector2 = br["center"]
			var bp2: Vector2 = map_pt.call(bc.x, bc.y)
			draw_rect(Rect2(bp2 - Vector2(7, 4), Vector2(14, 8)), Color("#a3703e"))
			draw_rect(Rect2(bp2 - Vector2(7, 4), Vector2(14, 8)), Color("#4d331a"), false, 1.2)

		# Region Labels drawn AFTER roads and positioned cleanly clear of road lines!
		var wl_lbl: Vector2 = map_pt.call(-37.0, -5.0)
		draw_string(font, wl_lbl + Vector2(-46, 4), "幽绿林间小径", HORIZONTAL_ALIGNMENT_CENTER, 92, 12, Color("#e8f5d6"))
		draw_string(font, bp + Vector2(-48, 22), "篱笆野蜂林地", HORIZONTAL_ALIGNMENT_CENTER, 96, 12, Color("#3b4a1d"))
		var mp: Vector2 = map_pt.call(-5.0, 32.0)
		draw_string(font, mp + Vector2(-46, 4), "新手暖阳草甸", HORIZONTAL_ALIGNMENT_CENTER, 92, 12, Color("#3a4d1e"))
		draw_string(font, Vector2(t_tl.x + 8.0, t_tl.y + 16.0), "★ 伊尔薇亚小镇 (90m×80m)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#3f2a10"))

		# Enemies
		if _enemies_cb.is_valid():
			for e in _enemies_cb.call():
				if is_instance_valid(e) and e.alive:
					var ep: Vector2 = map_pt.call(e.position.x, e.position.z)
					draw_circle(ep, 5.0 if e.kind == "hornet_queen" else 3.2, Color("#e33b32"))

		# Live Dynamic Town NPC Markers bound directly to TownNpcAgent.global_position!
		if _npcs_cb.is_valid():
			for npc in _npcs_cb.call():
				if not is_instance_valid(npc):
					continue
				var np3: Vector3 = npc.global_position
				var np2: Vector2 = map_pt.call(np3.x, np3.z)
				var ncol: Color = npc.map_color
				draw_circle(np2, 8.5, Color("#241b12"))
				draw_circle(np2, 7.2, ncol)
				draw_string(font, np2 + Vector2(-6.0, 4.0), String(npc.short_badge), HORIZONTAL_ALIGNMENT_CENTER, 12.0, 10, Color("#1b130a"))

		# Player
		if _pos_cb.is_valid():
			var pp: Vector3 = _pos_cb.call()
			var p2: Vector2 = map_pt.call(pp.x, pp.z)
			draw_circle(p2, 6.5, Color("#24332a"))
			draw_circle(p2, 4.5, Color.WHITE)
