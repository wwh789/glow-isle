class_name TownNpcAgent
extends Node3D

## Autonomous Pelican-Town villager agent for Elvia Town:
## - 3-phase game-clock schedule (Morning 07:30 / Afternoon 14:00 / Evening 19:30)
## - NavigationAgent3D pathfinding over baked TownNavRegion + cobblestone road graph waypoints
## - Narrow-lane head-on passing separation & anti-deadlock stuck watchdog
## - Single-source-of-truth arch bridge elevation via WorldMath.get_walk_height()
## - Walking leg/arm animation + destination-specific idle animations
## - Randomized 25..40s 3-second overhead speech bubbles

enum State { IDLE, WALKING }

# Cobblestone path & arch-bridge junction graph ensuring NPCs walk naturally along lanes and bridges!
const ROAD_NODES := {
	"gate": Vector2(36.0, -24.5),
	"sw_fork": Vector2(43.5, -29.5),
	"scholar_yard": Vector2(55.0, -30.5),
	"s_bridge_se": Vector2(52.5, -37.8),
	"s_bridge_mid": Vector2(50.0, -42.0),
	"s_bridge_nw": Vector2(47.5, -46.2),
	"west_fork": Vector2(46.5, -54.5),
	"farm_lane": Vector2(32.5, -53.0),
	"mill_yard": Vector2(32.5, -62.5),
	"well_south": Vector2(50.0, -61.0),
	"well_east": Vector2(55.5, -66.5),
	"well_north": Vector2(50.0, -71.5),
	"hall_front": Vector2(47.0, -78.0),
	"board_front": Vector2(56.5, -74.8),
	"n_bridge_w": Vector2(64.6, -67.0),
	"n_bridge_mid": Vector2(69.0, -65.0),
	"n_bridge_e": Vector2(73.4, -63.0),
	"smith_yard": Vector2(80.0, -62.5),
	"east_mid": Vector2(76.5, -53.5),
	"inn_terrace": Vector2(74.5, -45.5),
	"campfire_north": Vector2(68.5, -42.5),
	"campfire_west": Vector2(63.2, -38.5)
}

const ROAD_EDGES := {
	"gate": ["sw_fork"],
	"sw_fork": ["gate", "scholar_yard", "s_bridge_se"],
	"scholar_yard": ["sw_fork", "s_bridge_se"],
	"s_bridge_se": ["sw_fork", "scholar_yard", "s_bridge_mid", "campfire_west"],
	"s_bridge_mid": ["s_bridge_se", "s_bridge_nw"],
	"s_bridge_nw": ["s_bridge_mid", "west_fork", "farm_lane"],
	"west_fork": ["s_bridge_nw", "well_south", "farm_lane"],
	"farm_lane": ["s_bridge_nw", "west_fork", "mill_yard"],
	"mill_yard": ["farm_lane", "well_south"],
	"well_south": ["west_fork", "mill_yard", "well_east", "well_north"],
	"well_east": ["well_south", "well_north", "n_bridge_w"],
	"well_north": ["well_south", "well_east", "hall_front", "board_front"],
	"hall_front": ["well_north", "board_front"],
	"board_front": ["well_north", "hall_front"],
	"n_bridge_w": ["well_east", "n_bridge_mid"],
	"n_bridge_mid": ["n_bridge_w", "n_bridge_e"],
	"n_bridge_e": ["n_bridge_mid", "smith_yard"],
	"smith_yard": ["n_bridge_e", "east_mid"],
	"east_mid": ["smith_yard", "inn_terrace"],
	"inn_terrace": ["east_mid", "campfire_north"],
	"campfire_north": ["inn_terrace", "campfire_west"],
	"campfire_west": ["campfire_north", "s_bridge_se"]
}

