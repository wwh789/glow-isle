extends Node

## Central persistent RPG state matching the Elvia reference GDD formulas.

signal stats_changed
signal inventory_changed
signal quests_changed
signal talents_changed
signal time_changed
signal weapon_changed(slot: int)
signal toast_requested(title: String, subtitle: String, accent: Color)
signal pickup_notified(item_id: String, count: int)
signal alert_tutorial_triggered

const SAVE_PATH := "user://elvia_arpg_save.json"

const ITEM_DB := {
	"slime_gel": {
		"name": "史莱姆黏液",
		"category": "素材",
		"sell_price": 4,
		"color": Color(0.36, 0.88, 0.68),
		"desc": "弹性十足的青绿色果冻黏液。可在城镇出售，或用于合成回复红药水。"
	},
	"bee_stinger": {
		"name": "野蜂的尾刺",
		"category": "素材",
		"sell_price": 7,
		"color": Color(0.92, 0.68, 0.25),
		"desc": "锋利的琥珀色蜂刺。城镇委托常用采集品，也可出售换取金币。"
	},
	"bee_crystal": {
		"name": "野蜂的结晶",
		"category": "稀有素材",
		"sell_price": 22,
		"color": Color(1.0, 0.82, 0.34),
		"desc": "凝聚自然风能的琥珀结晶。铁匠用于强化弓箭与铁剑的珍贵材料。"
	},
	"berry": {
		"name": "林间甜莓",
		"category": "采集物",
		"sell_price": 3,
		"color": Color(0.92, 0.34, 0.44),
		"desc": "生长在林间小径灌木上的浆果，可直接食用回复 18 点生命。"
	},
	"wood_branch": {
		"name": "柔韧树枝",
		"category": "采集物",
		"sell_price": 3,
		"color": Color(0.72, 0.52, 0.34),
		"desc": "风干的橡木枝条，可用于制作箭矢与工坊交易。"
	},
	"ore_chunk": {
		"name": "原铁矿石",
		"category": "采集物",
		"sell_price": 6,
		"color": Color(0.62, 0.68, 0.78),
		"desc": "从草甸岩块开采出的原铁矿，适合出售给伊尔薇亚铁匠。"
	},
	"red_potion": {
		"name": "活力红药水",
		"category": "消耗品",
		"sell_price": 6,
		"buy_price": 12,
		"color": Color(0.92, 0.26, 0.3),
		"desc": "按 F 快捷饮用，立即恢复 45 点生命值。"
	}
}

const WEAPON_SLOTS := {
	1: {"id": "sword", "name": "银锋铁剑", "short": "剑", "desc": "近战弧形挥砍，范围击退近身敌人"},
	2: {"id": "bow", "name": "风语长弓", "short": "弓", "desc": "左键高速风轨箭，右键蓄力强击退箭"},
	3: {"id": "axe", "name": "林务手斧", "short": "斧", "desc": "采集浆果丛与林间柔韧树枝，兼作近战"},
	4: {"id": "pickaxe", "name": "旅人矿镐", "short": "镐", "desc": "开采草甸与林缘矿石，兼作重击"}
}

