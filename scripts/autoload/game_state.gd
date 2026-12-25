extends Node

## Central persistent RPG state matching the Elvia v0.5.0 GDD baseline + v0.6.0 Ch1-2 extensions:
## - Merges res://data/elvia_ch1_ch2_config.json via ContentLoader without breaking v0.5.0 lookups
## - 5-Element counter rules (wind -> wood -> water -> fire -> ice -> wind) & per-weapon infusion slots
## - Multi-objective prerequisite quest chain (clear_woodland_boss -> ch1_crystal_mystery -> ...)
## - Reserved Stage-2 interfaces for NPC affection, world flags, 6-plot farming, and pet companions
## - 100% backward-compatible v2 JSON Save/Load

signal stats_changed
signal inventory_changed
signal quests_changed
signal talents_changed
signal time_changed
signal weapon_changed(slot: int)
signal elements_changed
signal farm_changed
signal pet_changed
signal pet_adopted(pet_id: String)
signal crop_harvested(plot_indices: Array, summary: Dictionary)
signal loved_gift_given(npc_id: String, item_id: String, reaction_line: String)
signal social_changed
signal autosave_requested(reason: String)
signal graphics_settings_changed(grass_density: String, shadows_enabled: bool)
signal toast_requested(title: String, subtitle: String, accent: Color)
signal pickup_notified(item_id: String, count: int)
signal alert_tutorial_triggered

const ContentLoader := preload("res://scripts/autoload/content_loader.gd")
const SAVE_PATH := "user://elvia_arpg_save.json"
const SETTINGS_PATH := "user://elvia_settings.json"
const SAVE_VERSION := 2
const UNGIFTABLE_CATEGORIES := ["key_item", "quest_item", "element_gem"]
const PIE_RECIPE_BERRIES := 3
const PIE_RECIPE_GOLD := 6
const PET_WIND_FOX_ID := "pet_wind_fox"

const ALL_TOWN_NPC_IDS := ["erin", "barton", "mira", "lilian", "selena", "freya"]

const NPC_CHAT_LINES := {
	"erin": [
		"今天镇上的风很轻，公告板上的委托也井井有条。谢谢你一直帮忙照顾大家！",
		"南北两座木石拱桥修好后，大家过溪方便多了，傍晚去篝火边坐坐吧。",
		"伊尔薇亚虽然不大，但每个人都在用心经营着自己的小日子呢。"
	],
	"barton": [
		"叮当——听见这声清脆的回响了吗？火候刚好，你武器要是有磨损尽管拿来！",
		"溪水就在工坊门口，淬出来的剑刃比别处更韧更亮。",
		"风克木、木克水……赛琳娜那丫头的灵脉理论，打起铁来还真派上用场！"
	],
	"mira": [
		"遮阳伞下的茶桌刚擦干净，冒险累了随时来歇歇脚，热花茶管够哦。",
		"莉莉安今早送来的莓果派香味飘满整条巷子，客人们都赞不绝口呢！",
		"夜晚的篝火炖锅最暖胃了，睡饱觉明天才有力气继续探险。"
	],
	"lilian": [
		"暖阳农园的土可松软啦！每天记得浇水，睡一觉就能看见小嫩芽蹿高一截。",
		"甜莓派刚出炉时外壳酥脆、内馅酸甜，是我最拿手的招牌点心哦。",
		"风车转起来的时候，听着扇叶沙沙的风声，连揉面团都更有干劲了！"
	],
	"selena": [
		"古石井的水纹今天泛起很轻的青碧涟漪，说明风之灵脉趋于平稳了。",
		"别看我总埋头记笔记，你每次带回来的野外样本对我来说都珍贵极了。",
		"如果有空，我很想听听你在草甸和林间遇到的各种元素异象。"
	],
	"freya": [
		"风铃狐鼻子可灵了，草丛里藏着的战利品和甜莓都逃不过它的小耳朵！",
		"多摸摸它、喂点甜莓宠物饼干，亲密度上来后跑得比风还快呢。",
		"你的步法和拉弓越来越稳了，改天咱俩真得在草甸上比试比试箭术！"
	]
}

const NPC_ID_ALIASES := {
	"mayor": "erin",
	"shop": "barton",
	"inn": "mira",
	"erin": "erin",
	"barton": "barton",
	"mira": "mira",
	"lilian": "lilian",
	"selena": "selena",
	"freya": "freya"
}

const BASE_NPC_DB := {
	"erin": {
		"id": "erin",
		"name": "镇长 艾琳",
		"title": "伊尔薇亚镇长",
		"romanceable": false,
		"gift_preferences": {
			"loved": ["sweet_berry_pie", "jade_melon"],
			"liked": ["berry", "wind_feather", "sweet_berry_seed"],
			"disliked": ["slime_gel", "bee_stinger"]
		},
		"gift_hint": "最爱甜点与鲜果，比如「暖炉甜莓派」和「翡翠藤瓜」。",
		"default_greeting": "欢迎来到伊尔薇亚，年轻的旅人！暖阳草甸上的风今天格外柔和呢。"
	},
	"barton": {
		"id": "barton",
		"name": "铁匠 巴顿",
		"title": "蓝瓦铁匠铺 & 杂货铺",
		"romanceable": false,
		"gift_preferences": {
			"loved": ["bee_crystal", "wind_crystal_shard"],
			"liked": ["ore_chunk", "wood_branch", "thorn_vine"],
			"disliked": ["slime_gel"]
		},
		"gift_hint": "最爱稀有的锻造结晶，如「野蜂的结晶」与「高地风晶碎」。",
		"default_greeting": "想打造武器还是来点红药水？只要材料带齐，老头子我随时开炉！"
	},
	"mira": {
		"id": "mira",
		"name": "旅馆老板 米拉",
		"title": "绿瓦温馨旅馆",
		"romanceable": false,
		"gift_preferences": {
			"loved": ["sweet_berry_pie", "berry"],
			"liked": ["jade_melon", "red_potion", "pet_treat_berry"],
			"disliked": ["slime_gel", "ore_chunk"]
		},
		"gift_hint": "最爱香甜莓果与点心，送她「暖炉甜莓派」或「林间甜莓」准没错。",
		"default_greeting": "走累了就在广场中央的篝火旁休息吧，睡到明天清晨 07:00 就能彻底恢复精神！"
	}
}