const SPEECH_LINES := {
	"erin": {
		"morning": ["晨露真清新，今天也要把镇务打理好。", "去看看公告板上有没有新委托吧。"],
		"afternoon": ["古石井周围的花坛开得真热闹呢！", "草甸上的微风今天也很柔和。"],
		"evening": ["傍晚的篝火最让人安心了。", "大家辛苦了一天，坐下来暖暖手吧。"]
	},
	"barton": {
		"morning": ["趁炉火正旺，把这批铁胚打实！", "溪水就在工坊边上，淬火最趁手。"],
		"afternoon": ["叮叮当当——好武器靠耐心锤出来！", "有元素核心的话尽管拿来找我附魔。"],
		"evening": ["干完活来旅馆茶座喝一杯，痛快！", "米拉的炖菜香得老远就能闻见。"]
	},
	"mira": {
		"morning": ["擦干净遮阳伞下的茶桌，准备迎客啦！", "早安，今天有刚出炉的麦香面包哦。"],
		"afternoon": ["走累了就在遮阳伞下歇歇脚吧。", "来壶热花茶，听听小溪的流水声～"],
		"evening": ["篝火炖锅已经咕嘟咕嘟响啦！", "夜风凉了，记得在篝火旁多暖暖身子。"]
	},
	"lilian": {
		"morning": ["暖阳农园的土真松软，早安小嫩芽！", "再浇点清水，很快就能丰收啦。"],
		"afternoon": ["刚出炉的甜莓派，路过闻闻香不香？", "风车转起来的话，面粉就能磨得更细呢。"],
		"evening": ["给米拉带了刚烤好的点心一起尝尝！", "傍晚坐在茶座吹吹微风真惬意。"]
	},
	"selena": {
		"morning": ["唔……昨晚记录的风元素波纹很有意思。", "出门去古石井前，再核对一遍笔记。"],
		"afternoon": ["古石井的水纹又产生微弱共振了……", "风克木、木克水……灵脉循环真奇妙。"],
		"evening": ["夜晚星光下，风结晶的微光格外清晰。", "安静的小屋最适合整理今天的样本。"]
	},
	"freya": {
		"morning": ["草甸那边风向不错，今天巡林很顺利！", "早安旅人，出门探索记得带够红药水。"],
		"afternoon": ["溪边的山雀今天叫得格外欢快呢。", "从南桥上看流水，心情一下子就亮堂了！"],
		"evening": ["篝火烤得暖烘烘的，真想带毛球也来烤火。", "明天再去林地边缘看看有没有新足迹。"]
	}
}

var npc_id: String = ""          # Canonical id: erin, barton, mira, lilian, selena, freya
var interact_kind: String = ""   # Modal panel id: mayor, shop, inn, lilian, selena, freya
var display_name: String = ""
var prompt_text: String = ""
var short_badge: String = ""
var map_color: Color = Color.WHITE
var role: String = ""

var rig: Dictionary = {}
var nav_agent: NavigationAgent3D
var walk_speed: float = 2.65
var schedule: Dictionary = {}    # "morning"/"afternoon"/"evening" -> {pos: Vector2, yaw_deg: float, idle: String}

var state: int = State.IDLE
var current_slot: String = ""
var current_idle_anim: String = "default"
var target_yaw: float = 0.0

# Overhead speech bubble state (read by WorldOverlay!)
var bubble_text: String = ""
var bubble_timer: float = 0.0
var bubble_duration: float = 3.0

var _route_queue: Array[Vector2] = []
var _final_goal_xz: Vector2 = Vector2.ZERO
var _final_yaw_rad: float = 0.0
var _final_idle_anim: String = "default"
var _walk_cycle: float = 0.0
var _anim_phase: float = 0.0
var _move_dir_xz: Vector2 = Vector2.ZERO
var _bubble_cooldown: float = 12.0
var _rng := RandomNumberGenerator.new()

# Narrow-lane anti-deadlock & stuck recovery state
var _stuck_timer: float = 0.0
var _leg_timer: float = 0.0
var _last_progress_xz: Vector2 = Vector2.ZERO
var _sidestep_bias: float = 1.0
var _last_step_move_xz: Vector2 = Vector2.ZERO


