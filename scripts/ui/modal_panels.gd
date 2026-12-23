class_name ModalPanels
extends Control

## Full Modal Suite for all 6 System Screens (I/C/M/L/N/Esc) + Town Modals
## (Commission Notice Board, Blacksmith/Shop, NPC Dialogue, Campfire Rest).

signal closed
signal new_game_requested
signal load_game_requested
signal save_game_requested

var active_panel: String = ""

var _dimmer: ColorRect
var _window: PanelContainer
var _title_lbl: Label
var _body: VBoxContainer
var _map_canvas: Control

var _player_pos: Vector3 = Vector3.ZERO
var _enemies_ref: Array = []
var _talent_filter: String = "all"


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size
	get_viewport().size_changed.connect(func(): size = get_viewport().get_visible_rect().size)
	visible = false
	theme = UiTheme.get_theme()

	_dimmer = ColorRect.new()
	_dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dimmer.color = Color(0.06, 0.08, 0.07, 0.56)
	add_child(_dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_window = PanelContainer.new()
	_window.custom_minimum_size = Vector2(820, 520)
	_window.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.95, 0.91, 0.80, 0.96), Color("#7a623f"), 14, 3, 20, 16))
	center.add_child(_window)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	_window.add_child(root_v)

	# Header Row
	var hdr := HBoxContainer.new()
	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 20)
	_title_lbl.add_theme_color_override("font_color", Color("#47331a"))
	hdr.add_child(_title_lbl)

	var close_btn := Button.new()
	close_btn.text = "关闭 [Esc]"
	close_btn.pressed.connect(close_panel)
	hdr.add_child(close_btn)
	root_v.add_child(hdr)

	var sep := HSeparator.new()
	root_v.add_child(sep)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	scroll.add_child(_body)
	root_v.add_child(scroll)


func is_open() -> bool:
	return visible


func set_world_context(p_pos: Vector3, enemies: Array) -> void:
	_player_pos = p_pos
	_enemies_ref = enemies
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
	closed.emit()


func open_panel(panel_id: String) -> void:
	active_panel = panel_id
	visible = true
	_rebuild()


func _rebuild() -> void:
	_map_canvas = null
	for child in _body.get_children():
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
		"campfire": _build_town_campfire()
		"sign": _build_road_sign()


func _lbl(text: String, size_px: int = 14, col: Color = Color("#3a2b1a")) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	return l


func _card(bg: Color = Color(0.98, 0.95, 0.87, 0.92)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.make_box(bg, Color("#b8a076"), 8, 1, 12, 8))
	return p


