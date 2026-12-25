class_name ContentLoader
extends RefCounted

## Loads and normalizes res://data/elvia_ch1_ch2_config.json into v0.5.0-compatible
## structures for GameState, EnemyActor, WorldBuilder, and ModalPanels.

const CONFIG_PATH := "res://data/elvia_ch1_ch2_config.json"

const CATEGORY_LABELS := {
	"seed": "种子",
	"crop": "作物",
	"material": "素材",
	"rare_material": "稀有素材",
	"key_item": "关键物品",
	"element_gem": "元素灵石",
	"consumable": "消耗品",
	"quest_item": "任务物品"
}

const ELEMENT_LABELS := {
	"none": "无属性",
	"wind": "风",
	"wood": "木",
	"water": "水",
	"fire": "火",
	"ice": "冰"
}

const DEFAULT_ELEMENT_SYSTEM := {
	"elements": ["wind", "wood", "water", "fire", "ice"],
	"counter_cycle": {
		"wind": "wood",
		"wood": "water",
		"water": "fire",
		"fire": "ice",
		"ice": "wind"
	},
	"damage_multipliers": {
		"counter": 1.5,
		"neutral": 1.0,
		"resisted": 0.6,
		"same_element": 0.6
	},
	"shield_break_stun_sec": 3.0,
	"fx_colors": {
		"wind": "#5EEAD4",
		"wood": "#4ADE80",
		"water": "#38BDF8",
		"fire": "#FB923C",
		"ice": "#A5F3FC"
	}
}