static func get_time_slot(hours: float) -> String:
	# Morning 07:30 window: 05:30..13:59 | Afternoon 14:00 window: 14:00..19:29 | Evening 19:30 window: 19:30..05:29
	if hours >= 5.5 and hours < 14.0:
		return "morning"
	if hours >= 14.0 and hours < 19.5:
		return "afternoon"
	return "evening"


func setup(spec: Dictionary, npc_index: int) -> void:
	npc_id = String(spec["npc_id"])
	interact_kind = String(spec["kind"])
	display_name = String(spec["name"])
	prompt_text = String(spec["prompt"])
	short_badge = String(spec["badge"])
	map_color = spec["map_color"] as Color
	role = String(spec["role"])
	schedule = (spec["schedule"] as Dictionary).duplicate(true)
	name = "TownNpc_" + npc_id

	_rng.seed = 9001 + npc_index * 137
	_anim_phase = float(npc_index) * 1.9
	_sidestep_bias = 1.0 if npc_index % 2 == 0 else -1.0
	# Stagger initial speech bubble countdown so town feels alive quickly, then strictly 25..40s thereafter!
	_bubble_cooldown = 7.0 + float(npc_index) * 4.2 + _rng.randf_range(0.0, 2.5)

	rig = StyleFactory.create_npc_rig(role)
	var rig_root: Node3D = rig["root"]
	add_child(rig_root)

	nav_agent = NavigationAgent3D.new()
	nav_agent.name = "NavAgent"
	nav_agent.path_desired_distance = 0.72
	nav_agent.target_desired_distance = 0.48
	nav_agent.radius = 0.45
	nav_agent.height = 1.55
	nav_agent.max_speed = walk_speed
	nav_agent.avoidance_enabled = false # Custom right-hand narrow-lane passing + NavRegion pathing prevents physics jitter
	add_child(nav_agent)

	snap_to_time_slot(get_time_slot(GameState.time_hours))


func snap_to_time_slot(slot_name: String) -> void:
	if not schedule.has(slot_name):
		return
	current_slot = slot_name
	var entry: Dictionary = schedule[slot_name]
	var p2: Vector2 = entry["pos"]
	var yaw := deg_to_rad(float(entry["yaw_deg"]))
	position = Vector3(p2.x, WorldMath.get_walk_height(p2.x, p2.y), p2.y)
	rotation.y = yaw
	target_yaw = yaw
	_final_goal_xz = p2
	_final_yaw_rad = yaw
	_final_idle_anim = String(entry.get("idle", role))
	current_idle_anim = _final_idle_anim
	_route_queue.clear()
	state = State.IDLE
	_move_dir_xz = Vector2.ZERO
	_stuck_timer = 0.0
	_leg_timer = 0.0
	_last_progress_xz = p2


func transition_to_time_slot(slot_name: String) -> void:
	if not schedule.has(slot_name):
		return
	if slot_name == current_slot and state == State.IDLE:
		return
	current_slot = slot_name
	var entry: Dictionary = schedule[slot_name]
	var dest: Vector2 = entry["pos"]
	_final_goal_xz = dest
	_final_yaw_rad = deg_to_rad(float(entry["yaw_deg"]))
	_final_idle_anim = String(entry.get("idle", role))

	var cur_xz := Vector2(position.x, position.z)
	if cur_xz.distance_to(dest) < 0.75:
		state = State.IDLE
		current_idle_anim = _final_idle_anim
		target_yaw = _final_yaw_rad
		_route_queue.clear()
		return

	_route_queue = _build_cobblestone_route(cur_xz, dest)
	state = State.WALKING
	_stuck_timer = 0.0
	_leg_timer = 0.0
	_last_progress_xz = cur_xz
	_set_nav_target(_route_queue[0])


func force_show_bubble(custom_text: String = "") -> void:
	if custom_text != "":
		bubble_text = custom_text
	else:
		bubble_text = _pick_speech_line()
	bubble_duration = 3.0
	bubble_timer = bubble_duration
	_bubble_cooldown = _rng.randf_range(25.0, 40.0)


func is_walking() -> bool:
	return state == State.WALKING