const TALENT_DB := {
	# === Slot 1: Silver-Edge Iron Sword ===
	"whirlwind_slash": {
		"name": "旋风圆舞斩",
		"short": "旋风",
		"branch": "铁剑 · 剑术",
		"weapon_slot": 1,
		"prereq": "",
		"skill_key": "Q",
		"mp": 12,
		"cd": 5.0,
		"desc": "铁剑 Q 技能：360° 旋风圆舞斩，对周围 3.4 米敌人造成 1.55× 伤害并强力击退（MP 12，CD 5s）。"
	},
	"keen_edge": {
		"name": "锋锐连斩",
		"short": "",
		"branch": "铁剑 · 剑术",
		"weapon_slot": 1,
		"prereq": "whirlwind_slash",
		"skill_key": "",
		"mp": 0,
		"cd": 0.0,
		"desc": "被动：铁剑攻速 +20%，暴击率 +15%，每次铁剑命中回复 3 点法力。"
	},
	"sword_wave": {
		"name": "裂风剑气",
		"short": "剑气",
		"branch": "铁剑 · 剑术",
		"weapon_slot": 1,
		"prereq": "keen_edge",
		"skill_key": "R",
		"mp": 22,
		"cd": 10.0,
		"desc": "铁剑 R 技能：挥出贯穿裂风剑气，造成 2.2× 伤害与强击退，遇墙体阻挡消散（MP 22，CD 10s）。"
	},
	# === Slot 2: Wind Recurve Bow ===
	"multishot": {
		"name": "多重箭",
		"short": "多重",
		"branch": "长弓 · 风矢",
		"weapon_slot": 2,
		"prereq": "",
		"skill_key": "Q",
		"mp": 12,
		"cd": 5.0,
		"desc": "长弓 Q 技能：扇形齐射 3 支穿透风轨箭（MP 12，CD 5s）。"
	},
	"swift_wind": {
		"name": "疾风迅步",
		"short": "",
		"branch": "长弓 · 风矢",
		"weapon_slot": 2,
		"prereq": "multishot",
		"skill_key": "",
		"mp": 0,
		"cd": 0.0,
		"desc": "被动：移动速度 +12%，拉弓射击时的移速惩罚减半。"
	},
	"piercing_sun": {
		"name": "贯日蓄力箭",
		"short": "贯日",
		"branch": "长弓 · 风矢",
		"weapon_slot": 2,
		"prereq": "swift_wind",
		"skill_key": "R",
		"mp": 25,
		"cd": 12.0,
		"desc": "长弓 R 技能：发射强力贯穿金色风箭，造成 2.4× 伤害与强击退（MP 25，CD 12s）。"
	},
	# === Slot 3: Forester Axe ===
	"timber_cleave": {
		"name": "裂木重劈",
		"short": "重劈",
		"branch": "手斧 · 狂林",
		"weapon_slot": 3,
		"prereq": "",
		"skill_key": "Q",
		"mp": 12,
		"cd": 5.5,
		"desc": "手斧 Q 技能：跃步裂木重劈，前方大范围 1.85× 伤害与 2.5 秒减速，并一击劈碎附近浆果/树枝采集点（MP 12，CD 5.5s）。"
	},
	"lumberjack_vigor": {
		"name": "伐木蛮力",
		"short": "",
		"branch": "手斧 · 狂林",
		"weapon_slot": 3,
		"prereq": "timber_cleave",
		"skill_key": "",
		"mp": 0,
		"cd": 0.0,
		"desc": "被动：手斧伤害 +22%，伐木/采莓效率翻倍且 50% 概率额外产出，手斧击杀回复 6 HP。"
	},
	"throwing_axe": {
		"name": "回旋飞斧",
		"short": "飞斧",
		"branch": "手斧 · 狂林",
		"weapon_slot": 3,
		"prereq": "lumberjack_vigor",
		"skill_key": "R",
		"mp": 20,
		"cd": 9.0,
		"desc": "手斧 R 技能：掷出回旋飞斧穿透敌人（去程 1.5× / 回程 1.3× 伤害），撞击障碍自动弹回手中（MP 20，CD 9s）。"
	},
	# === Slot 4: Miner's Pickaxe ===
	"earth_shatter": {
		"name": "碎岩震地",
		"short": "震地",
		"branch": "矿镐 · 碎岩",
		"weapon_slot": 4,
		"prereq": "",
		"skill_key": "Q",
		"mp": 14,
		"cd": 6.0,
		"desc": "矿镐 Q 技能：双手重砸引发 4 米震地冲击波，造成 1.6× 伤害、强击退与 1.8 秒减速，并震碎附近矿石（MP 14，CD 6s）。"
	},
	"ore_prospector": {
		"name": "探矿专家",
		"short": "",
		"branch": "矿镐 · 碎岩",
		"weapon_slot": 4,
		"prereq": "earth_shatter",
		"skill_key": "",
		"mp": 0,
		"cd": 0.0,
		"desc": "被动：矿镐伤害 +25% 且普攻附带 1.2 秒迟缓；采矿必额外获得 +1 原铁矿石（20% 概率额外掘出野蜂的结晶）。"
	},
	"meteor_strike": {
		"name": "崩山落镐",
		"short": "崩山",
		"branch": "矿镐 · 碎岩",
		"weapon_slot": 4,
		"prereq": "ore_prospector",
		"skill_key": "R",
		"mp": 24,
		"cd": 11.0,
		"desc": "矿镐 R 技能：腾跃崩山落镐，向前轰出三段地裂冲击波造成 2.35× 伤害与超强击退（MP 24，CD 11s）。"
	},
	# === Universal Survival & Mobility ===
	"backflip_shot": {
		"name": "灵动后跃",
		"short": "后跃",
		"branch": "通用 · 守林",
		"weapon_slot": 0,
		"prereq": "",
		"skill_key": "E",
		"mp": 10,
		"cd": 6.0,
		"desc": "全武器 E 技能：向后轻盈腾跃拉开距离；持弓时射出减速风箭，持剑/斧/镐时挥出防身减速风刃（MP 10，CD 6s）。"
	},
	"nimble_leap": {
		"name": "健步越篱",
		"short": "",
		"branch": "通用 · 守林",
		"weapon_slot": 0,
		"prereq": "backflip_shot",
		"skill_key": "",
		"mp": 0,
		"cd": 0.0,
		"desc": "被动：跳跃高度与远度 +15%，每次落地恢复 3 点法力。"
	},
	"nature_heal": {
		"name": "自然愈合",
		"short": "愈合",
		"branch": "通用 · 守林",
		"weapon_slot": 0,
		"prereq": "nimble_leap",
		"skill_key": "G",
		"mp": 18,
		"cd": 16.0,
		"desc": "全武器 G 技能：展开 5 秒草木微光结界，持续回复总计 45 HP 并轻击退近身敌人（MP 18，CD 16s）。"
	},
	# === Universal Gathering & Wealth ===
	"treasure_sense": {
		"name": "寻宝直觉",
		"short": "",
		"branch": "通用 · 旅人",
		"weapon_slot": 0,
		"prereq": "",
		"skill_key": "",
		"mp": 0,
		"cd": 0.0,
		"desc": "被动：怪物掉落率 +20%，地面掉落物磁吸拾取范围 +40%。"
	},
	"bounty_hunter": {
		"name": "赏金猎人",
		"short": "",
		"branch": "通用 · 旅人",
		"weapon_slot": 0,
		"prereq": "treasure_sense",
		"skill_key": "",
		"mp": 0,
		"cd": 0.0,
		"desc": "被动：完成委托获得的经验与金币 +20%。"
	}
}