const BASE_ITEM_DB := {
	"slime_gel": {
		"name": "史莱姆黏液",
		"category": "素材",
		"raw_category": "material",
		"sell_price": 4,
		"buy_price": 0,
		"stack_max": 99,
		"element": "none",
		"effect": {},
		"color": Color(0.36, 0.88, 0.68),
		"desc": "弹性十足的青绿色果冻黏液。可在城镇出售，或用于合成回复红药水。"
	},
	"bee_stinger": {
		"name": "野蜂的尾刺",
		"category": "素材",
		"raw_category": "material",
		"sell_price": 7,
		"buy_price": 0,
		"stack_max": 99,
		"element": "none",
		"effect": {},
		"color": Color(0.92, 0.68, 0.25),
		"desc": "锋利的琥珀色蜂刺。城镇委托常用采集品，也可出售换取金币。"
	},
	"bee_crystal": {
		"name": "野蜂的结晶",
		"category": "稀有素材",
		"raw_category": "rare_material",
		"sell_price": 22,
		"buy_price": 0,
		"stack_max": 99,
		"element": "wind",
		"effect": {},
		"color": Color(1.0, 0.82, 0.34),
		"desc": "凝聚自然风能的琥珀结晶。铁匠用于强化弓箭与铁剑的珍贵材料。"
	},
	"berry": {
		"name": "林间甜莓",
		"category": "采集物",
		"raw_category": "crop",
		"sell_price": 3,
		"buy_price": 0,
		"stack_max": 99,
		"element": "none",
		"effect": {"heal_hp": 18},
		"color": Color(0.92, 0.34, 0.44),
		"desc": "生长在林间小径灌木上的浆果，可直接食用回复 18 点生命。"
	},
	"wood_branch": {
		"name": "柔韧树枝",
		"category": "采集物",
		"raw_category": "material",
		"sell_price": 3,
		"buy_price": 0,
		"stack_max": 99,
		"element": "none",
		"effect": {},
		"color": Color(0.72, 0.52, 0.34),
		"desc": "风干的橡木枝条，可用于制作箭矢与工坊交易。"
	},
	"ore_chunk": {
		"name": "原铁矿石",
		"category": "采集物",
		"raw_category": "material",
		"sell_price": 6,
		"buy_price": 0,
		"stack_max": 99,
		"element": "none",
		"effect": {},
		"color": Color(0.62, 0.68, 0.78),
		"desc": "从草甸岩块开采出的原铁矿，适合出售给伊尔薇亚铁匠。"
	},
	"red_potion": {
		"name": "活力红药水",
		"category": "消耗品",
		"raw_category": "consumable",
		"sell_price": 6,
		"buy_price": 12,
		"stack_max": 99,
		"element": "none",
		"effect": {"heal_hp": 45},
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

const BASE_QUEST_TEMPLATES := {
	"visit_town": {
		"id": "visit_town",
		"title": "进镇拜访镇长艾琳",
		"kind": "main",
		"target_type": "talk",
		"target_id": "erin",
		"required": 1,
		"reward_xp": 30,
		"reward_gold": 15,
		"rewards": {"affection": {"erin": 5}},
		"auto_complete": true,
		"desc": "沿着乡间土路向东北方向抵达伊尔薇亚小镇，去广场拜访镇长艾琳。"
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

# Merged runtime databases (v0.5.0 base + res://data/elvia_ch1_ch2_config.json)
var ITEM_DB: Dictionary = {}
var QUEST_TEMPLATES: Dictionary = {}
var NPC_DB: Dictionary = {}
var MONSTER_DB: Dictionary = {}
var ELEMENT_SYSTEM: Dictionary = {}
var config_loaded: bool = false

# Core character attributes (strictly anchored to GDD)
var level: int = 1
var xp: int = 0
var hp: float = 106.0
var mp: float = 47.0
var gold: int = 4
var talent_points: int = 1
var weapon_upgrade: int = 0
var active_slot: int = 2 # Default: Bow

# v0.6.0 Elemental Weapon Infusion Slots (preserves +5 weapon_upgrade!)
var weapon_elements: Dictionary = {1: "none", 2: "none", 3: "none", 4: "none"}
var unlocked_elements: Dictionary = {}

var unlocked_talents: Dictionary = {}
var inventory: Dictionary = {}
var active_quests: Dictionary = {}
var completed_quests: Dictionary = {}
var available_quests: Dictionary = {} # Prerequisite-unlocked story/side quests awaiting NPC pickup

# Stage-2 persistent states (Affection, Daily Social, World Flags, 6-Plot Farm, Pet Companions)
var npc_affection: Dictionary = {}
var daily_social: Dictionary = {"day": 1, "talked": {}, "gifted": {}}
var world_flags: Dictionary = {}
var farm_plots: Array[Dictionary] = []
var pets_state: Dictionary = {"owned": [], "active_pet": "", "affection": {}, "deployed": true, "well_fox_feeds": 0, "petted_day": 0}
var move_speed_buff_timer: float = 0.0
var move_speed_buff_pct: float = 0.0

# Day & Time (Default: Day 1, 15:30 sunny afternoon)
var day: int = 1
var time_hours: float = 15.5
var time_paused: bool = false

# Tutorial & runtime tracking
var alert_tutorial_shown: bool = false
var active_aggro_count: int = 0
var player_saved_pos: Vector3 = Vector3(0.0, 0.0, 12.0)
var has_saved_pos: bool = false

# Graphics & user preferences (persisted separately in user://elvia_settings.json)
var graphics_grass_density: String = "high"
var graphics_shadows_enabled: bool = true

# Cooldowns tracked centrally for HUD display
var skill_cooldowns := {"Q": 0.0, "E": 0.0, "G": 0.0, "R": 0.0}
var skill_max_cooldowns := {"Q": 5.0, "E": 6.0, "G": 16.0, "R": 12.0}


func _ready() -> void:
	_load_content_config()
	_ensure_input_map()
	load_user_settings()
	reset_new_game()


func load_user_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	var gd := String(d.get("grass_density", "high"))
	if gd == "high" or gd == "medium" or gd == "low":
		graphics_grass_density = gd
	graphics_shadows_enabled = bool(d.get("shadows_enabled", true))
	if d.has("bgm_enabled"):
		AudioSynth.set_bgm_enabled(bool(d["bgm_enabled"]))
	if d.has("muted"):
		AudioSynth.set_muted(bool(d["muted"]))


func save_user_settings() -> bool:
	var payload := {
		"grass_density": graphics_grass_density,
		"shadows_enabled": graphics_shadows_enabled,
		"bgm_enabled": AudioSynth.bgm_enabled,
		"muted": AudioSynth.muted
	}
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true


func set_grass_density(density: String) -> void:
	if density != "high" and density != "medium" and density != "low":
		return
	graphics_grass_density = density
	save_user_settings()
	graphics_settings_changed.emit(graphics_grass_density, graphics_shadows_enabled)


func set_shadows_enabled(enabled: bool) -> void:
	graphics_shadows_enabled = enabled
	save_user_settings()
	graphics_settings_changed.emit(graphics_grass_density, graphics_shadows_enabled)


func request_autosave(reason: String) -> void:
	autosave_requested.emit(reason)


func _load_content_config() -> void:
	ITEM_DB = BASE_ITEM_DB.duplicate(true)
	QUEST_TEMPLATES = BASE_QUEST_TEMPLATES.duplicate(true)
	NPC_DB = BASE_NPC_DB.duplicate(true)
	MONSTER_DB = {}

	var cfg := ContentLoader.load_config()
	config_loaded = bool(cfg.get("loaded", false))
	ELEMENT_SYSTEM = (cfg.get("element_system", ContentLoader.DEFAULT_ELEMENT_SYSTEM) as Dictionary).duplicate(true)

	var new_items: Dictionary = cfg.get("items", {})
	for iid in new_items.keys():
		ITEM_DB[String(iid)] = (new_items[iid] as Dictionary).duplicate(true)

	var new_npcs: Dictionary = cfg.get("npcs", {})
	for nid in new_npcs.keys():
		NPC_DB[String(nid)] = (new_npcs[nid] as Dictionary).duplicate(true)

	var new_monsters: Dictionary = cfg.get("monsters", {})
	for mid in new_monsters.keys():
		MONSTER_DB[String(mid)] = (new_monsters[mid] as Dictionary).duplicate(true)

	var new_quests: Dictionary = cfg.get("quests", {})
	for qid in new_quests.keys():
		QUEST_TEMPLATES[String(qid)] = (new_quests[qid] as Dictionary).duplicate(true)


func _process(delta: float) -> void:
	# Tick skill cooldowns
	for k in skill_cooldowns.keys():
		if skill_cooldowns[k] > 0.0:
			skill_cooldowns[k] = maxf(0.0, skill_cooldowns[k] - delta)

	# Tick food move speed buff (e.g. Sweet Berry Pie)
	if move_speed_buff_timer > 0.0:
		move_speed_buff_timer = maxf(0.0, move_speed_buff_timer - delta)
		if move_speed_buff_timer <= 0.0 and move_speed_buff_pct > 0.0:
			move_speed_buff_pct = 0.0
			stats_changed.emit()

	# Passive gentle MP regeneration
	var max_m := get_max_mp()
	if mp < max_m:
		mp = minf(max_m, mp + delta * 2.1)

	# Gentle day/night clock (~1.5 in-game minutes per real second)
	if not time_paused:
		time_hours += (delta * 1.5) / 60.0
		if time_hours >= 24.0:
			time_hours -= 24.0
			advance_day_rollover(true)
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
	weapon_elements = {1: "none", 2: "none", 3: "none", 4: "none"}
	unlocked_elements.clear()
	unlocked_talents.clear()
	inventory = {
		"red_potion": 3
	}
	active_quests.clear()
	completed_quests.clear()
	available_quests.clear()
	npc_affection.clear()
	world_flags.clear()
	_init_farm_plots()
	pets_state = {"owned": [], "active_pet": "", "affection": {}, "deployed": true, "well_fox_feeds": 0, "petted_day": 0}
	move_speed_buff_timer = 0.0
	move_speed_buff_pct = 0.0

	day = 1
	daily_social = {"day": day, "talked": {}, "gifted": {}}
	time_hours = 15.5
	alert_tutorial_shown = false
	active_aggro_count = 0
	has_saved_pos = false
	player_saved_pos = Vector3(0.0, 0.0, 12.0)
	for k in skill_cooldowns.keys():
		skill_cooldowns[k] = 0.0

	# Initial active quest focuses strictly on the cozy town main chain (clear_slimes stays optional on the board!)
	accept_quest("visit_town", true)

	stats_changed.emit()
	inventory_changed.emit()
	quests_changed.emit()
	talents_changed.emit()
	weapon_changed.emit(active_slot)
	elements_changed.emit()
	farm_changed.emit()
	pet_changed.emit()
	social_changed.emit()
	time_changed.emit()


func _init_farm_plots() -> void:
	farm_plots.clear()
	for idx in 6:
		farm_plots.append({
			"plot_id": idx,
			"seed_id": "",
			"days_grown": 0,
			"watered_today": false,
			"ready": false
		})


# --- Canonical NPC Helpers ---
func canonical_npc_id(raw_id: String) -> String:
	return String(NPC_ID_ALIASES.get(raw_id, raw_id))


func get_npc_info(raw_id: String) -> Dictionary:
	var cid := canonical_npc_id(raw_id)
	return NPC_DB.get(cid, {"id": cid, "name": cid, "title": "", "default_greeting": ""})


func get_npc_display_name(raw_id: String) -> String:
	var info := get_npc_info(raw_id)
	return String(info.get("name", raw_id))


func get_npc_gift_hint(raw_id: String) -> String:
	var info := get_npc_info(raw_id)
	var hint := String(info.get("gift_hint", ""))
	if hint != "":
		return hint
	var prefs: Dictionary = info.get("gift_preferences", {}) if typeof(info.get("gift_preferences", null)) == TYPE_DICTIONARY else {}
	var loved: Array = prefs.get("loved", []) if typeof(prefs.get("loved", null)) == TYPE_ARRAY else []
	for iid_v in loved:
		var iid := String(iid_v)
		if ITEM_DB.has(iid):
			return "据说很喜欢「%s」。" % String(ITEM_DB[iid].get("name", iid))
	return "似乎喜欢新鲜的农园作物或甜莓点心。"


# --- 5-Element Counter Rules & Weapon Infusion Slots ---
func get_element_label(elem: String) -> String:
	return String(ContentLoader.ELEMENT_LABELS.get(elem, "无属性"))


func get_element_color(elem: String, fallback: Color = Color.WHITE) -> Color:
	var fx_colors: Dictionary = ELEMENT_SYSTEM.get("fx_colors", {})
	if elem != "" and elem != "none" and fx_colors.has(elem):
		return Color(String(fx_colors[elem]))
	return fallback


func get_counter_target(elem: String) -> String:
	var cycle: Dictionary = ELEMENT_SYSTEM.get("counter_cycle", {})
	return String(cycle.get(elem, ""))


func get_element_damage_info(atk_element: String, def_element: String) -> Dictionary:
	var mults: Dictionary = ELEMENT_SYSTEM.get("damage_multipliers", {})
	var m_neutral := float(mults.get("neutral", 1.0))
	if atk_element == "" or atk_element == "none" or def_element == "" or def_element == "none":
		return {"mult": m_neutral, "relation": "neutral"}

	var cycle: Dictionary = ELEMENT_SYSTEM.get("counter_cycle", {})
	if String(cycle.get(atk_element, "")) == def_element:
		return {"mult": float(mults.get("counter", 1.5)), "relation": "counter"}
	if atk_element == def_element:
		return {"mult": float(mults.get("same_element", 0.6)), "relation": "same_element"}
	if String(cycle.get(def_element, "")) == atk_element:
		return {"mult": float(mults.get("resisted", 0.6)), "relation": "resisted"}
	return {"mult": m_neutral, "relation": "neutral"}


func get_weapon_element(slot: int = -1) -> String:
	var s := active_slot if slot < 1 else slot
	return String(weapon_elements.get(s, "none"))


func get_weapon_fx_color(slot: int, fallback: Color) -> Color:
	var elem := get_weapon_element(slot)
	if elem == "" or elem == "none":
		return fallback
	return get_element_color(elem, fallback)


func is_element_unlocked(elem: String) -> bool:
	if elem == "" or elem == "none":
		return true
	if bool(unlocked_elements.get(elem, false)):
		return true
	return get_item_count("gem_%s_stone" % elem) > 0


func get_unlocked_element_list() -> Array[String]:
	var out: Array[String] = []
	for e_v in ELEMENT_SYSTEM.get("elements", []):
		var elem := String(e_v)
		if is_element_unlocked(elem):
			out.append(elem)
	return out


func set_weapon_element(slot: int, elem: String) -> bool:
	if slot < 1 or slot > 4:
		return false
	var target_elem := elem if elem != "" else "none"
	if target_elem != "none" and not is_element_unlocked(target_elem):
		toast_requested.emit("尚未拥有该元素灵石", "需先锻造或解锁「%s之灵石」" % get_element_label(target_elem), Color(0.95, 0.52, 0.4))
		return false
	weapon_elements[slot] = target_elem
	var wname := String(WEAPON_SLOTS[slot]["name"])
	if target_elem == "none":
		toast_requested.emit("已卸下元素灵石", "%s 恢复为无属性基础形态" % wname, Color(0.82, 0.84, 0.78))
	else:
		var lbl := get_element_label(target_elem)
		var ctr := get_element_label(get_counter_target(target_elem))
		toast_requested.emit("附魔成功：%s [%s]" % [wname, lbl], "攻击附带%s属性（克制%s属性 1.5×）" % [lbl, ctr], get_element_color(target_elem, Color("#5eead4")))
		notify_quest_event("craft_infuse", "gem_%s_stone" % target_elem, 1)
	elements_changed.emit()
	weapon_changed.emit(active_slot)
	stats_changed.emit()
	return true


func craft_element_gem(elem: String) -> bool:
	var core_id := "%s_core" % elem
	var gem_id := "gem_%s_stone" % elem
	if is_element_unlocked(elem):
		toast_requested.emit("已拥有%s之灵石" % get_element_label(elem), "可直接镶嵌至任意基础武器（可重复切换）", get_element_color(elem, Color("#5eead4")))
		return false
	if get_item_count(core_id) < 1 or get_item_count("ore_chunk") < 3:
		toast_requested.emit("材料不足", "锻造「%s之灵石」需要 %s ×1 + 原铁矿石 ×3" % [get_element_label(elem), String(ITEM_DB.get(core_id, {"name": core_id})["name"])], Color(0.95, 0.5, 0.4))
		return false
	remove_item(core_id, 1)
	remove_item("ore_chunk", 3)
	unlocked_elements[elem] = true
	if ITEM_DB.has(gem_id) and get_item_count(gem_id) <= 0:
		add_item(gem_id, 1, true)
	unlock_flag("system_weapon_infusion")
	unlock_flag("element_%s_unlocked" % elem)
	AudioSynth.play_level_up()
	toast_requested.emit("锻造成功：%s之灵石！" % get_element_label(elem), "现可在铁匠铺随时镶嵌至任意武器", get_element_color(elem, Color("#5eead4")))
	notify_quest_event("craft_infuse", gem_id, 1)
	elements_changed.emit()
	stats_changed.emit()
	return true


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
	var base := 1.12 if has_talent("swift_wind") else 1.0
	if move_speed_buff_timer > 0.0 and move_speed_buff_pct > 0.0:
		base *= (1.0 + move_speed_buff_pct)
	return base


func get_draw_move_penalty() -> float:
	return 0.82 if has_talent("swift_wind") else 0.65


func get_jump_mult() -> float:
	return 1.15 if has_talent("nimble_leap") else 1.0


func get_drop_rate_bonus() -> float:
	return 0.20 if has_talent("treasure_sense") else 0.0


func get_pet_pickup_bonus() -> float:
	if not is_pet_deployed():
		return 0.0
	var aff := get_pet_affection(PET_WIND_FOX_ID)
	return 2.2 + minf(1.5, float(aff) * 0.015)


func get_pet_fetch_radius() -> float:
	if not is_pet_deployed():
		return 0.0
	var aff := get_pet_affection(PET_WIND_FOX_ID)
	return 9.5 + minf(3.0, float(aff) * 0.03)


func get_pickup_radius() -> float:
	return 3.5 * (1.40 if has_talent("treasure_sense") else 1.0) + get_pet_pickup_bonus()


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
	return use_consumable_item("berry")


func use_consumable_item(item_id: String) -> bool:
	if item_id == "red_potion":
		return use_red_potion()
	if get_item_count(item_id) <= 0:
		return false
	var info: Dictionary = ITEM_DB.get(item_id, {})
	var eff: Dictionary = info.get("effect", {})
	var heal_amt := float(eff.get("heal_hp", 0.0))
	var spd_pct := float(eff.get("buff_move_speed_pct", 0.0))
	if heal_amt <= 0.0 and spd_pct <= 0.0:
		return false
	remove_item(item_id, 1)
	if heal_amt > 0.0:
		heal_hp(heal_amt)
	var sub_parts: Array[String] = []
	if heal_amt > 0.0:
		sub_parts.append("恢复了 %d 点生命值" % roundi(heal_amt))
	if spd_pct > 0.0:
		var dur := float(eff.get("duration_sec", 180.0))
		move_speed_buff_pct = spd_pct / 100.0
		move_speed_buff_timer = maxf(move_speed_buff_timer, dur)
		sub_parts.append("移速 +%.0f%%（%ds）" % [spd_pct, roundi(dur)])
		stats_changed.emit()
	AudioSynth.play_heal()
	toast_requested.emit("食用%s" % String(info.get("name", item_id)), " ｜ ".join(sub_parts), Color(0.95, 0.58, 0.52))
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
			"升级！升到了 %d 级，生命与攻击增强了" % level,
			"获得 1 天赋点（现剩 %d 点），按 N 打开天赋树" % talent_points,
			Color(0.98, 0.86, 0.38)
		)
	if leveled:
		AudioSynth.play_level_up()
		talents_changed.emit()
	stats_changed.emit()


# --- Stage-2 Systems: Affection, Daily Social & Gifting, 6-Plot Farming, and Pet Companion ---
func add_affection(raw_npc_id: String, delta: int) -> void:
	if delta == 0:
		return
	var cid := canonical_npc_id(raw_npc_id)
	npc_affection[cid] = maxi(0, int(npc_affection.get(cid, 0)) + delta)
	social_changed.emit()
	stats_changed.emit()


func get_affection(raw_npc_id: String) -> int:
	return int(npc_affection.get(canonical_npc_id(raw_npc_id), 0))


func get_affection_rank(raw_npc_id: String) -> String:
	var aff := get_affection(raw_npc_id)
	var rom := is_npc_romanceable(raw_npc_id)
	if aff >= 100:
		return "心意相通" if rom else "挚交信赖"
	if aff >= 50:
		return "亲密挚友"
	if aff >= 20:
		return "熟稔伙伴"
	return "初识"


func is_npc_romanceable(raw_npc_id: String) -> bool:
	var info := get_npc_info(raw_npc_id)
	return bool(info.get("romanceable", false))


func _ensure_daily_social_day() -> void:
	if typeof(daily_social) != TYPE_DICTIONARY:
		daily_social = {"day": day, "talked": {}, "gifted": {}}
	if int(daily_social.get("day", -1)) != day:
		daily_social = {"day": day, "talked": {}, "gifted": {}}
	if typeof(daily_social.get("talked", null)) != TYPE_DICTIONARY:
		daily_social["talked"] = {}
	if typeof(daily_social.get("gifted", null)) != TYPE_DICTIONARY:
		daily_social["gifted"] = {}


func _reset_daily_social() -> void:
	daily_social = {"day": day, "talked": {}, "gifted": {}}


func can_chat_npc_today(raw_npc_id: String) -> bool:
	_ensure_daily_social_day()
	var cid := canonical_npc_id(raw_npc_id)
	return not bool((daily_social["talked"] as Dictionary).get(cid, false))


func can_gift_npc_today(raw_npc_id: String) -> bool:
	_ensure_daily_social_day()
	var cid := canonical_npc_id(raw_npc_id)
	return not bool((daily_social["gifted"] as Dictionary).get(cid, false))


func is_item_giftable(item_id: String) -> bool:
	if not ITEM_DB.has(item_id):
		return false
	var info: Dictionary = ITEM_DB[item_id]
	var raw_cat := String(info.get("raw_category", "material"))
	return not UNGIFTABLE_CATEGORIES.has(raw_cat)


func get_giftable_inventory_items() -> Array[String]:
	var out: Array[String] = []
	for iid_v in inventory.keys():
		var iid := String(iid_v)
		if get_item_count(iid) > 0 and is_item_giftable(iid):
			out.append(iid)
	out.sort()
	return out


func evaluate_npc_gift(raw_npc_id: String, item_id: String) -> Dictionary:
	var info := get_npc_info(raw_npc_id)
	var prefs: Dictionary = info.get("gift_preferences", {}) if typeof(info.get("gift_preferences", null)) == TYPE_DICTIONARY else {}
	var loved: Array = prefs.get("loved", []) if typeof(prefs.get("loved", null)) == TYPE_ARRAY else []
	var liked: Array = prefs.get("liked", []) if typeof(prefs.get("liked", null)) == TYPE_ARRAY else []
	var disliked: Array = prefs.get("disliked", []) if typeof(prefs.get("disliked", null)) == TYPE_ARRAY else []
	if loved.has(item_id):
		return {"tier": "loved", "delta": 20, "label": "最爱"}
	if liked.has(item_id):
		return {"tier": "liked", "delta": 10, "label": "喜欢"}
	if disliked.has(item_id):
		return {"tier": "disliked", "delta": -5, "label": "不喜欢"}
	return {"tier": "neutral", "delta": 5, "label": "普通"}


func chat_with_npc(raw_npc_id: String) -> Dictionary:
	_ensure_daily_social_day()
	var cid := canonical_npc_id(raw_npc_id)
	if not NPC_DB.has(cid):
		return {"ok": false, "reason": "unknown_npc", "delta": 0, "line": ""}
	var lines: Array = NPC_CHAT_LINES.get(cid, [String(get_npc_info(cid).get("default_greeting", "你好呀！"))])
	var line := String(lines[(day + get_affection(cid)) % maxi(1, lines.size())])
	if not can_chat_npc_today(cid):
		return {"ok": false, "reason": "already_talked", "delta": 0, "affection": get_affection(cid), "line": line}
	(daily_social["talked"] as Dictionary)[cid] = true
	add_affection(cid, 5)
	AudioSynth.play_pickup()
	var dname := get_npc_display_name(cid)
	toast_requested.emit("与 %s 闲聊" % dname, "好感度 +5（当前好感 %d）" % get_affection(cid), Color(0.95, 0.72, 0.78))
	return {"ok": true, "delta": 5, "affection": get_affection(cid), "line": line}


func give_gift_to_npc(raw_npc_id: String, item_id: String) -> Dictionary:
	_ensure_daily_social_day()
	var cid := canonical_npc_id(raw_npc_id)
	if not NPC_DB.has(cid):
		return {"ok": false, "reason": "unknown_npc", "delta": 0, "line": ""}
	if not is_item_giftable(item_id):
		toast_requested.emit("不可赠送关键道具", "关键物品、任务物品与元素灵石受保护，无法作为礼物送出", Color(0.95, 0.48, 0.40))
		return {"ok": false, "reason": "ungiftable_item", "delta": 0, "affection": get_affection(cid), "line": ""}
	if not can_gift_npc_today(cid):
		return {"ok": false, "reason": "already_gifted", "delta": 0, "affection": get_affection(cid), "line": ""}
	if get_item_count(item_id) < 1:
		return {"ok": false, "reason": "missing_item", "delta": 0, "affection": get_affection(cid), "line": ""}

	var eval_res := evaluate_npc_gift(cid, item_id)
	var tier := String(eval_res["tier"])
	var delta := int(eval_res["delta"])
	var tier_label := String(eval_res["label"])
	var item_name := String(ITEM_DB[item_id].get("name", item_id))
	var dname := get_npc_display_name(cid)

	remove_item(item_id, 1)
	(daily_social["gifted"] as Dictionary)[cid] = true
	add_affection(cid, delta)
	unlock_flag("gifted_any_npc")
	notify_quest_event("give_gift", "any_npc", 1)
	notify_quest_event("give_gift", cid, 1)

	var reaction := ""
	var toast_col := Color(0.95, 0.76, 0.62)
	match tier:
		"loved":
			reaction = "天哪，竟然是「%s」？！这正是我最喜欢的，太谢谢你了！" % item_name
			toast_col = Color(1.0, 0.74, 0.62)
			AudioSynth.play_loved_gift()
			loved_gift_given.emit(cid, item_id, reaction)
		"liked":
			reaction = "「%s」真不错呀，我会好好收下的，谢谢你的心意！" % item_name
			toast_col = Color(0.74, 0.94, 0.62)
			AudioSynth.play_pickup()
		"disliked":
			reaction = "呃……「%s」我平时不太习惯收呢，不过还是谢啦。" % item_name
			toast_col = Color(0.84, 0.62, 0.56)
			AudioSynth.play_ui_click()
		_:
			reaction = "送我「%s」吗？真客气，收下啦！" % item_name
			toast_col = Color(0.90, 0.86, 0.68)
			AudioSynth.play_pickup()

	var sign_txt := "+%d" % delta if delta >= 0 else "%d" % delta
	toast_requested.emit("赠礼：%s → %s（%s）" % [item_name, dname, tier_label], "好感度 %s（当前好感 %d）" % [sign_txt, get_affection(cid)], toast_col)
	return {"ok": true, "tier": tier, "label": tier_label, "delta": delta, "affection": get_affection(cid), "line": reaction}


func unlock_flag(flag_id: String) -> void:
	if flag_id == "":
		return
	world_flags[flag_id] = true


func has_flag(flag_id: String) -> bool:
	return bool(world_flags.get(flag_id, false))


func _normalize_pets_state() -> void:
	if typeof(pets_state) != TYPE_DICTIONARY:
		pets_state = {}
	if typeof(pets_state.get("owned", null)) != TYPE_ARRAY:
		pets_state["owned"] = []
	if typeof(pets_state.get("affection", null)) != TYPE_DICTIONARY:
		pets_state["affection"] = {}
	if not pets_state.has("active_pet"):
		pets_state["active_pet"] = ""
	if not pets_state.has("deployed"):
		pets_state["deployed"] = true
	if not pets_state.has("well_fox_feeds"):
		pets_state["well_fox_feeds"] = 2 if (pets_state["owned"] as Array).has(PET_WIND_FOX_ID) else 0
	if not pets_state.has("petted_day"):
		pets_state["petted_day"] = 0
	if (pets_state["owned"] as Array).has(PET_WIND_FOX_ID):
		pets_state["well_fox_feeds"] = maxi(2, int(pets_state["well_fox_feeds"]))
		if String(pets_state.get("active_pet", "")) == "":
			pets_state["active_pet"] = PET_WIND_FOX_ID


func has_pet(pet_id: String = PET_WIND_FOX_ID) -> bool:
	_normalize_pets_state()
	return (pets_state["owned"] as Array).has(pet_id)


func is_pet_deployed() -> bool:
	_normalize_pets_state()
	return has_pet(PET_WIND_FOX_ID) and bool(pets_state.get("deployed", true)) and String(pets_state.get("active_pet", "")) == PET_WIND_FOX_ID


func set_pet_deployed(deployed: bool) -> bool:
	if not has_pet(PET_WIND_FOX_ID):
		return false
	_normalize_pets_state()
	pets_state["deployed"] = deployed
	if deployed:
		pets_state["active_pet"] = PET_WIND_FOX_ID
		toast_requested.emit("幼年风铃狐已出战", "随行拾取半径提升至 %.1f 米，并会主动叼回掉落物！" % get_pickup_radius(), Color(0.58, 0.94, 0.84))
	else:
		toast_requested.emit("幼年风铃狐已休息", "小家伙回营地打盹去了，可随时重新召唤出战", Color(0.84, 0.82, 0.72))
	pet_changed.emit()
	stats_changed.emit()
	return true


func get_well_fox_feeds() -> int:
	_normalize_pets_state()
	return int(pets_state.get("well_fox_feeds", 0))


func get_pet_affection(pet_id: String = PET_WIND_FOX_ID) -> int:
	_normalize_pets_state()
	return int((pets_state["affection"] as Dictionary).get(pet_id, 0))


func add_pet_affection(delta: int, pet_id: String = PET_WIND_FOX_ID) -> int:
	_normalize_pets_state()
	var aff_map: Dictionary = pets_state["affection"]
	var next_val := maxi(0, int(aff_map.get(pet_id, 0)) + delta)
	aff_map[pet_id] = next_val
	pet_changed.emit()
	stats_changed.emit()
	return next_val


func can_pet_companion_today() -> bool:
	if not has_pet(PET_WIND_FOX_ID):
		return false
	_normalize_pets_state()
	return int(pets_state.get("petted_day", 0)) != day


func pet_companion_daily() -> bool:
	if not has_pet(PET_WIND_FOX_ID):
		return false
	if not can_pet_companion_today():
		toast_requested.emit("今日已经抚摸过啦", "明天清晨再来挠挠风铃狐的下巴吧", Color(0.84, 0.82, 0.72))
		return false
	pets_state["petted_day"] = day
	var next_aff := add_pet_affection(5, PET_WIND_FOX_ID)
	AudioSynth.play_heal()
	toast_requested.emit("抚摸了幼年风铃狐", "风铃清脆作响！亲密度 +5（当前 %d）" % next_aff, Color(0.62, 0.95, 0.85))
	return true


func feed_pet_treat() -> bool:
	if not has_pet(PET_WIND_FOX_ID):
		return false
	if get_item_count("pet_treat_berry") < 1:
		toast_requested.emit("没有甜莓宠物饼干", "可在芙蕾雅处或 [C] 伙伴面板购买（18 金币）", Color(0.95, 0.52, 0.42))
		return false
	remove_item("pet_treat_berry", 1)
	var next_aff := add_pet_affection(15, PET_WIND_FOX_ID)
	AudioSynth.play_heal()
	toast_requested.emit("投喂了甜莓宠物饼干", "风铃狐开心得直转圈！亲密度 +15（当前 %d）" % next_aff, Color(0.98, 0.82, 0.48))
	return true


func buy_pet_treat(qty: int = 1) -> bool:
	var n := maxi(1, qty)
	var price := int(ITEM_DB.get("pet_treat_berry", {"buy_price": 18}).get("buy_price", 18))
	if price <= 0:
		price = 18
	var total := price * n
	if not spend_gold(total):
		toast_requested.emit("金币不足", "购买甜莓宠物饼干 ×%d 需要 %d 金币" % [n, total], Color(0.95, 0.50, 0.40))
		return false
	add_item("pet_treat_berry", n, true)
	AudioSynth.play_coin()
	toast_requested.emit("购买成功：甜莓宠物饼干 ×%d" % n, "花费 %d 金币，可立即投喂提升宠物亲密度 +15" % total, Color(0.95, 0.84, 0.52))
	return true


func feed_well_fox() -> Dictionary:
	_normalize_pets_state()
	if has_pet(PET_WIND_FOX_ID):
		return {"ok": false, "reason": "already_adopted", "feeds": 2, "adopted": true}
	if get_item_count("berry") < 1:
		toast_requested.emit("缺少林间甜莓", "需要 1 颗林间甜莓来安抚古石井旁的幼年风铃狐", Color(0.95, 0.52, 0.42))
		return {"ok": false, "reason": "no_berry", "feeds": get_well_fox_feeds(), "adopted": false}

	remove_item("berry", 1)
	var feeds := mini(2, get_well_fox_feeds() + 1)
	pets_state["well_fox_feeds"] = feeds
	# Sync ch1_well_companion if active (berries are already consumed here — never double-consumed on turn-in!)
	notify_quest_event("pet_feed", PET_WIND_FOX_ID, 1)

	if feeds >= 2:
		unlock_pet(PET_WIND_FOX_ID)
		pets_state["deployed"] = true
		unlock_flag("system_pets")
		unlock_flag(PET_WIND_FOX_ID)
		AudioSynth.play_wind_chime()
		toast_requested.emit(
			"风铃叮当，小狐狸决定跟你回家了！",
			"幼年风铃狐已随行，拾取范围提升至 %.1f 米并会主动叼回掉落物" % get_pickup_radius(),
			Color(0.55, 0.96, 0.86)
		)
		pet_adopted.emit(PET_WIND_FOX_ID)
		pet_changed.emit()
		stats_changed.emit()
		request_autosave("pet_adopted")
		return {"ok": true, "feeds": feeds, "adopted": true}

	AudioSynth.play_pickup()
	toast_requested.emit("喂食幼年风铃狐 (1/2)", "小家伙蹭了蹭你的指尖！再喂 1 颗林间甜莓就能收养它", Color(0.95, 0.78, 0.52))
	pet_changed.emit()
	return {"ok": true, "feeds": feeds, "adopted": false}


func can_pick_well_berries() -> bool:
	if not has_pet(PET_WIND_FOX_ID):
		var need := maxi(0, 2 - get_well_fox_feeds())
		if get_item_count("berry") < need:
			return true
	return int(world_flags.get("well_berries_picked_day", 0)) != day


func pick_well_berries() -> bool:
	if not can_pick_well_berries():
		return false
	world_flags["well_berries_picked_day"] = day
	add_item("berry", 2, true)
	AudioSynth.play_pickup()
	toast_requested.emit("在井畔采摘到林间甜莓 ×2", "快去旁边喂给古石井的幼年风铃狐吧！", Color(0.98, 0.62, 0.70))
	return true


func unlock_pet(pet_id: String) -> void:
	if pet_id == "":
		return
	_normalize_pets_state()
	var owned: Array = pets_state.get("owned", [])
	if not owned.has(pet_id):
		owned.append(pet_id)
		pets_state["owned"] = owned
	if String(pets_state.get("active_pet", "")) == "":
		pets_state["active_pet"] = pet_id
	if pet_id == PET_WIND_FOX_ID:
		pets_state["well_fox_feeds"] = maxi(2, int(pets_state.get("well_fox_feeds", 0)))
		if not (pets_state["affection"] as Dictionary).has(pet_id):
			(pets_state["affection"] as Dictionary)[pet_id] = 0
	pet_changed.emit()
	stats_changed.emit()


# --- 6-Plot Farming System (1 Trial Plot at Start -> All 6 After ch1_mill_reopen) ---
func get_unlocked_farm_plot_count() -> int:
	if completed_quests.has("ch1_mill_reopen") or has_flag("system_farming_6plots"):
		return 6
	return 1


func is_farm_plot_unlocked(plot_idx: int) -> bool:
	return plot_idx >= 0 and plot_idx < farm_plots.size() and plot_idx < get_unlocked_farm_plot_count()


func get_seed_grow_days(seed_id: String) -> int:
	var info: Dictionary = ITEM_DB.get(seed_id, {})
	var eff: Dictionary = info.get("effect", {}) if typeof(info.get("effect", null)) == TYPE_DICTIONARY else {}
	return maxi(1, int(eff.get("grow_days", 2)))


func get_ready_farm_plot_count() -> int:
	var n := 0
	var limit := mini(farm_plots.size(), get_unlocked_farm_plot_count())
	for i in limit:
		var p: Dictionary = farm_plots[i]
		if String(p.get("seed_id", "")) != "" and bool(p.get("ready", false)):
			n += 1
	return n


func plant_farm_plot(plot_idx: int, seed_id: String) -> bool:
	if not is_farm_plot_unlocked(plot_idx):
		toast_requested.emit("菜畦尚未解锁", "完成主线《停转的暖橙风车》后即可解锁全部 6 块农园菜畦", Color(0.95, 0.56, 0.42))
		return false
	var plot: Dictionary = farm_plots[plot_idx]
	if String(plot.get("seed_id", "")) != "":
		toast_requested.emit("该菜畦已播种", "请先等待成熟并收获后再重新播种", Color(0.86, 0.78, 0.55))
		return false
	if not ITEM_DB.has(seed_id) or String(ITEM_DB[seed_id].get("raw_category", "")) != "seed":
		return false
	if get_item_count(seed_id) < 1:
		var sname := String(ITEM_DB[seed_id].get("name", seed_id))
		toast_requested.emit("缺少%s" % sname, "可在磨坊主莉莉安的种子铺购买", Color(0.95, 0.52, 0.42))
		return false
	remove_item(seed_id, 1)
	plot["seed_id"] = seed_id
	plot["days_grown"] = 0
	plot["watered_today"] = false
	plot["ready"] = false
	AudioSynth.play_pickup()
	var seed_name := String(ITEM_DB[seed_id].get("name", seed_id))
	toast_requested.emit("已在 %d 号田播下%s" % [plot_idx + 1, seed_name], "记得浇水，浇水 %d 个清晨即可丰收！" % get_seed_grow_days(seed_id), Color(0.68, 0.92, 0.54))
	farm_changed.emit()
	return true


func water_farm_plot(plot_idx: int, silent: bool = false) -> bool:
	if not is_farm_plot_unlocked(plot_idx):
		return false
	var plot: Dictionary = farm_plots[plot_idx]
	var sid := String(plot.get("seed_id", ""))
	if sid == "" or bool(plot.get("ready", false)) or bool(plot.get("watered_today", false)):
		return false
	plot["watered_today"] = true
	unlock_flag("farm_watered_" + sid)
	notify_quest_event("farm_plant", sid, 1)
	if not silent:
		AudioSynth.play_heal()
		toast_requested.emit("已为 %d 号田浇水" % (plot_idx + 1), "土壤变得湿润松软，明天清晨将会长大一截！", Color(0.46, 0.84, 0.96))
	farm_changed.emit()
	return true


func water_all_farm_plots() -> int:
	var count := 0
	var limit := mini(farm_plots.size(), get_unlocked_farm_plot_count())
	for i in limit:
		if water_farm_plot(i, true):
			count += 1
	if count > 0:
		AudioSynth.play_heal()
		toast_requested.emit("一键浇水完成", "已为 %d 块菜畦浇透清水，明日清晨即可生长！" % count, Color(0.46, 0.84, 0.96))
	else:
		toast_requested.emit("暂无待浇水菜畦", "所有已播种菜畦今日均已浇水或已成熟", Color(0.80, 0.82, 0.74))
	return count


func harvest_farm_plot(plot_idx: int, silent: bool = false) -> Dictionary:
	if not is_farm_plot_unlocked(plot_idx):
		return {"ok": false, "crop_id": "", "count": 0}
	var plot: Dictionary = farm_plots[plot_idx]
	var sid := String(plot.get("seed_id", ""))
	if sid == "" or not bool(plot.get("ready", false)):
		return {"ok": false, "crop_id": "", "count": 0}
	var seed_info: Dictionary = ITEM_DB.get(sid, {})
	var eff: Dictionary = seed_info.get("effect", {}) if typeof(seed_info.get("effect", null)) == TYPE_DICTIONARY else {}
	var crop_id := String(eff.get("crop_id", "berry"))
	var y_min := maxi(1, int(eff.get("yield_min", 1)))
	var y_max := maxi(y_min, int(eff.get("yield_max", y_min)))
	var qty := randi_range(y_min, y_max)

	plot["seed_id"] = ""
	plot["days_grown"] = 0
	plot["watered_today"] = false
	plot["ready"] = false

	add_item(crop_id, qty, true)
	unlock_flag("farm_harvested_" + crop_id)
	notify_quest_event("farm_harvest", crop_id, qty)
	if not silent:
		AudioSynth.play_harvest_chime()
		var cname := String(ITEM_DB.get(crop_id, {"name": crop_id}).get("name", crop_id))
		toast_requested.emit("晨露果香！%d 号田丰收啦" % (plot_idx + 1), "收获了 %s ×%d" % [cname, qty], Color(0.84, 0.96, 0.56))
		crop_harvested.emit([plot_idx], {crop_id: qty})
	farm_changed.emit()
	return {"ok": true, "crop_id": crop_id, "count": qty}


func harvest_all_farm_plots() -> int:
	var harvested_plots := 0
	var plot_indices: Array = []
	var summary_counts: Dictionary = {}
	var limit := mini(farm_plots.size(), get_unlocked_farm_plot_count())
	for i in limit:
		var res := harvest_farm_plot(i, true)
		if bool(res["ok"]):
			harvested_plots += 1
			plot_indices.append(i)
			var cid := String(res["crop_id"])
			summary_counts[cid] = int(summary_counts.get(cid, 0)) + int(res["count"])
	if harvested_plots > 0:
		AudioSynth.play_harvest_chime()
		var parts: Array[String] = []
		for cid_v in summary_counts.keys():
			var cid := String(cid_v)
			var cname := String(ITEM_DB.get(cid, {"name": cid}).get("name", cid))
			parts.append("%s ×%d" % [cname, int(summary_counts[cid])])
		toast_requested.emit("晨露果香！农园一键丰收", "共收获：" + "、".join(parts), Color(0.84, 0.96, 0.56))
		crop_harvested.emit(plot_indices, summary_counts)
	return harvested_plots


func buy_lilian_seed(seed_id: String, qty: int = 1) -> bool:
	if not ITEM_DB.has(seed_id) or String(ITEM_DB[seed_id].get("raw_category", "")) != "seed":
		return false
	var n := maxi(1, qty)
	var price := int(ITEM_DB[seed_id].get("buy_price", 0))
	if price <= 0:
		return false
	var total := price * n
	var sname := String(ITEM_DB[seed_id].get("name", seed_id))
	if not spend_gold(total):
		toast_requested.emit("金币不足", "购买 %s ×%d 需要 %d 金币" % [sname, n, total], Color(0.95, 0.50, 0.40))
		return false
	add_item(seed_id, n, true)
	AudioSynth.play_coin()
	toast_requested.emit("购买成功：%s ×%d" % [sname, n], "花费 %d 金币，快去暖阳农园播种吧！" % total, Color(0.76, 0.94, 0.54))
	return true


func bake_sweet_berry_pie() -> bool:
	if get_item_count("berry") < PIE_RECIPE_BERRIES or gold < PIE_RECIPE_GOLD:
		toast_requested.emit("烘焙材料不足", "烘焙暖炉甜莓派需要 林间甜莓 ×%d + %d 金币" % [PIE_RECIPE_BERRIES, PIE_RECIPE_GOLD], Color(0.95, 0.50, 0.40))
		return false
	remove_item("berry", PIE_RECIPE_BERRIES)
	spend_gold(PIE_RECIPE_GOLD)
	add_item("sweet_berry_pie", 1, true)
	unlock_flag("baked_sweet_berry_pie")
	notify_quest_event("bake_item", "sweet_berry_pie", 1)
	AudioSynth.play_level_up()
	toast_requested.emit("烘焙出炉：暖炉甜莓派 ×1！", "香气扑鼻！食用回 70 HP + 10% 移速，也是莉莉安的最爱礼物", Color(1.0, 0.78, 0.44))
	return true


func advance_farm_day() -> void:
	for plot in farm_plots:
		var sid := String(plot.get("seed_id", ""))
		if sid != "" and bool(plot.get("watered_today", false)):
			plot["days_grown"] = int(plot.get("days_grown", 0)) + 1
			var need_days := get_seed_grow_days(sid)
			if int(plot["days_grown"]) >= need_days:
				plot["ready"] = true
		plot["watered_today"] = false
	farm_changed.emit()


func advance_day_rollover(emit_notice: bool = false) -> int:
	day += 1
	var ready_before := get_ready_farm_plot_count()
	advance_farm_day()
	_reset_daily_social()
	var ready_after := get_ready_farm_plot_count()
	var newly_matured := maxi(0, ready_after - ready_before)
	social_changed.emit()
	pet_changed.emit()
	if emit_notice:
		if newly_matured > 0:
			toast_requested.emit("迎来第 %d 日 · 农园丰收！" % day, "有 %d 块菜畦成熟可收获，每日闲聊/赠礼/抚摸已刷新" % newly_matured, Color(0.76, 0.95, 0.52))
		else:
			toast_requested.emit("迎来了第 %d 日" % day, "暖阳农园已完成生长结算，每日闲聊、赠礼与宠物抚摸已刷新", Color(0.95, 0.86, 0.58))
	return ready_after


# --- Inventory ---
func get_item_count(item_id: String) -> int:
	return int(inventory.get(item_id, 0))


func add_item(item_id: String, count: int = 1, notify: bool = true) -> void:
	if count <= 0:
		return
	var info: Dictionary = ITEM_DB.get(item_id, {})
	var cap := int(info.get("stack_max", 99))
	var next := mini(cap, get_item_count(item_id) + count)
	inventory[item_id] = next
	if String(info.get("raw_category", "")) == "element_gem":
		var elem := String(info.get("element", "none"))
		if elem != "" and elem != "none":
			unlocked_elements[elem] = true
			elements_changed.emit()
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


# --- Quests & Multi-Objective Story Chain ---
func _is_multi_obj(tpl: Dictionary) -> bool:
	return tpl.has("objectives") and typeof(tpl["objectives"]) == TYPE_ARRAY and not (tpl["objectives"] as Array).is_empty()


func _ensure_obj_progress(qid: String) -> Array:
	var q: Dictionary = active_quests[qid]
	var tpl: Dictionary = QUEST_TEMPLATES[qid]
	var objs: Array = tpl.get("objectives", [])
	if not q.has("obj_progress") or typeof(q["obj_progress"]) != TYPE_ARRAY:
		var arr: Array = []
		arr.resize(objs.size())
		for i in objs.size():
			arr[i] = 0
		q["obj_progress"] = arr
	var prog_arr: Array = q["obj_progress"]
	while prog_arr.size() < objs.size():
		prog_arr.append(0)
	return prog_arr


func _recompute_multi_progress(qid: String) -> void:
	var q: Dictionary = active_quests[qid]
	var prog_arr := _ensure_obj_progress(qid)
	var total := 0
	for v in prog_arr:
		total += int(v)
	q["progress"] = total


func accept_quest(quest_id: String, silent: bool = false) -> bool:
	if active_quests.has(quest_id) or completed_quests.has(quest_id):
		return false
	if not QUEST_TEMPLATES.has(quest_id):
		return false
	available_quests.erase(quest_id)
	var tpl: Dictionary = QUEST_TEMPLATES[quest_id]
	if _is_multi_obj(tpl):
		var objs: Array = tpl["objectives"]
		var prog_arr: Array = []
		var total := 0
		for obj_v in objs:
			var obj: Dictionary = obj_v as Dictionary
			var otype := String(obj.get("type", ""))
			var otgt := String(obj.get("target", ""))
			var need := maxi(1, int(obj.get("count", 1)))
			var p := 0
			if otype == "collect":
				p = mini(need, get_item_count(otgt))
			elif otype == "pet_feed":
				if has_pet(otgt):
					p = need
				elif otgt == PET_WIND_FOX_ID:
					p = mini(need, get_well_fox_feeds())
			elif otype == "farm_plant":
				if has_flag("farm_watered_" + otgt):
					p = need
				else:
					for plot in farm_plots:
						if String(plot.get("seed_id", "")) == otgt and (bool(plot.get("watered_today", false)) or int(plot.get("days_grown", 0)) > 0 or bool(plot.get("ready", false))):
							p = need
							break
			elif otype == "farm_harvest":
				if has_flag("farm_harvested_" + otgt):
					p = need
			elif otype == "bake_item":
				if has_flag("baked_" + otgt):
					p = need
			elif otype == "give_gift":
				if otgt == "any_npc" and has_flag("gifted_any_npc"):
					p = need
				elif otgt != "any_npc" and not can_gift_npc_today(otgt):
					p = need
			prog_arr.append(p)
			total += p
		active_quests[quest_id] = {
			"id": quest_id,
			"progress": total,
			"obj_progress": prog_arr
		}
	else:
		var progress := 0
		if tpl["target_type"] == "collect":
			progress = mini(int(tpl["required"]), get_item_count(String(tpl["target_id"])))
		active_quests[quest_id] = {
			"id": quest_id,
			"progress": progress
		}
	quests_changed.emit()
	if not silent:
		var prefix := "主线开启" if String(tpl.get("kind", "")) == "main" else "接取委托"
		toast_requested.emit("%s：%s" % [prefix, String(tpl["title"])], String(tpl["desc"]), Color(0.95, 0.86, 0.56))
	if is_quest_ready_to_turn_in(quest_id) and bool(tpl.get("auto_complete", false)):
		complete_quest(quest_id)
	return true


func notify_quest_event(ev_type: String, target: String, count: int = 1, extra: Dictionary = {}) -> bool:
	var changed := false
	var to_complete: Array[String] = []
	var norm_target := canonical_npc_id(target) if ev_type == "talk" else target

	for qid in active_quests.keys():
		if not QUEST_TEMPLATES.has(qid):
			continue
		var tpl: Dictionary = QUEST_TEMPLATES[qid]
		if _is_multi_obj(tpl):
			var objs: Array = tpl["objectives"]
			var prog_arr := _ensure_obj_progress(qid)
			for i in objs.size():
				var obj: Dictionary = objs[i] as Dictionary
				var otype := String(obj.get("type", ""))
				if otype != ev_type:
					continue
				var otgt := String(obj.get("target", ""))
				if ev_type == "talk":
					otgt = canonical_npc_id(otgt)
				if otgt != norm_target:
					continue
				var req_item := String(obj.get("required_item", ""))
				if req_item != "" and otype != "craft_infuse" and otype != "pet_feed" and get_item_count(req_item) < 1:
					continue
				var req_elem := String(obj.get("required_element", ""))
				if req_elem != "":
					var cur_elem := String(extra.get("element", get_weapon_element()))
					if cur_elem != req_elem:
						continue
				var need := maxi(1, int(obj.get("count", 1)))
				var prev := int(prog_arr[i])
				var nxt := need if ev_type == "talk" else mini(need, prev + count)
				if nxt != prev:
					prog_arr[i] = nxt
					changed = true
			if changed:
				_recompute_multi_progress(qid)
				if is_quest_ready_to_turn_in(qid) and bool(tpl.get("auto_complete", false)):
					to_complete.append(qid)
		else:
			if String(tpl.get("target_type", "")) == ev_type and String(tpl.get("target_id", "")) == norm_target:
				var q: Dictionary = active_quests[qid]
				var prev := int(q["progress"])
				var nxt := mini(int(tpl["required"]), prev + count)
				if nxt != prev:
					q["progress"] = nxt
					changed = true
					if nxt >= int(tpl["required"]) and bool(tpl.get("auto_complete", false)):
						to_complete.append(qid)

	if changed:
		quests_changed.emit()
	for qid in to_complete:
		complete_quest(qid)
	return changed


func notify_enemy_killed(enemy_kind: String) -> void:
	notify_quest_event("kill", enemy_kind, 1)


func notify_town_visited() -> void:
	var first_visit := not has_flag("town_visited")
	unlock_flag("town_visited")
	if first_visit:
		if active_quests.has("visit_town"):
			toast_requested.emit("欢迎抵达伊尔薇亚小镇", "前往广场与镇长艾琳交谈，开启温暖的小镇生活", Color(0.76, 0.94, 0.56))
		request_autosave("town_entered")


func _sync_collect_quests() -> void:
	var changed := false
	for qid in active_quests.keys():
		if not QUEST_TEMPLATES.has(qid):
			continue
		var tpl: Dictionary = QUEST_TEMPLATES[qid]
		if _is_multi_obj(tpl):
			var objs: Array = tpl["objectives"]
			var prog_arr := _ensure_obj_progress(qid)
			var q_dirty := false
			for i in objs.size():
				var obj: Dictionary = objs[i] as Dictionary
				if String(obj.get("type", "")) == "collect":
					var have := mini(int(obj.get("count", 1)), get_item_count(String(obj.get("target", ""))))
					if int(prog_arr[i]) != have:
						prog_arr[i] = have
						q_dirty = true
			if q_dirty:
				_recompute_multi_progress(qid)
				changed = true
		elif tpl["target_type"] == "collect":
			var have := mini(int(tpl["required"]), get_item_count(String(tpl["target_id"])))
			if int(active_quests[qid]["progress"]) != have:
				active_quests[qid]["progress"] = have
				changed = true
	if changed:
		quests_changed.emit()


func is_quest_ready_to_turn_in(quest_id: String) -> bool:
	if not active_quests.has(quest_id) or not QUEST_TEMPLATES.has(quest_id):
		return false
	var tpl: Dictionary = QUEST_TEMPLATES[quest_id]
	if _is_multi_obj(tpl):
		var objs: Array = tpl["objectives"]
		var prog_arr := _ensure_obj_progress(quest_id)
		for i in objs.size():
			var obj: Dictionary = objs[i] as Dictionary
			if int(prog_arr[i]) < maxi(1, int(obj.get("count", 1))):
				return false
			var otype := String(obj.get("type", ""))
			var req_item := String(obj.get("required_item", ""))
			if req_item != "" and otype != "craft_infuse" and otype != "pet_feed" and get_item_count(req_item) < 1:
				return false
		return true
	return int(active_quests[quest_id]["progress"]) >= int(tpl["required"])


func get_npc_quests(raw_npc_id: String) -> Dictionary:
	var cid := canonical_npc_id(raw_npc_id)
	var turn_in: Array[String] = []
	var available: Array[String] = []
	var in_progress: Array[String] = []

	for qid_v in active_quests.keys():
		var qid := String(qid_v)
		if not QUEST_TEMPLATES.has(qid):
			continue
		var tpl: Dictionary = QUEST_TEMPLATES[qid]
		var turn_npc := canonical_npc_id(String(tpl.get("turn_in_npc", "")))
		var give_npc := canonical_npc_id(String(tpl.get("giver_npc", "")))
		if turn_npc == cid and is_quest_ready_to_turn_in(qid):
			turn_in.append(qid)
		elif give_npc == cid or turn_npc == cid:
			in_progress.append(qid)

	for qid_v in available_quests.keys():
		var qid := String(qid_v)
		if not QUEST_TEMPLATES.has(qid) or active_quests.has(qid) or completed_quests.has(qid):
			continue
		var tpl: Dictionary = QUEST_TEMPLATES[qid]
		if canonical_npc_id(String(tpl.get("giver_npc", ""))) == cid:
			available.append(qid)

	return {"turn_in": turn_in, "available": available, "in_progress": in_progress}


func _check_unlock_next_quests(emit_toast: bool = true) -> void:
	var any_new := false
	var auto_accept_ids: Array[String] = []
	for qid_v in QUEST_TEMPLATES.keys():
		var qid := String(qid_v)
		if active_quests.has(qid) or completed_quests.has(qid) or available_quests.has(qid):
			continue
		var tpl: Dictionary = QUEST_TEMPLATES[qid]
		if not tpl.has("prereq_quests"):
			continue
		var prereqs: Array = tpl["prereq_quests"]
		if prereqs.is_empty():
			continue
		var all_done := true
		for p_v in prereqs:
			if not completed_quests.has(String(p_v)):
				all_done = false
				break
		if all_done:
			available_quests[qid] = true
			any_new = true
			if emit_toast:
				var tip := String(tpl.get("auto_trigger_toast", ""))
				if String(tpl.get("kind", "")) == "main":
					auto_accept_ids.append(qid)
					if tip != "":
						toast_requested.emit("主线开启：%s" % String(tpl["title"]), tip, Color(0.55, 0.92, 0.85))
				elif tip != "":
					toast_requested.emit("◆ 新支线事件：%s" % String(tpl["title"]), tip, Color(0.55, 0.92, 0.85))
	if any_new:
		quests_changed.emit()
	for qid in auto_accept_ids:
		accept_quest(qid, true)


func complete_quest(quest_id: String) -> bool:
	if not active_quests.has(quest_id) or not QUEST_TEMPLATES.has(quest_id):
		return false
	var tpl: Dictionary = QUEST_TEMPLATES[quest_id]

	if _is_multi_obj(tpl):
		if not is_quest_ready_to_turn_in(quest_id):
			return false
		var objs: Array = tpl["objectives"]
		# Verify all consumed items exist before mutating (pet_feed berries are consumed live during feeding!)
		for obj_v in objs:
			var obj: Dictionary = obj_v as Dictionary
			if bool(obj.get("consume", false)):
				var otype := String(obj.get("type", ""))
				if otype == "pet_feed":
					continue
				var iid := String(obj.get("target", ""))
				var cnt := maxi(1, int(obj.get("count", 1)))
				if iid != "" and get_item_count(iid) < cnt:
					return false
		for obj_v in objs:
			var obj: Dictionary = obj_v as Dictionary
			if bool(obj.get("consume", false)):
				var otype := String(obj.get("type", ""))
				if otype == "pet_feed":
					continue
				var iid := String(obj.get("target", ""))
				var cnt := maxi(1, int(obj.get("count", 1)))
				if iid != "":
					remove_item(iid, cnt)
	elif tpl["target_type"] == "collect":
		if get_item_count(String(tpl["target_id"])) < int(tpl["required"]):
			return false
		remove_item(String(tpl["target_id"]), int(tpl["required"]))

	active_quests.erase(quest_id)
	available_quests.erase(quest_id)
	completed_quests[quest_id] = true

	var mult := get_commission_mult() if String(tpl.get("kind", "")) == "commission" else 1.0
	var xp_gain := roundi(float(tpl.get("reward_xp", 0)) * mult)
	var gold_gain := roundi(float(tpl.get("reward_gold", 0)) * mult)
	add_gold(gold_gain)

	# Process extended v0.6.0 rewards (items, affection, world unlock flags)
	if tpl.has("rewards") and typeof(tpl["rewards"]) == TYPE_DICTIONARY:
		var rew: Dictionary = tpl["rewards"]
		for r_item_v in rew.get("items", []):
			if typeof(r_item_v) == TYPE_DICTIONARY:
				var ri: Dictionary = r_item_v as Dictionary
				add_item(String(ri.get("item_id", "")), int(ri.get("count", 1)), true)
		var aff: Dictionary = rew.get("affection", {})
		for npc_k in aff.keys():
			add_affection(String(npc_k), int(aff[npc_k]))
		for flag_v in rew.get("unlocks", []):
			var fid := String(flag_v)
			unlock_flag(fid)
			if fid.begins_with("pet_"):
				unlock_pet(fid)
			if fid == "system_farming_6plots":
				farm_changed.emit()
	if quest_id == "ch1_mill_reopen":
		farm_changed.emit()

	AudioSynth.play_quest_complete()
	var title_prefix := "主线完成" if String(tpl.get("kind", "")) == "main" else "委托完成"
	toast_requested.emit(
		"%s：%s" % [title_prefix, String(tpl["title"])],
		"%d 级 ★ 经验 +%d ｜ 金币 +%d" % [level, xp_gain, gold_gain],
		Color(0.76, 0.94, 0.45)
	)
	add_xp(xp_gain)
	quests_changed.emit()
	_check_unlock_next_quests(true)
	request_autosave("quest_complete")
	return true


func trigger_first_alert_tutorial() -> void:
	if alert_tutorial_shown:
		return
	alert_tutorial_shown = true
	alert_tutorial_triggered.emit()


func rest_at_campfire() -> void:
	var matured := advance_day_rollover(false)
	time_hours = 7.0
	hp = float(get_max_hp())
	mp = float(get_max_mp())
	AudioSynth.play_heal()
	stats_changed.emit()
	time_changed.emit()
	var sub := "第 %d 日 07:00 ｜ 生命与法力已完全恢复" % day
	if matured > 0:
		sub += " ｜ 暖阳农园有 %d 块作物已成熟！" % matured
	toast_requested.emit("在篝火旁安眠至清晨", sub, Color(1.0, 0.84, 0.48))
	if autosave_requested.get_connections().is_empty():
		save_game()
	else:
		request_autosave("campfire_rest")


func get_formatted_clock() -> String:
	var h := int(floor(time_hours)) % 24
	var m := int(floor((time_hours - floor(time_hours)) * 60.0))
	var icon := "晴"
	if time_hours >= 19.5 or time_hours < 5.5:
		icon = "夜"
	elif time_hours >= 17.0:
		icon = "暮"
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


# --- Save / Load JSON (v2, 100% compatible with v0.5.0 saves!) ---
func build_save_payload(player_pos: Vector3 = Vector3.INF) -> Dictionary:
	if player_pos != Vector3.INF:
		player_saved_pos = player_pos
		has_saved_pos = true
	var elem_slots_json := {}
	for slot_k in [1, 2, 3, 4]:
		elem_slots_json[str(slot_k)] = String(weapon_elements.get(slot_k, "none"))
	return {
		"save_version": SAVE_VERSION,
		"level": level,
		"xp": xp,
		"hp": hp,
		"mp": mp,
		"gold": gold,
		"talent_points": talent_points,
		"weapon_upgrade": weapon_upgrade,
		"active_slot": active_slot,
		"weapon_elements": elem_slots_json,
		"unlocked_elements": unlocked_elements.duplicate(),
		"unlocked_talents": unlocked_talents.duplicate(),
		"inventory": inventory.duplicate(),
		"active_quests": active_quests.duplicate(true),
		"completed_quests": completed_quests.duplicate(),
		"available_quests": available_quests.duplicate(),
		"npc_affection": npc_affection.duplicate(),
		"daily_social": daily_social.duplicate(true),
		"world_flags": world_flags.duplicate(),
		"farm_plots": farm_plots.duplicate(true),
		"pets_state": pets_state.duplicate(true),
		"day": day,
		"time_hours": time_hours,
		"alert_tutorial_shown": alert_tutorial_shown,
		"player_pos": [player_saved_pos.x, player_saved_pos.y, player_saved_pos.z]
	}


func save_game(player_pos: Vector3 = Vector3.INF) -> bool:
	var payload := build_save_payload(player_pos)
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true


func load_save_dict(d: Dictionary) -> bool:
	level = int(d.get("level", 1))
	xp = int(d.get("xp", 0))
	hp = float(d.get("hp", get_max_hp()))
	mp = float(d.get("mp", get_max_mp()))
	gold = int(d.get("gold", 4))
	talent_points = int(d.get("talent_points", 1))
	weapon_upgrade = int(d.get("weapon_upgrade", 0))
	active_slot = clampi(int(d.get("active_slot", 2)), 1, 4)

	# Migrate & restore weapon_elements (JSON keys arrive as strings "1".."4"!)
	weapon_elements = {1: "none", 2: "none", 3: "none", 4: "none"}
	var raw_we: Variant = d.get("weapon_elements", null)
	if typeof(raw_we) == TYPE_DICTIONARY:
		for k in (raw_we as Dictionary).keys():
			var slot_i := int(str(k))
			if slot_i >= 1 and slot_i <= 4:
				weapon_elements[slot_i] = String((raw_we as Dictionary)[k])

	unlocked_elements = (d.get("unlocked_elements", {}) as Dictionary).duplicate() if typeof(d.get("unlocked_elements", null)) == TYPE_DICTIONARY else {}
	unlocked_talents = (d.get("unlocked_talents", {}) as Dictionary).duplicate() if typeof(d.get("unlocked_talents", null)) == TYPE_DICTIONARY else {}
	inventory = (d.get("inventory", {"red_potion": 3}) as Dictionary).duplicate() if typeof(d.get("inventory", null)) == TYPE_DICTIONARY else {"red_potion": 3}
	active_quests = (d.get("active_quests", {}) as Dictionary).duplicate(true) if typeof(d.get("active_quests", null)) == TYPE_DICTIONARY else {}
	completed_quests = (d.get("completed_quests", {}) as Dictionary).duplicate() if typeof(d.get("completed_quests", null)) == TYPE_DICTIONARY else {}
	available_quests = (d.get("available_quests", {}) as Dictionary).duplicate() if typeof(d.get("available_quests", null)) == TYPE_DICTIONARY else {}
	npc_affection = (d.get("npc_affection", {}) as Dictionary).duplicate() if typeof(d.get("npc_affection", null)) == TYPE_DICTIONARY else {}
	world_flags = (d.get("world_flags", {}) as Dictionary).duplicate() if typeof(d.get("world_flags", null)) == TYPE_DICTIONARY else {}

	_init_farm_plots()
	var raw_farm: Variant = d.get("farm_plots", null)
	if typeof(raw_farm) == TYPE_ARRAY and not (raw_farm as Array).is_empty():
		var loaded_plots: Array[Dictionary] = []
		for idx in 6:
			if idx < (raw_farm as Array).size() and typeof((raw_farm as Array)[idx]) == TYPE_DICTIONARY:
				var src_p: Dictionary = (raw_farm as Array)[idx] as Dictionary
				loaded_plots.append({
					"plot_id": int(src_p.get("plot_id", idx)),
					"seed_id": String(src_p.get("seed_id", "")),
					"days_grown": int(src_p.get("days_grown", 0)),
					"watered_today": bool(src_p.get("watered_today", false)),
					"ready": bool(src_p.get("ready", false))
				})
			else:
				loaded_plots.append({"plot_id": idx, "seed_id": "", "days_grown": 0, "watered_today": false, "ready": false})
		farm_plots = loaded_plots

	var raw_pets: Variant = d.get("pets_state", null)
	if typeof(raw_pets) == TYPE_DICTIONARY:
		pets_state = (raw_pets as Dictionary).duplicate(true)
	else:
		pets_state = {"owned": [], "active_pet": "", "affection": {}, "deployed": true, "well_fox_feeds": 0, "petted_day": 0}
	_normalize_pets_state()

	day = int(d.get("day", 1))
	time_hours = float(d.get("time_hours", 15.5))
	move_speed_buff_timer = 0.0
	move_speed_buff_pct = 0.0
	var raw_social: Variant = d.get("daily_social", null)
	if typeof(raw_social) == TYPE_DICTIONARY:
		daily_social = (raw_social as Dictionary).duplicate(true)
		_ensure_daily_social_day()
	else:
		_reset_daily_social()

	alert_tutorial_shown = bool(d.get("alert_tutorial_shown", false))
	var pos_arr: Variant = d.get("player_pos", null)
	if typeof(pos_arr) == TYPE_ARRAY and (pos_arr as Array).size() == 3:
		player_saved_pos = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
		has_saved_pos = true

	# Ensure old v0.5.0 saves that already defeated hornet_queen seamlessly unlock ch1_crystal_mystery!
	_sync_collect_quests()
	_check_unlock_next_quests(false)

	stats_changed.emit()
	inventory_changed.emit()
	quests_changed.emit()
	talents_changed.emit()
	weapon_changed.emit(active_slot)
	elements_changed.emit()
	farm_changed.emit()
	pet_changed.emit()
	social_changed.emit()
	time_changed.emit()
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
	return load_save_dict(parsed as Dictionary)


func has_save_file() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func get_save_summary() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {"exists": false}
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return {"exists": false}
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"exists": false}
	var d: Dictionary = parsed
	return {
		"exists": true,
		"day": int(d.get("day", 1)),
		"level": int(d.get("level", 1)),
		"gold": int(d.get("gold", 0))
	}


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