func get_bubble_alpha() -> float:
	if bubble_timer <= 0.0 or bubble_text == "":
		return 0.0
	var age := bubble_duration - bubble_timer
	if age < 0.22:
		return clampf(age / 0.22, 0.0, 1.0)
	if bubble_timer < 0.32:
		return clampf(bubble_timer / 0.32, 0.0, 1.0)
	return 1.0


func step_npc(delta: float, player_pos: Vector3, peers: Array, dialogue_paused: bool, current_hours: float) -> void:
	_anim_phase += delta * 2.4

	# 1. Check clock phase transitions (07:30 / 14:00 / 19:30)
	var desired_slot := get_time_slot(current_hours)
	if desired_slot != current_slot:
		transition_to_time_slot(desired_slot)

	# 2. Tick overhead 3-second random speech bubble (25..40s randomized cadence)
	if bubble_timer > 0.0:
		bubble_timer = maxf(0.0, bubble_timer - delta)
		if bubble_timer <= 0.0:
			bubble_text = ""
	elif not dialogue_paused:
		_bubble_cooldown -= delta
		if _bubble_cooldown <= 0.0:
			force_show_bubble()

	# 3. Check player proximity greeting / conversation pause
	var to_hero := Vector2(player_pos.x - position.x, player_pos.z - position.z)
	var dist_hero := to_hero.length()
	var hold_for_player := dialogue_paused or (dist_hero < 2.25 and state == State.IDLE)

	# 4. Movement along NavigationAgent3D + Cobblestone Waypoint Queue + Narrow-Lane Passing Avoidance
	var moving_now := false
	if state == State.WALKING and not dialogue_paused:
		if dist_hero < 1.85:
			# Politely pause & face hero if player walks right up to chat!
			target_yaw = atan2(to_hero.x, to_hero.y)
			_move_dir_xz = Vector2.ZERO
		else:
			moving_now = _step_navigation(delta, peers)
	else:
		_move_dir_xz = Vector2.ZERO

	# 5. Smooth facing yaw & articulated walking / destination-specific idle animation!
	if not moving_now:
		if dist_hero < 5.8 and dist_hero > 0.15:
			target_yaw = atan2(to_hero.x, to_hero.y)
		elif not hold_for_player:
			target_yaw = _final_yaw_rad

	rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 7.0))
	_animate_body(delta, moving_now, dist_hero)