const QUEST_TEMPLATES := {
	"visit_town": {
		"id": "visit_town",
		"title": "去镇上看看",
		"kind": "main",
		"target_type": "visit_town",
		"target_id": "elvia_town",
		"required": 1,
		"reward_xp": 30,
		"reward_gold": 12,
		"auto_complete": true,
		"desc": "沿着乡间土路向东北方向前进，抵达伊尔薇亚小镇与镇长艾琳打个招呼。"
	},
	"clear_slimes": {
		"id": "clear_slimes",
		"title": "赶走草甸的史莱姆",
		"kind": "commission",
		"target_type": "kill",
		"target_id": "meadow_slime",
		"required": 5,
		"reward_xp": 40,
		"reward_gold": 15,
		"auto_complete": true,
		"desc": "暖阳草甸上的史莱姆变得活跃起来，击败 5 只草甸史莱姆保护乡间土路。"
	},
	"collect_stingers": {
		"id": "collect_stingers",
		"title": "采集野蜂尾刺",
		"kind": "commission",
		"target_type": "collect",
		"target_id": "bee_stinger",
		"required": 5,
		"reward_xp": 65,
		"reward_gold": 28,
		"auto_complete": false,
		"desc": "前往东南侧的篱笆野蜂林地，收集 5 根野蜂的尾刺并回到小镇公告板交付。"
	},
	"find_bee_crystals": {
		"id": "find_bee_crystals",
		"title": "寻找野蜂的结晶",
		"kind": "commission",
		"target_type": "collect",
		"target_id": "bee_crystal",
		"required": 2,
		"reward_xp": 95,
		"reward_gold": 45,
		"auto_complete": false,
		"desc": "野蜂林地中的野蜂与精英蜂王身上凝结着珍贵的野蜂结晶，收集 2 枚交付铁匠。"
	},
	"clear_woodland_boss": {
		"id": "clear_woodland_boss",
		"title": "清理林间骚动",
		"kind": "commission",
		"target_type": "kill",
		"target_id": "hornet_queen",
		"required": 1,
		"reward_xp": 140,
		"reward_gold": 80,
		"auto_complete": true,
		"desc": "深入篱笆野蜂林地深处，击败 Lv.3 精英蜂王以恢复森林安宁。"
	}
}