# --- I: Inventory ---
func _build_inventory() -> void:
	_title_lbl.text = "行囊背包 [I]   ｜   金币：%d" % GameState.gold
	if GameState.inventory.is_empty():
		_body.add_child(_lbl("背包目前空空如也。击败草甸史莱姆、野蜂或采集浆果可获得素材！"))
		return

	for item_id in GameState.inventory.keys():
		var count: int = GameState.get_item_count(String(item_id))
		if count <= 0:
			continue
		var info: Dictionary = GameState.ITEM_DB.get(item_id, {"name": item_id, "category": "物品", "sell_price": 1, "desc": ""})
		var c := _card()
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_child(_lbl("%s ×%d   [%s]   售价：%d 金币" % [String(info["name"]), count, String(info["category"]), int(info["sell_price"])], 15, Color("#3a2a16")))
		vb.add_child(_lbl(String(info["desc"]), 12, Color("#6b5941")))
		row.add_child(vb)

		if item_id == "red_potion":
			var b := Button.new()
			b.text = "饮用 (+45 HP)"
			b.pressed.connect(func():
				GameState.use_red_potion()
				_rebuild()
			)
			row.add_child(b)
		elif item_id == "berry":
			var b := Button.new()
			b.text = "食用 (+18 HP)"
			b.pressed.connect(func():
				GameState.use_berry()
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
	gv.add_child(_lbl("当前装备武器与工具（强阶 +%d）" % GameState.weapon_upgrade, 15, Color("#4c371d")))
	for slot in [1, 2, 3, 4]:
		var info: Dictionary = GameState.WEAPON_SLOTS[slot]
		var active_mark := "  ◀ 当前手持" if slot == GameState.active_slot else ""
		gv.add_child(_lbl("[%d] %s +%d — %s%s" % [slot, String(info["name"]), GameState.weapon_upgrade, String(info["desc"]), active_mark], 13))
	gear_card.add_child(gv)
	_body.add_child(gear_card)

	var pass_card := _card()
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 4)
	pv.add_child(_lbl("已激活武器与通用被动", 15, Color("#4c371d")))
	var pass_lines: Array[String] = []
	if GameState.has_talent("keen_edge"): pass_lines.append("• [铁剑] 锋锐连斩：攻速 +20%、暴击 +15%、命中回 3 MP")
	if GameState.has_talent("swift_wind"): pass_lines.append("• [长弓] 疾风迅步：移速 +12%、拉弓减速惩罚减半")
	if GameState.has_talent("lumberjack_vigor"): pass_lines.append("• [手斧] 伐木蛮力：伤害 +22%、采集效率翻倍、击杀回 6 HP")
	if GameState.has_talent("ore_prospector"): pass_lines.append("• [矿镐] 探矿专家：伤害 +25%、普攻附带迟缓、采矿双倍产铁")
	if GameState.has_talent("nimble_leap"): pass_lines.append("• [通用] 健步越篱：跳跃 +15%、落地回 3 MP")
	if GameState.has_talent("treasure_sense"): pass_lines.append("• [通用] 寻宝直觉：掉落率 +20%、磁吸拾取半径 +40%")
	if GameState.has_talent("bounty_hunter"): pass_lines.append("• [通用] 赏金猎人：委托经验与金币 +20%")
	if pass_lines.is_empty():
		pv.add_child(_lbl("尚未解锁被动天赋，按 N 打开天赋树分配天赋点！", 12, Color("#6b5941")))
	else:
		for line in pass_lines:
			pv.add_child(_lbl(line, 12, Color("#2f5c34")))
	pass_card.add_child(pv)
	_body.add_child(pass_card)


# --- M: Interactive Parchment World Map ---
func _build_world_map() -> void:
	_title_lbl.text = "伊尔薇亚大地图 [M]"
	var holder := CenterContainer.new()
	var canvas := _WorldMapCanvas.new()
	canvas.custom_minimum_size = Vector2(640, 355)
	canvas.setup(func() -> Vector3: return _player_pos, func() -> Array: return _enemies_ref)
	_map_canvas = canvas
	holder.add_child(canvas)
	_body.add_child(holder)
	_body.add_child(_lbl("图例：白色箭头 = 旅人位置  ｜  金色星标 = 伊尔薇亚小镇  ｜  红点 = 活跃怪物  ｜  黄绿虚框 = 篱笆野蜂林地", 12, Color("#5c4a32")))


# --- L: Quest Log ---
func _build_quest_log() -> void:
	_title_lbl.text = "冒险委托日志 [L]"
	_body.add_child(_lbl("进行中的委托与主线", 15, Color("#4e381c")))
	if GameState.active_quests.is_empty():
		_body.add_child(_lbl("暂无进行中的任务，前往东北方向伊尔薇亚小镇的委托公告板接取新委托吧！", 13, Color("#6e5c44")))
	for qid in GameState.active_quests.keys():
		var q: Dictionary = GameState.active_quests[qid]
		var tpl: Dictionary = GameState.QUEST_TEMPLATES[qid]
		var c := _card()
		var vb := VBoxContainer.new()
		var tag := "主线引导" if tpl["kind"] == "main" else "区域委托"
		vb.add_child(_lbl("[%s] %s   进度：%d / %d" % [tag, String(tpl["title"]), int(q["progress"]), int(tpl["required"])], 15))
		vb.add_child(_lbl(String(tpl["desc"]), 12, Color("#614f38")))
		vb.add_child(_lbl("报酬：经验 +%d ｜ 金币 +%d" % [int(tpl["reward_xp"]), int(tpl["reward_gold"])], 12, Color("#496e35")))
		c.add_child(vb)
		_body.add_child(c)

	if not GameState.completed_quests.is_empty():
		_body.add_child(_lbl("已完成的委托（%d）" % GameState.completed_quests.size(), 15, Color("#496e35")))
		for qid in GameState.completed_quests.keys():
			var tpl: Dictionary = GameState.QUEST_TEMPLATES[qid]
			_body.add_child(_lbl("✓ %s" % String(tpl["title"]), 13, Color("#556e4b")))