func _step_navigation(delta: float, peers: Array) -> bool:
	if _route_queue.is_empty():
		_finish_walk()
		return false

	var cur_xz := Vector2(position.x, position.z)
	var active_wp: Vector2 = _route_queue[0]
	var dist_wp := cur_xz.distance_to(active_wp)
	var arrive_rad := 0.52 if _route_queue.size() == 1 else 0.92

	if dist_wp <= arrive_rad:
		_route_queue.pop_front()
		_leg_timer = 0.0
		_stuck_timer = 0.0
		_last_progress_xz = cur_xz
		if _route_queue.is_empty():
			_finish_walk()
			return false
		_set_nav_target(_route_queue[0])
		active_wp = _route_queue[0]

	# Query NavigationAgent3D next corner (falls back cleanly to active road waypoint if map is still syncing)
	var steer_target := active_wp
	if nav_agent != null and not nav_agent.is_navigation_finished():
		var next_pt := nav_agent.get_next_path_position()
		var next_xz := Vector2(next_pt.x, next_pt.z)
		if next_xz.distance_to(cur_xz) > 0.12 and next_xz.distance_to(cur_xz) < 35.0:
			steer_target = next_xz

	var to_target := steer_target - cur_xz
	if to_target.length_squared() < 0.0004:
		to_target = active_wp - cur_xz
	var desired_dir := to_target.normalized() if to_target.length_squared() > 0.0004 else Vector2.ZERO

	# Narrow-Lane & Bridge Mouth Anti-Deadlock: smooth right-hand sidestep when two NPCs meet!
	var sep_vec := Vector2.ZERO
	var right_vec := Vector2(-desired_dir.y, desired_dir.x)
	for other_v in peers:
		if other_v == self or not is_instance_valid(other_v):
			continue
		var other: TownNpcAgent = other_v as TownNpcAgent
		var other_xz := Vector2(other.position.x, other.position.z)
		var diff := cur_xz - other_xz
		var d := diff.length()
		if d < 1.75 and d > 0.001:
			var push_w := clampf((1.75 - d) / 1.75, 0.0, 1.0)
			sep_vec += (diff / d) * push_w * 0.95
			# Head-on approaching check -> keep-right gentle pass so nobody deadlocks on 2.6m lanes!
			if desired_dir.length_squared() > 0.1 and other._move_dir_xz.length_squared() > 0.1:
				if desired_dir.dot(other._move_dir_xz) < -0.2:
					sep_vec += right_vec * push_w * 0.85

	var final_dir := (desired_dir + sep_vec * 0.65)
	if final_dir.length_squared() > 0.001:
		final_dir = final_dir.normalized()
	else:
		final_dir = desired_dir

	var step_dist := minf(walk_speed * delta, maxf(0.05, dist_wp))
	var cand_xz := cur_xz + final_dir * step_dist

	# Prevent slipping into the creek when dodging laterally off a bridge!
	if WorldMath.get_creek_factor(cand_xz.x, cand_xz.y) > 0.42 and not WorldMath.is_on_any_bridge(cand_xz.x, cand_xz.y, 0.15, 0.35):
		cand_xz = cur_xz + desired_dir * step_dist

	position.x = clampf(cand_xz.x, WorldMath.TOWN_MIN.x + 1.0, WorldMath.TOWN_MAX.x - 1.0)
	position.z = clampf(cand_xz.y, WorldMath.TOWN_MIN.y + 1.0, WorldMath.TOWN_MAX.y - 1.0)
	position.y = WorldMath.get_walk_height(position.x, position.z)
	_move_dir_xz = final_dir
	_last_step_move_xz = Vector2(position.x, position.z) - cur_xz
	if final_dir.length_squared() > 0.01:
		target_yaw = atan2(final_dir.x, final_dir.y)

	# Progress watchdog & timeout fallback (guarantees zero permanent deadlock in narrow spots!)
	_leg_timer += delta
	_stuck_timer += delta
	if _stuck_timer >= 1.6:
		var moved := Vector2(position.x, position.z).distance_to(_last_progress_xz)
		_last_progress_xz = Vector2(position.x, position.z)
		_stuck_timer = 0.0
		if moved < 0.28:
			# Advance stuck waypoint or gently sidestep + re-request navmesh path
			if _route_queue.size() > 1:
				_route_queue.pop_front()
				_set_nav_target(_route_queue[0])
			else:
				position.x = active_wp.x
				position.z = active_wp.y
				position.y = WorldMath.get_walk_height(position.x, position.z)
				_finish_walk()
				return false
	if _leg_timer >= 14.0:
		_leg_timer = 0.0
		if _route_queue.size() > 1:
			_route_queue.pop_front()
			_set_nav_target(_route_queue[0])
		else:
			position.x = _final_goal_xz.x
			position.z = _final_goal_xz.y
			position.y = WorldMath.get_walk_height(position.x, position.z)
			_finish_walk()
			return false

	return true


func _finish_walk() -> void:
	state = State.IDLE
	current_idle_anim = _final_idle_anim
	target_yaw = _final_yaw_rad
	_move_dir_xz = Vector2.ZERO
	_route_queue.clear()
	position.y = WorldMath.get_walk_height(position.x, position.z)


func _set_nav_target(wp_xz: Vector2) -> void:
	if nav_agent == null:
		return
	nav_agent.target_position = Vector3(wp_xz.x, WorldMath.get_walk_height(wp_xz.x, wp_xz.y), wp_xz.y)