# Core character attributes (strictly anchored to GDD)
var level: int = 1
var xp: int = 0
var hp: float = 106.0
var mp: float = 47.0
var gold: int = 4
var talent_points: int = 1
var weapon_upgrade: int = 0
var active_slot: int = 2 # Default: Bow

var unlocked_talents: Dictionary = {}
var inventory: Dictionary = {}
var active_quests: Dictionary = {}
var completed_quests: Dictionary = {}

# Day & Time (Default: Day 1, 15:30 sunny afternoon)
var day: int = 1
var time_hours: float = 15.5
var time_paused: bool = false

# Tutorial & runtime tracking
var alert_tutorial_shown: bool = false
var active_aggro_count: int = 0
var player_saved_pos: Vector3 = Vector3(0.0, 0.0, 12.0)
var has_saved_pos: bool = false

# Cooldowns tracked centrally for HUD display
var skill_cooldowns := {"Q": 0.0, "E": 0.0, "G": 0.0, "R": 0.0}
var skill_max_cooldowns := {"Q": 5.0, "E": 6.0, "G": 16.0, "R": 12.0}


func _ready() -> void:
	_ensure_input_map()
	reset_new_game()


func _process(delta: float) -> void:
	# Tick skill cooldowns
	for k in skill_cooldowns.keys():
		if skill_cooldowns[k] > 0.0:
			skill_cooldowns[k] = maxf(0.0, skill_cooldowns[k] - delta)

	# Passive gentle MP regeneration
	var max_m := get_max_mp()
	if mp < max_m:
		mp = minf(max_m, mp + delta * 2.1)

	# Gentle day/night clock (~1.5 in-game minutes per real second)
	if not time_paused:
		time_hours += (delta * 1.5) / 60.0
		if time_hours >= 24.0:
			time_hours -= 24.0
			day += 1
		time_changed.emit()


func reset_new_game() -> void:
	level = 1
	xp = 0
	hp = float(get_max_hp())
	mp = float(get_max_mp())
	gold = 4
	talent_points = 1
	weapon_upgrade = 0
	active_slot = 2
	unlocked_talents.clear()
	inventory = {
		"red_potion": 3
	}
	active_quests.clear()
	completed_quests.clear()
	day = 1
	time_hours = 15.5
	alert_tutorial_shown = false
	active_aggro_count = 0
	has_saved_pos = false
	player_saved_pos = Vector3(0.0, 0.0, 12.0)
	for k in skill_cooldowns.keys():
		skill_cooldowns[k] = 0.0

	# Initial active quests matching GDD
	accept_quest("visit_town", true)
	accept_quest("clear_slimes", true)

	stats_changed.emit()
	inventory_changed.emit()
	quests_changed.emit()
	talents_changed.emit()
	weapon_changed.emit(active_slot)
	time_changed.emit()


# --- Exact GDD Formulas ---
func get_max_hp() -> int:
	return 106 + (level - 1) * 16


func get_max_mp() -> int:
	return 47 + (level - 1) * 7


func get_base_atk() -> int:
	return 16 + (level - 1) * 3 + weapon_upgrade * 4


func get_exp_to_next() -> int:
	return roundi(50.0 * pow(1.45, float(level - 1)))


func get_move_speed_mult() -> float:
	return 1.12 if has_talent("swift_wind") else 1.0


func get_draw_move_penalty() -> float:
	return 0.82 if has_talent("swift_wind") else 0.65


func get_jump_mult() -> float:
	return 1.15 if has_talent("nimble_leap") else 1.0