static func load_config() -> Dictionary:
	var result := {
		"loaded": false,
		"meta": {},
		"element_system": DEFAULT_ELEMENT_SYSTEM.duplicate(true),
		"npcs": {},
		"items": {},
		"monsters": {},
		"quests": {}
	}

	if not FileAccess.file_exists(CONFIG_PATH):
		push_warning("ContentLoader: missing config at %s, using fallback defaults." % CONFIG_PATH)
		return result

	var f := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if f == null:
		push_warning("ContentLoader: failed to open %s." % CONFIG_PATH)
		return result
	var raw_text := f.get_as_text()
	f.close()

	var parsed: Variant = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("ContentLoader: invalid JSON root in %s." % CONFIG_PATH)
		return result

	var root: Dictionary = parsed
	result["loaded"] = true
	result["meta"] = root.get("meta", {})

	# 1. Element system rules
	var elem_raw: Dictionary = root.get("element_system", {})
	if not elem_raw.is_empty():
		var merged_elem := DEFAULT_ELEMENT_SYSTEM.duplicate(true)
		for k in elem_raw.keys():
			merged_elem[k] = elem_raw[k]
		result["element_system"] = merged_elem

	var fx_colors: Dictionary = result["element_system"].get("fx_colors", {})

	# 2. New NPCs indexed by canonical id ("lilian", "selena", "freya")
	var npcs_dict: Dictionary = {}
	for entry_v in root.get("npcs_new", []):
		if typeof(entry_v) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = (entry_v as Dictionary).duplicate(true)
		var nid := String(entry.get("id", ""))
		if nid == "":
			continue
		npcs_dict[nid] = entry
	result["npcs"] = npcs_dict

	# 3. New Items normalized into v0.5.0 ITEM_DB schema (+ extended fields)
	var items_dict: Dictionary = {}
	for item_v in root.get("items_new", []):
		if typeof(item_v) != TYPE_DICTIONARY:
			continue
		var src: Dictionary = item_v as Dictionary
		var iid := String(src.get("id", ""))
		if iid == "":
			continue
		var raw_cat := String(src.get("category", "material"))
		var elem := String(src.get("element", "none"))
		var col := _derive_item_color(elem, raw_cat, fx_colors)
		items_dict[iid] = {
			"id": iid,
			"name": String(src.get("name", iid)),
			"category": String(CATEGORY_LABELS.get(raw_cat, raw_cat)),
			"raw_category": raw_cat,
			"sell_price": int(src.get("sell_price", 0)),
			"buy_price": int(src.get("buy_price", 0)),
			"stack_max": int(src.get("stack_max", 99)),
			"element": elem,
			"effect": (src.get("effect", {}) as Dictionary).duplicate(true),
			"color": col,
			"desc": String(src.get("description", src.get("desc", "")))
		}
	result["items"] = items_dict

	# 4. New Monsters indexed by id
	var monsters_dict: Dictionary = {}
	for mon_v in root.get("monsters_new", []):
		if typeof(mon_v) != TYPE_DICTIONARY:
			continue
		var src: Dictionary = (mon_v as Dictionary).duplicate(true)
		var mid := String(src.get("id", ""))
		if mid == "":
			continue
		monsters_dict[mid] = src
	result["monsters"] = monsters_dict

	# 5. Chapter 1-2 Quests normalized to coexist cleanly with v0.5.0 QUEST_TEMPLATES
	var quests_dict: Dictionary = {}
	for q_v in root.get("quests", []):
		if typeof(q_v) != TYPE_DICTIONARY:
			continue
		var src: Dictionary = q_v as Dictionary
		var qid := String(src.get("id", ""))
		if qid == "":
			continue
		var objs: Array = []
		var total_req := 0
		var desc_parts: Array[String] = []
		for obj_v in src.get("objectives", []):
			if typeof(obj_v) != TYPE_DICTIONARY:
				continue
			var o: Dictionary = (obj_v as Dictionary).duplicate(true)
			var cnt := maxi(1, int(o.get("count", 1)))
			o["count"] = cnt
			total_req += cnt
			objs.append(o)
			var od := String(o.get("desc", ""))
			if od != "":
				desc_parts.append(od)

		var rewards: Dictionary = (src.get("rewards", {}) as Dictionary).duplicate(true)
		var q_type := String(src.get("type", "main"))
		var first_obj: Dictionary = objs[0] if not objs.is_empty() else {}
		quests_dict[qid] = {
			"id": qid,
			"chapter": int(src.get("chapter", 1)),
			"title": String(src.get("title", qid)),
			"kind": q_type,
			"prereq_quests": _to_string_array(src.get("prereq_quests", [])),
			"giver_npc": String(src.get("giver_npc", "")),
			"turn_in_npc": String(src.get("turn_in_npc", "")),
			"auto_trigger_toast": String(src.get("auto_trigger_toast", "")),
			"objectives": objs,
			"target_type": String(first_obj.get("type", "multi")),
			"target_id": String(first_obj.get("target", "")),
			"required": maxi(1, total_req),
			"reward_xp": int(rewards.get("exp", 0)),
			"reward_gold": int(rewards.get("gold", 0)),
			"rewards": rewards,
			"dialogues": (src.get("dialogues", {}) as Dictionary).duplicate(true),
			"auto_complete": bool(src.get("auto_complete", false)),
			"desc": "；".join(desc_parts) if not desc_parts.is_empty() else String(src.get("title", qid))
		}
	result["quests"] = quests_dict

	return result


static func _to_string_array(arr_v: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(arr_v) == TYPE_ARRAY:
		for v in (arr_v as Array):
			out.append(String(v))
	return out


static func _derive_item_color(element: String, raw_category: String, fx_colors: Dictionary) -> Color:
	if element != "" and element != "none" and fx_colors.has(element):
		return Color(String(fx_colors[element]))
	match raw_category:
		"seed": return Color("#9bd966")
		"crop": return Color("#6ad476")
		"rare_material": return Color("#ffd15c")
		"key_item": return Color("#78f0dc")
		"element_gem": return Color("#5eead4")
		"consumable": return Color("#f58c6c")
		"quest_item": return Color("#f0c96e")
		_: return Color("#d8c8a2")