func _build_cobblestone_route(start_xz: Vector2, dest_xz: Vector2) -> Array[Vector2]:
	var route: Array[Vector2] = []
	# Short same-yard hop doesn't need road detour unless crossing the creek!
	var direct_dist := start_xz.distance_to(dest_xz)
	if direct_dist < 8.5 and not _segment_crosses_creek(start_xz, dest_xz):
		route.append(dest_xz)
		return route

	var start_key := _nearest_road_node(start_xz)
	var end_key := _nearest_road_node(dest_xz)
	var keys := _bfs_road_nodes(start_key, end_key)
	for k in keys:
		var pt: Vector2 = ROAD_NODES[k]
		if route.is_empty() or route[route.size() - 1].distance_to(pt) > 0.6:
			route.append(pt)
	if route.is_empty() or route[route.size() - 1].distance_to(dest_xz) > 0.45:
		route.append(dest_xz)
	return route


func _segment_crosses_creek(a: Vector2, b: Vector2) -> bool:
	for i in range(1, 8):
		var p := a.lerp(b, float(i) / 8.0)
		if WorldMath.get_creek_factor(p.x, p.y) > 0.45 and not WorldMath.is_on_any_bridge(p.x, p.y):
			return true
	return false


func _nearest_road_node(pt: Vector2) -> String:
	var best_k := "well_south"
	var best_d := 99999.0
	for k_v in ROAD_NODES.keys():
		var k := String(k_v)
		var np: Vector2 = ROAD_NODES[k]
		# Never pick a road node across the creek if another exists on our bank!
		var d := pt.distance_to(np)
		if _segment_crosses_creek(pt, np):
			d += 35.0
		if d < best_d:
			best_d = d
			best_k = k
	return best_k


func _bfs_road_nodes(start_k: String, end_k: String) -> Array[String]:
	if start_k == end_k:
		return [start_k]
	var queue: Array[String] = [start_k]
	var parent := {start_k: ""}
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		if cur == end_k:
			break
		for nxt_v in ROAD_EDGES.get(cur, []):
			var nxt := String(nxt_v)
			if not parent.has(nxt):
				parent[nxt] = cur
				queue.append(nxt)
	if not parent.has(end_k):
		return [start_k, end_k]
	var out: Array[String] = []
	var node := end_k
	while node != "":
		out.push_front(node)
		node = String(parent.get(node, ""))
	return out


func _pick_speech_line() -> String:
	var bank: Dictionary = SPEECH_LINES.get(npc_id, {})
	var lines: Array = bank.get(current_slot, [])
	if lines.is_empty():
		return "今天伊尔薇亚的风真舒服呀。"
	return String(lines[_rng.randi() % lines.size()])