func get_drop_rate_bonus() -> float:
	return 0.20 if has_talent("treasure_sense") else 0.0


func get_pickup_radius() -> float:
	return 3.5 * (1.40 if has_talent("treasure_sense") else 1.0)


func get_commission_mult() -> float:
	return 1.20 if has_talent("bounty_hunter") else 1.0


func get_sword_cd() -> float:
	return 0.27 if has_talent("keen_edge") else 0.34


func get_sword_crit_chance() -> float:
	return 0.33 if has_talent("keen_edge") else 0.18


func get_axe_damage_mult() -> float:
	return 1.22 if has_talent("lumberjack_vigor") else 1.0


func get_pick_damage_mult() -> float:
	return 1.25 if has_talent("ore_prospector") else 1.0


func has_talent(talent_id: String) -> bool:
	return unlocked_talents.get(talent_id, false)


func get_skill_talent_id(key: String, slot: int = -1) -> String:
	var s := active_slot if slot < 1 else slot
	match key:
		"Q":
			match s:
				1: return "whirlwind_slash"
				2: return "multishot"
				3: return "timber_cleave"
				4: return "earth_shatter"
		"E":
			return "backflip_shot"
		"G":
			return "nature_heal"
		"R":
			match s:
				1: return "sword_wave"
				2: return "piercing_sun"
				3: return "throwing_axe"
				4: return "meteor_strike"
	return ""


func get_skill_hud_info(key: String, slot: int = -1) -> Dictionary:
	var tid := get_skill_talent_id(key, slot)
	if tid == "" or not TALENT_DB.has(tid):
		return {"id": "", "name": key, "short": key, "desc": "", "mp": 0.0, "cd": 0.0}
	var d: Dictionary = TALENT_DB[tid]
	return {
		"id": tid,
		"name": String(d.get("name", key)),
		"short": String(d.get("short", key)),
		"desc": String(d.get("desc", "")),
		"mp": float(d.get("mp", 0.0)),
		"cd": float(d.get("cd", 0.0))
	}


func is_skill_unlocked(key: String, slot: int = -1) -> bool:
	var tid := get_skill_talent_id(key, slot)
	return tid != "" and has_talent(tid)


func can_unlock_talent(talent_id: String) -> bool:
	if has_talent(talent_id) or talent_points <= 0:
		return false
	if not TALENT_DB.has(talent_id):
		return false
	var prereq: String = TALENT_DB[talent_id]["prereq"]
	if prereq != "" and not has_talent(prereq):
		return false
	return true


func unlock_talent(talent_id: String) -> bool:
	if not can_unlock_talent(talent_id):
		return false
	talent_points -= 1
	unlocked_talents[talent_id] = true
	var info: Dictionary = TALENT_DB[talent_id]
	toast_requested.emit("解锁天赋：%s" % info["name"], info["desc"], Color(0.95, 0.82, 0.35))
	talents_changed.emit()
	stats_changed.emit()
	return true


func reset_talents() -> int:
	var refunded := 0
	for tid in unlocked_talents.keys():
		if bool(unlocked_talents[tid]):
			refunded += 1
	if refunded <= 0:
		return 0
	unlocked_talents.clear()
	talent_points += refunded
	toast_requested.emit("已重置全部天赋", "已返还 %d 点天赋点，可重新自由搭配流派" % refunded, Color(0.95, 0.86, 0.45))
	talents_changed.emit()
	stats_changed.emit()
	return refunded


func set_active_slot(slot: int) -> void:
	if slot < 1 or slot > 4:
		return
	active_slot = slot
	weapon_changed.emit(slot)


func can_cast_skill(key: String, mp_cost: float) -> bool:
	if not is_skill_unlocked(key):
		return false
	if skill_cooldowns.get(key, 0.0) > 0.0:
		return false
	return mp >= mp_cost


func consume_skill(key: String, mp_cost: float, cd: float) -> void:
	mp = maxf(0.0, mp - mp_cost)
	skill_cooldowns[key] = cd
	skill_max_cooldowns[key] = cd
	stats_changed.emit()


func heal_hp(amount: float) -> void:
	hp = minf(float(get_max_hp()), hp + amount)
	stats_changed.emit()