# --- N: 4-Weapon + Universal Talent Tree (6 Branches, 17 Talents) ---
func _build_talent_tree() -> void:
	_title_lbl.text = "武器与旅人天赋树 [N]   ｜   可用天赋点：%d" % GameState.talent_points

	# Filter Toolbar + Free Talent Reset Button
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 6)
	var filters := [
		["all", "全部"],
		["sword", "🗡 铁剑"],
		["bow", "🏹 长弓"],
		["axe", "🪓 手斧"],
		["pick", "⛏ 矿镐"],
		["common", "🌿 通用"]
	]
	for fl in filters:
		var fid: String = fl[0]
		var btn := Button.new()
		btn.text = String(fl[1])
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

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(spacer)

	var reset_btn := Button.new()
	reset_btn.text = "↺ 重置天赋"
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
		["sword", "🗡 银锋铁剑 · 剑术", Color("#3b648f"), ["whirlwind_slash", "keen_edge", "sword_wave"]],
		["bow", "🏹 风语长弓 · 风矢", Color("#46753b"), ["multishot", "swift_wind", "piercing_sun"]],
		["axe", "🪓 林务手斧 · 狂林", Color("#8c4d2e"), ["timber_cleave", "lumberjack_vigor", "throwing_axe"]],
		["pick", "⛏ 旅人矿镐 · 碎岩", Color("#735a30"), ["earth_shatter", "ore_prospector", "meteor_strike"]],
		["common", "🌿 通用 · 守林灵动", Color("#3a705b"), ["backflip_shot", "nimble_leap", "nature_heal"]],
		["common", "💰 通用 · 旅人财富", Color("#7a622e"), ["treasure_sense", "bounty_hunter"]]
	]

	var shown_branches: Array = []
	for br in all_branches:
		if _talent_filter == "all" or String(br[0]) == _talent_filter:
			shown_branches.append(br)

	var grid := GridContainer.new()
	grid.columns = 2 if (_talent_filter == "all" or shown_branches.size() > 1) else 1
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
		if _talent_filter != "all" and shown_branches.size() == 1:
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
			btn.add_theme_font_size_override("font_size", 11)
			if unlocked:
				btn.text = "✓ 已掌握"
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