func _animate_body(delta: float, walking: bool, dist_h: float) -> void:
	var torso: Node3D = rig["torso"]
	var head: Node3D = rig["head"]
	var l_arm: Node3D = rig["left_arm"]
	var r_arm: Node3D = rig["right_arm"]
	var l_leg: Node3D = rig.get("left_leg", null)
	var r_leg: Node3D = rig.get("right_leg", null)

	if walking:
		_walk_cycle += delta * 8.6
		var stride := sin(_walk_cycle)
		torso.position.y = 0.48 + absf(stride) * 0.045
		if l_leg != null and r_leg != null:
			l_leg.rotation.x = stride * 0.56
			r_leg.rotation.x = -stride * 0.56
		# Keep prop-holding hands naturally steadied while swinging free arm!
		l_arm.rotation.z = lerpf(l_arm.rotation.z, 0.08, minf(1.0, delta * 8.0))
		r_arm.rotation.z = lerpf(r_arm.rotation.z, -0.08, minf(1.0, delta * 8.0))
		l_arm.rotation.x = -stride * 0.34 if role != "selena" and role != "inn" else -0.40 - stride * 0.08
		r_arm.rotation.x = stride * 0.34 if role != "lilian" and role != "smith" else -0.44 + stride * 0.08
		head.rotation.y = sin(_walk_cycle * 0.5) * 0.08
		head.rotation.x = 0.0
		head.rotation.z = 0.0
		return

	# Smoothly return legs to neutral stance when standing idle
	if l_leg != null and r_leg != null:
		l_leg.rotation.x = lerpf(l_leg.rotation.x, 0.0, minf(1.0, delta * 9.0))
		r_leg.rotation.x = lerpf(r_leg.rotation.x, 0.0, minf(1.0, delta * 9.0))

	var t := _anim_phase
	torso.position.y = 0.48 + sin(t) * 0.016

	match current_idle_anim:
		"smith_hammer":
			r_arm.rotation.x = -0.52 + sin(t * 2.1) * 0.42
			l_arm.rotation.x = -0.22 + sin(t) * 0.08
			l_arm.rotation.z = 0.08
			r_arm.rotation.z = -0.08
			head.rotation.x = 0.12 + sin(t * 1.1) * 0.06
		"farm_tend":
			l_arm.rotation.x = -0.62 + sin(t * 1.4) * 0.18
			r_arm.rotation.x = -0.58 + cos(t * 1.4) * 0.16
			l_arm.rotation.z = 0.12
			r_arm.rotation.z = -0.12
			head.rotation.x = 0.20 + sin(t * 0.8) * 0.05
		"warm_fire":
			# Warm both hands gently toward the campfire!
			l_arm.rotation.x = -0.76 + sin(t * 1.2) * 0.07
			r_arm.rotation.x = -0.76 + cos(t * 1.2) * 0.07
			l_arm.rotation.z = -0.14
			r_arm.rotation.z = 0.14
			head.rotation.y = sin(t * 0.45) * 0.16
			head.rotation.x = 0.06
		"tea_relax":
			l_arm.rotation.x = -0.34 + sin(t * 0.8) * 0.08
			r_arm.rotation.x = -0.46 + sin(t * 0.9) * 0.10
			l_arm.rotation.z = 0.10
			r_arm.rotation.z = -0.10
			head.rotation.y = sin(t * 0.55) * 0.18
			head.rotation.z = sin(t * 0.7) * 0.06
		"study_crystal", "study_well":
			l_arm.rotation.x = -0.54
			r_arm.rotation.x = -0.60 + sin(t * 1.2) * 0.14
			l_arm.rotation.z = 0.08
			r_arm.rotation.z = -0.08
			head.rotation.x = 0.10 + sin(t * 0.7) * 0.07
			head.rotation.y = sin(t * 0.4) * 0.12
		"ranger_watch":
			l_arm.rotation.x = -0.38
			r_arm.rotation.x = -0.20 + sin(t * 1.2) * 0.12
			l_arm.rotation.z = 0.10
			r_arm.rotation.z = -0.10
			head.rotation.y = sin(t * 0.55) * 0.24
		_:
			# Friendly greeting wave when hero approaches (Erin, Mira, Lilian, Barton!)
			if role == "mayor" or role == "lilian":
				r_arm.rotation.x = -0.42 + sin(t * 0.8) * 0.06
				r_arm.rotation.z = -0.10
				if dist_h < 5.5:
					l_arm.rotation.z = 2.28 + sin(t * 2.7) * 0.24
					l_arm.rotation.x = -0.32
				else:
					l_arm.rotation.z = lerpf(l_arm.rotation.z, 0.12, minf(1.0, delta * 6.0))
					l_arm.rotation.x = sin(t) * 0.08
			elif role == "inn":
				l_arm.rotation.x = -0.42
				l_arm.rotation.z = 0.10
				if dist_h < 5.5:
					r_arm.rotation.z = -2.25 + sin(t * 2.6) * 0.24
					r_arm.rotation.x = -0.30
				else:
					r_arm.rotation.z = lerpf(r_arm.rotation.z, -0.14, minf(1.0, delta * 6.0))
					r_arm.rotation.x = sin(t) * 0.08
			else:
				r_arm.rotation.x = -0.38 + sin(t * 1.4) * 0.18
				l_arm.rotation.x = -0.16 + sin(t) * 0.06
			head.rotation.y = sin(t * 0.55) * 0.14
			head.rotation.z = sin(t * 0.7) * 0.05