func restore_mp(amount: float) -> void:
	mp = minf(float(get_max_mp()), mp + amount)
	stats_changed.emit()


func take_damage(amount: float) -> bool:
	hp = maxf(0.0, hp - amount)
	stats_changed.emit()
	return hp <= 0.0


func use_red_potion() -> bool:
	if get_item_count("red_potion") <= 0:
		toast_requested.emit("没有活力红药水", "可在伊尔薇亚小镇杂货铺购买或合成", Color(0.92, 0.45, 0.38))
		return false
	if hp >= float(get_max_hp()) - 0.5:
		toast_requested.emit("生命值已满", "无需饮用红药水", Color(0.75, 0.85, 0.72))
		return false
	remove_item("red_potion", 1)
	heal_hp(45.0)
	AudioSynth.play_heal()
	toast_requested.emit("饮用活力红药水", "恢复了 45 点生命值", Color(0.96, 0.44, 0.46))
	return true


func use_berry() -> bool:
	if get_item_count("berry") <= 0:
		return false
	remove_item("berry", 1)
	heal_hp(18.0)
	AudioSynth.play_heal()
	toast_requested.emit("食用林间甜莓", "恢复了 18 点生命值", Color(0.95, 0.52, 0.6))
	return true


func add_gold(amount: int) -> void:
	if amount <= 0:
		return
	gold += amount
	stats_changed.emit()


func spend_gold(amount: int) -> bool:
	if gold < amount:
		return false
	gold -= amount
	stats_changed.emit()
	return true


func add_xp(amount: int) -> void:
	if amount <= 0:
		return
	xp += amount
	var leveled := false
	while xp >= get_exp_to_next() and level < 20:
		xp -= get_exp_to_next()
		level += 1
		talent_points += 1
		hp = float(get_max_hp())
		mp = float(get_max_mp())
		leveled = true
		toast_requested.emit(
			"↑ 升到了 %d 级！生命、攻击增强了" % level,
			"获得 1 天赋点（现剩 %d 点），按 N 打开天赋树" % talent_points,
			Color(0.98, 0.86, 0.38)
		)
	if leveled:
		AudioSynth.play_level_up()
		talents_changed.emit()
	stats_changed.emit()


# --- Inventory ---
func get_item_count(item_id: String) -> int:
	return int(inventory.get(item_id, 0))


func add_item(item_id: String, count: int = 1, notify: bool = true) -> void:
	if count <= 0:
		return
	inventory[item_id] = get_item_count(item_id) + count
	inventory_changed.emit()
	if notify:
		pickup_notified.emit(item_id, count)
	_sync_collect_quests()


func remove_item(item_id: String, count: int = 1) -> bool:
	var cur := get_item_count(item_id)
	if cur < count:
		return false
	var next := cur - count
	if next <= 0:
		inventory.erase(item_id)
	else:
		inventory[item_id] = next
	inventory_changed.emit()
	_sync_collect_quests()
	return true


# --- Quests & Commissions ---
func accept_quest(quest_id: String, silent: bool = false) -> bool:
	if active_quests.has(quest_id) or completed_quests.has(quest_id):
		return false
	if not QUEST_TEMPLATES.has(quest_id):
		return false
	var tpl: Dictionary = QUEST_TEMPLATES[quest_id]
	var progress := 0
	if tpl["target_type"] == "collect":
		progress = mini(int(tpl["required"]), get_item_count(String(tpl["target_id"])))
	active_quests[quest_id] = {
		"id": quest_id,
		"progress": progress
	}
	quests_changed.emit()
	if not silent:
		toast_requested.emit("接取委托：%s" % tpl["title"], tpl["desc"], Color(0.95, 0.86, 0.56))
	return true


func notify_enemy_killed(enemy_kind: String) -> void:
	var to_complete: Array[String] = []
	for qid in active_quests.keys():
		var tpl: Dictionary = QUEST_TEMPLATES[qid]
		if tpl["target_type"] == "kill" and tpl["target_id"] == enemy_kind:
			var q: Dictionary = active_quests[qid]
			q["progress"] = mini(int(tpl["required"]), int(q["progress"]) + 1)
			if int(q["progress"]) >= int(tpl["required"]) and bool(tpl["auto_complete"]):
				to_complete.append(qid)
	quests_changed.emit()
	for qid in to_complete:
		complete_quest(qid)