# --- Esc: Settings & Local Save/Load ---
func _build_settings() -> void:
	_title_lbl.text = "系统设置与本地存档 [Esc]"

	var save_card := _card()
	var sv := HBoxContainer.new()
	sv.add_theme_constant_override("separation", 10)
	var b_save := Button.new()
	b_save.text = "💾 立即保存存档 (JSON)"
	b_save.pressed.connect(func():
		AudioSynth.play_ui_click()
		save_game_requested.emit()
		_rebuild()
	)
	var b_load := Button.new()
	b_load.text = "📂 读取上次存档"
	b_load.disabled = not GameState.has_save_file()
	b_load.pressed.connect(func():
		AudioSynth.play_ui_click()
		load_game_requested.emit()
		close_panel()
	)
	var b_new := Button.new()
	b_new.text = "🌱 重新开始新冒险"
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

	var audio_card := _card()
	var av := HBoxContainer.new()
	av.add_theme_constant_override("separation", 12)
	var b_bgm := Button.new()
	b_bgm.text = "🎵 背景音乐：开" if AudioSynth.bgm_enabled else "🎵 背景音乐：关"
	b_bgm.pressed.connect(func():
		AudioSynth.set_bgm_enabled(not AudioSynth.bgm_enabled)
		_rebuild()
	)
	var b_mute := Button.new()
	b_mute.text = "🔇 全部静音：关" if not AudioSynth.muted else "🔇 全部静音：开"
	b_mute.pressed.connect(func():
		AudioSynth.set_muted(not AudioSynth.muted)
		_rebuild()
	)
	var b_time := Button.new()
	b_time.text = "☀ 切换时光 (午后→黄昏→夜晚)"
	b_time.pressed.connect(func():
		GameState.time_hours = 18.2 if GameState.time_hours < 17.5 else (21.5 if GameState.time_hours < 20.0 else 15.5)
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
	hv.add_child(_lbl("• WASD：360° 自由移动（独立于瞄准，可边退边射风筝怪物）｜ Shift：短距冲刺", 13))
	hv.add_child(_lbl("• 鼠标左键：普通射击 / 近战挥砍与采集（箭矢会被树干、岩石、花篱与房屋阻挡并插在表面）", 13))
	hv.add_child(_lbl("• 鼠标右键：蓄力风箭 / 与城镇 NPC 和设施交互 ｜ Space：抛物线跳跃（跳射可越过低矮花篱）", 13))
	hv.add_child(_lbl("• 1~4：切换铁剑 / 风语长弓 / 伐木斧 / 矿镐 ｜ Q / R：随武器切换专属天赋技能 ｜ E / G：通用技能", 13))
	hv.add_child(_lbl("• I 背包 ｜ C 角色 ｜ M 大地图 ｜ L 委托 ｜ N 武器天赋树（支持免费重置）｜ F 红药 ｜ Esc 设置", 13))
	help_card.add_child(hv)
	_body.add_child(help_card)


# --- Town Modals ---
func _build_town_board() -> void:
	_title_lbl.text = "📜 伊尔薇亚小镇 · 委托公告板"
	_body.add_child(_lbl("从公告板上接取区域委托，或在收集齐怪物素材后交付领取丰厚经验与金币！", 13, Color("#594731")))

	var board_ids := ["clear_slimes", "collect_stingers", "find_bee_crystals", "clear_woodland_boss"]
	for qid in board_ids:
		var tpl: Dictionary = GameState.QUEST_TEMPLATES[qid]
		var c := _card()
		var row := HBoxContainer.new()
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_child(_lbl("%s  （奖励：经验 +%d，金币 +%d）" % [String(tpl["title"]), int(tpl["reward_xp"]), int(tpl["reward_gold"])], 15))
		vb.add_child(_lbl(String(tpl["desc"]), 12, Color("#63513a")))
		row.add_child(vb)

		var btn := Button.new()
		if GameState.completed_quests.has(qid):
			btn.text = "✓ 已完成"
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


func _build_town_shop() -> void:
	_title_lbl.text = "⚒ 铁匠巴顿 & 杂货铺   ｜   持有金币：%d" % GameState.gold

	# Blacksmith Upgrade Card
	var up_card := _card(Color("#f7eccd"))
	var up_row := HBoxContainer.new()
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
	up_btn.disabled = GameState.weapon_upgrade >= 5
	up_btn.pressed.connect(func():
		GameState.upgrade_weapons()
		_rebuild()
	)
	up_row.add_child(up_btn)
	up_card.add_child(up_row)
	_body.add_child(up_card)

	# Buy & Craft Red Potion
	var pot_card := _card()
	var pr := HBoxContainer.new()
	pr.add_theme_constant_override("separation", 10)
	var pv := VBoxContainer.new()
	pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv.add_child(_lbl("活力红药水（持有 ×%d）— 按 F 恢复 45 HP" % GameState.get_item_count("red_potion"), 15))
	pv.add_child(_lbl("可直接购买（12 金币），或用 史莱姆黏液 ×2 + 4 金币现场熬制！", 12, Color("#66533b")))
	pr.add_child(pv)
	var buy_b := Button.new()
	buy_b.text = "购买 (12币)"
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
	craft_b.pressed.connect(func():
		GameState.craft_red_potion()
		_rebuild()
	)
	pr.add_child(buy_b)
	pr.add_child(craft_b)
	pot_card.add_child(pr)
	_body.add_child(pot_card)

	# Sell Monster Materials & Gathered Goods
	_body.add_child(_lbl("出售素材换取金币", 14, Color("#4f381c")))
	var sell_ids := ["slime_gel", "bee_stinger", "bee_crystal", "berry", "wood_branch", "ore_chunk"]
	for sid in sell_ids:
		var qty := GameState.get_item_count(sid)
		if qty <= 0:
			continue
		var info: Dictionary = GameState.ITEM_DB[sid]
		var price: int = int(info["sell_price"])
		var sc := _card()
		var sr := HBoxContainer.new()
		var sl := _lbl("%s ×%d  （单价 %d 金币）" % [String(info["name"]), qty, price], 14)
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sr.add_child(sl)
		var b1 := Button.new()
		b1.text = "卖 1 个 (+%d币)" % price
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
	_title_lbl.text = "🌿 镇长 艾琳 · 伊尔薇亚小镇"
	GameState.notify_town_visited()
	var c := _card()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.add_child(_lbl("“欢迎来到伊尔薇亚，年轻的旅人！暖阳草甸上的风今天格外柔和呢。”", 15))
	vb.add_child(_lbl("“最近东南边花篱里的野蜂变得有些暴躁，靠近时它们头顶会亮起红色菱形警告。记得善用空格跳跃翻过黄绿花篱，边后退边拉弓风筝它们！”", 13, Color("#594731")))
	vb.add_child(_lbl("“广场北边的木质公告板贴着新的城镇委托；如果收集到了稀有的野蜂结晶，一定要带给巴顿大叔强化你的风语长弓。”", 13, Color("#594731")))
	c.add_child(vb)
	_body.add_child(c)


func _build_town_inn() -> void:
	_title_lbl.text = "🏡 旅馆老板 米拉"
	var c := _card()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.add_child(_lbl("“走累了就在广场中央的篝火旁休息吧，睡到明天清晨 07:00 就能彻底恢复精神，我们也会帮你把旅行笔记好好保存下来！”", 14))
	var b := Button.new()
	b.text = "🔥 立即在篝火旁休整过夜（回满状态并存档）"
	b.pressed.connect(func():
		GameState.rest_at_campfire()
		save_game_requested.emit()
		close_panel()
	)
	vb.add_child(b)
	c.add_child(vb)
	_body.add_child(c)


func _build_town_campfire() -> void:
	_title_lbl.text = "🔥 伊尔薇亚广场篝火"
	var c := _card()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.add_child(_lbl("温暖的木柴噼啪作响。在此休息可推进时间至次日清晨 07:00，完全恢复生命与法力并自动保存本地存档。", 14))
	var b := Button.new()
	b.text = "休整至次日清晨 07:00（回满 HP / MP 并存档）"
	b.pressed.connect(func():
		GameState.rest_at_campfire()
		save_game_requested.emit()
		close_panel()
	)
	vb.add_child(b)
	c.add_child(vb)
	_body.add_child(c)


func _build_road_sign() -> void:
	_title_lbl.text = "🪧 乡间路标牌"
	var c := _card()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.add_child(_lbl("↗ 东北方向：伊尔薇亚小镇（委托公告板 / 铁匠铺 / 篝火休整）", 15, Color("#402d16")))
	vb.add_child(_lbl("↘ 东南方向：篱笆野蜂林地（Lv.2 野蜂与 Lv.3 精英蜂王，可空格跳过花篱）", 14, Color("#63491c")))
	vb.add_child(_lbl("↖ 西北方向：幽绿林间小径（树冠树荫、浆果丛、树枝与原铁矿）", 14, Color("#355c37")))
	c.add_child(vb)
	_body.add_child(c)


## Inner parchment World Map Canvas for [M] panel
class _WorldMapCanvas extends Control:
	var _pos_cb: Callable
	var _enemies_cb: Callable

	func setup(pos_cb: Callable, enemies_cb: Callable) -> void:
		_pos_cb = pos_cb
		_enemies_cb = enemies_cb

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		var font := UiTheme.get_cjk_font()
		draw_rect(rect, Color("#98bd62"))
		draw_rect(rect, Color("#735a38"), false, 3.0)

		var map_pt := func(wx: float, wz: float) -> Vector2:
			return Vector2(
				((wx + WorldMath.HALF_SIZE) / WorldMath.WORLD_SIZE) * size.x,
				((wz + WorldMath.HALF_SIZE) / WorldMath.WORLD_SIZE) * size.y
			)

		# Regions
		var wp: Vector2 = map_pt.call(WorldMath.WOODLAND_CENTER.x, WorldMath.WOODLAND_CENTER.y)
		draw_circle(wp, 85.0, Color(0.24, 0.44, 0.31, 0.55))
		draw_string(font, wp + Vector2(-48, 0), "幽绿林间小径", HORIZONTAL_ALIGNMENT_CENTER, 96, 13, Color("#e8f5d6"))

		var bp: Vector2 = map_pt.call(WorldMath.BEE_GLADE_CENTER.x, WorldMath.BEE_GLADE_CENTER.y)
		draw_rect(Rect2(bp - Vector2(68, 52), Vector2(136, 104)), Color(0.86, 0.89, 0.44, 0.48))
		draw_rect(Rect2(bp - Vector2(68, 52), Vector2(136, 104)), Color("#59804a"), false, 2.0)
		draw_string(font, bp + Vector2(-50, 6), "篱笆野蜂林地", HORIZONTAL_ALIGNMENT_CENTER, 100, 13, Color("#3b4a1d"))

		var mp: Vector2 = map_pt.call(0.0, 12.0)
		draw_string(font, mp + Vector2(-48, 22), "新手暖阳草甸", HORIZONTAL_ALIGNMENT_CENTER, 96, 13, Color("#3a4d1e"))

		# Roads
		for road in [WorldMath.MAIN_ROAD, WorldMath.GLADE_ROAD, WorldMath.FOREST_TRAIL]:
			var pts := PackedVector2Array()
			for p in road:
				pts.append(map_pt.call(p.x, p.y))
			draw_polyline(pts, Color("#e5d5a7"), 6.0, true)

		# Elvia Town
		var tp: Vector2 = map_pt.call(WorldMath.TOWN_CENTER.x, WorldMath.TOWN_CENTER.y)
		draw_circle(tp, 34.0, Color("#dbd2bc"))
		draw_circle(tp, 9.0, Color("#f2b646"))
		draw_string(font, tp + Vector2(-48, -16), "★ 伊尔薇亚小镇", HORIZONTAL_ALIGNMENT_CENTER, 104, 13, Color("#4a2f12"))

		# Enemies
		if _enemies_cb.is_valid():
			for e in _enemies_cb.call():
				if is_instance_valid(e) and e.alive:
					var ep: Vector2 = map_pt.call(e.position.x, e.position.z)
					draw_circle(ep, 5.5 if e.kind == "hornet_queen" else 3.5, Color("#e33b32"))

		# Player
		if _pos_cb.is_valid():
			var pp: Vector3 = _pos_cb.call()
			var p2: Vector2 = map_pt.call(pp.x, pp.z)
			draw_circle(p2, 6.5, Color("#24332a"))
			draw_circle(p2, 4.5, Color.WHITE)