func notify_town_visited() -> void:
	if active_quests.has("visit_town"):
		active_quests["visit_town"]["progress"] = 1
		complete_quest("visit_town")


func _sync_collect_quests() -> void:
	var changed := false
	for qid in active_quests.keys():
		var tpl: Dictionary = QUEST_TEMPLATES[qid]
		if tpl["target_type"] == "collect":
			var have := mini(int(tpl["required"]), get_item_count(String(tpl["target_id"])))
			if int(active_quests[qid]["progress"]) != have:
				active_quests[qid]["progress"] = have
				changed = true
	if changed:
		quests_changed.emit()


func is_quest_ready_to_turn_in(quest_id: String) -> bool:
	if not active_quests.has(quest_id):
		return false
	var tpl: Dictionary = QUEST_TEMPLATES[quest_id]
	return int(active_quests[quest_id]["progress"]) >= int(tpl["required"])


func complete_quest(quest_id: String) -> bool:
	if not active_quests.has(quest_id):
		return false
	var tpl: Dictionary = QUEST_TEMPLATES[quest_id]
	if tpl["target_type"] == "collect":
		if get_item_count(String(tpl["target_id"])) < int(tpl["required"]):
			return false
		remove_item(String(tpl["target_id"]), int(tpl["required"]))

	active_quests.erase(quest_id)
	completed_quests[quest_id] = true

	var mult := get_commission_mult() if tpl["kind"] == "commission" else 1.0
	var xp_gain := roundi(float(tpl["reward_xp"]) * mult)
	var gold_gain := roundi(float(tpl["reward_gold"]) * mult)
	add_gold(gold_gain)
	AudioSynth.play_quest_complete()
	toast_requested.emit(
		"委托完成：%s" % tpl["title"],
		"%d 级 ★ 经验 +%d ｜ 金币 +%d" % [level, xp_gain, gold_gain],
		Color(0.76, 0.94, 0.45)
	)
	add_xp(xp_gain)
	quests_changed.emit()
	return true


func trigger_first_alert_tutorial() -> void:
	if alert_tutorial_shown:
		return
	alert_tutorial_shown = true
	alert_tutorial_triggered.emit()


func rest_at_campfire() -> void:
	day += 1
	time_hours = 7.0
	hp = float(get_max_hp())
	mp = float(get_max_mp())
	AudioSynth.play_heal()
	stats_changed.emit()
	time_changed.emit()
	toast_requested.emit("在篝火旁安眠至清晨", "第 %d 日 07:00 ｜ 生命与法力已完全恢复" % day, Color(1.0, 0.84, 0.48))
	save_game()


func get_formatted_clock() -> String:
	var h := int(floor(time_hours)) % 24
	var m := int(floor((time_hours - floor(time_hours)) * 60.0))
	var icon := "☀"
	if time_hours >= 19.5 or time_hours < 5.5:
		icon = "🌙"
	elif time_hours >= 17.0:
		icon = "🌅"
	return "%s %d日 %02d:%02d" % [icon, day, h, m]


func upgrade_weapons() -> bool:
	if weapon_upgrade >= 5:
		toast_requested.emit("武器已达最高强化 +5", "风语长弓与银锋铁剑已臻化境", Color(0.95, 0.84, 0.42))
		return false
	var crystal_cost := 1 + int(weapon_upgrade / 2)
	var gold_cost := 18 + weapon_upgrade * 14
	if get_item_count("bee_crystal") < crystal_cost or gold < gold_cost:
		toast_requested.emit("材料或金币不足", "需要 野蜂的结晶 ×%d 与 %d 金币" % [crystal_cost, gold_cost], Color(0.95, 0.5, 0.4))
		return false
	remove_item("bee_crystal", crystal_cost)
	spend_gold(gold_cost)
	weapon_upgrade += 1
	AudioSynth.play_level_up()
	stats_changed.emit()
	toast_requested.emit("铁匠打造成功！武器 +%d" % weapon_upgrade, "攻击力提升 +4（当前总攻击 %d）" % get_base_atk(), Color(1.0, 0.85, 0.36))
	return true


func craft_red_potion() -> bool:
	if get_item_count("slime_gel") < 2 or gold < 4:
		toast_requested.emit("材料不足", "合成活力红药水需要 史莱姆黏液 ×2 与 4 金币", Color(0.95, 0.5, 0.4))
		return false
	remove_item("slime_gel", 2)
	spend_gold(4)
	add_item("red_potion", 1, true)
	AudioSynth.play_pickup()
	return true


# --- Save / Load JSON ---
func save_game(player_pos: Vector3 = Vector3.INF) -> bool:
	if player_pos != Vector3.INF:
		player_saved_pos = player_pos
		has_saved_pos = true
	var payload := {
		"level": level,
		"xp": xp,
		"hp": hp,
		"mp": mp,
		"gold": gold,
		"talent_points": talent_points,
		"weapon_upgrade": weapon_upgrade,
		"active_slot": active_slot,
		"unlocked_talents": unlocked_talents,
		"inventory": inventory,
		"active_quests": active_quests,
		"completed_quests": completed_quests,
		"day": day,
		"time_hours": time_hours,
		"alert_tutorial_shown": alert_tutorial_shown,
		"player_pos": [player_saved_pos.x, player_saved_pos.y, player_saved_pos.z]
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return false
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = parsed
	level = int(d.get("level", 1))
	xp = int(d.get("xp", 0))
	hp = float(d.get("hp", get_max_hp()))
	mp = float(d.get("mp", get_max_mp()))
	gold = int(d.get("gold", 4))
	talent_points = int(d.get("talent_points", 1))
	weapon_upgrade = int(d.get("weapon_upgrade", 0))
	active_slot = int(d.get("active_slot", 2))
	unlocked_talents = d.get("unlocked_talents", {}).duplicate()
	inventory = d.get("inventory", {"red_potion": 3}).duplicate()
	active_quests = d.get("active_quests", {}).duplicate(true)
	completed_quests = d.get("completed_quests", {}).duplicate()
	day = int(d.get("day", 1))
	time_hours = float(d.get("time_hours", 15.5))
	alert_tutorial_shown = bool(d.get("alert_tutorial_shown", false))
	var pos_arr: Variant = d.get("player_pos", null)
	if typeof(pos_arr) == TYPE_ARRAY and (pos_arr as Array).size() == 3:
		player_saved_pos = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
		has_saved_pos = true

	stats_changed.emit()
	inventory_changed.emit()
	quests_changed.emit()
	talents_changed.emit()
	weapon_changed.emit(active_slot)
	time_changed.emit()
	return true


func has_save_file() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func _ensure_input_map() -> void:
	var key_bindings := {
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE],
		"sprint": [KEY_SHIFT],
		"slot_1": [KEY_1],
		"slot_2": [KEY_2],
		"slot_3": [KEY_3],
		"slot_4": [KEY_4],
		"skill_q": [KEY_Q],
		"skill_e": [KEY_E],
		"skill_g": [KEY_G],
		"skill_r": [KEY_R],
		"use_potion": [KEY_F],
		"interact": [KEY_ENTER, KEY_T],
		"ui_inventory": [KEY_I],
		"ui_character": [KEY_C],
		"ui_map": [KEY_M],
		"ui_quests": [KEY_L],
		"ui_talents": [KEY_N],
		"ui_pause": [KEY_ESCAPE]
	}
	for action in key_bindings.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for keycode in key_bindings[action]:
			var ev := InputEventKey.new()
			ev.keycode = keycode
			if not InputMap.action_has_event(action, ev):
				InputMap.action_add_event(action, ev)

	var mouse_bindings := {
		"attack": MOUSE_BUTTON_LEFT,
		"charge_attack": MOUSE_BUTTON_RIGHT
	}
	for action in mouse_bindings.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var mev := InputEventMouseButton.new()
		mev.button_index = mouse_bindings[action]
		if not InputMap.action_has_event(action, mev):
			InputMap.action_add_event(action, mev)
