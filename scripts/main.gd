extends Node3D

## Main root coordinator for Elvia Pastoral 2.5D/3D ARPG (Godot 4 · Option B).
## Connects the 120m Ghibli World, 46° narrow-FOV spring-follow Camera with aim look-ahead,
## 3D Ranger Hero, Slimes / Wild Bees / Elite Hornet Queen, Loot Drops, HUD, and Town Modals.

var world_builder: WorldBuilder
var vfx: VfxSpawner
var player: PlayerController
var camera: Camera3D

var enemies_container: Node3D
var projectiles_container: Node3D
var drops_container: Node3D
var enemies: Array[EnemyActor] = []
var drops: Array[LootDrop] = []

var ui_layer: CanvasLayer
var world_overlay: WorldOverlay
var hud: HudController
var panels: ModalPanels

var _cam_focus: Vector3 = Vector3.ZERO
var _cam_zoom: float = 18.5
var _town_entered_once: bool = false
var _smoke_test_mode: bool = false
var _smoke_frames: int = 0
var _smoke_assertions_done: bool = false
var _smoke_phys_ticks: int = 0
var _smoke_arrows: Array[Dictionary] = []
var _capture_dir: String = ""
var _capture_step: int = 0
var _capture_arrows: Array[WindArrow] = []


func _ready() -> void:
	# Custom sharp dark arrow cursor (skip in headless CLI test)
	if DisplayServer.get_name() != "headless":
		Input.set_custom_mouse_cursor(UiTheme.create_arrow_cursor(), Input.CURSOR_ARROW, Vector2(2, 2))

	var uargs := OS.get_cmdline_user_args()
	_smoke_test_mode = uargs.has("--smoke-test")
	var cap_idx := uargs.find("--capture-dir")
	if cap_idx != -1 and cap_idx + 1 < uargs.size():
		_capture_dir = uargs[cap_idx + 1]

	# 1. Build 120m x 120m Ghibli World & Elvia Town
	world_builder = WorldBuilder.new()
	world_builder.name = "WorldBuilder"
	add_child(world_builder)
	world_builder.build_world()

	# 2. VFX, Projectiles, Enemies & Drops Containers
	vfx = VfxSpawner.new()
	vfx.name = "VfxSpawner"
	add_child(vfx)

	projectiles_container = Node3D.new()
	projectiles_container.name = "Projectiles"
	add_child(projectiles_container)

	enemies_container = Node3D.new()
	enemies_container.name = "Enemies"
	add_child(enemies_container)

	drops_container = Node3D.new()
	drops_container.name = "LootDrops"
	add_child(drops_container)

	# 3. 3D Stylized Cartoon Hero at Sunny Starting Meadow
	player = PlayerController.new()
	player.name = "Hero"
	var start_xz := WorldMath.START_POS
	player.position = Vector3(start_xz.x, WorldMath.get_height(start_xz.x, start_xz.y), start_xz.y)
	add_child(player)
	player.bind_systems(
		world_builder,
		vfx,
		Callable(self, "_spawn_wind_arrow"),
		Callable(self, "_get_enemies"),
		Callable(self, "_spawn_loot_drop")
	)
	player.interacted_requested.connect(_on_player_interact)
	player.hero_damaged.connect(_on_hero_damaged)

	# 4. 46° Slanted Top-Down Narrow-FOV Camera (34° FOV, crisp Ghibli diorama feel)
	camera = Camera3D.new()
	camera.name = "TopDownCamera"
	camera.fov = 34.0
	camera.near = 0.2
	camera.far = 220.0
	add_child(camera)
	camera.current = true
	_cam_focus = player.position + Vector3(0, 1.0, 0)
	_update_camera(1.0)

	# 5. Populate Enemies across all 3 Wild Zones
	_spawn_world_enemies()

	# 6. Build Full 2D UI Layer (WorldOverlay + 1:1 5-Region HUD + 6 Modals & Town UI)
	ui_layer = CanvasLayer.new()
	ui_layer.name = "UILayer"
	add_child(ui_layer)

	world_overlay = WorldOverlay.new()
	ui_layer.add_child(world_overlay)

	hud = HudController.new()
	hud.panel_requested.connect(_on_panel_requested)
	ui_layer.add_child(hud)

	panels = ModalPanels.new()
	panels.save_game_requested.connect(_on_save_requested)
	panels.load_game_requested.connect(_on_load_requested)
	panels.new_game_requested.connect(_on_new_game_requested)
	ui_layer.add_child(panels)

	# Welcome non-blocking tip
	GameState.toast_requested.emit(
		"欢迎来到伊尔薇亚暖阳草甸",
		"WASD 移动 · 鼠标瞄准射击 · 空格跨越花篱 · N 键打开天赋树（已有 1 点）",
		Color(0.76, 0.94, 0.45)
	)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if not panels.is_open():
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_cam_zoom = maxf(13.5, _cam_zoom - 1.2)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_cam_zoom = minf(25.0, _cam_zoom + 1.2)

	if event.is_action_pressed("ui_pause"):
		if panels.is_open():
			panels.close_panel()
		else:
			panels.open_panel("settings")
		AudioSynth.play_ui_click()
	elif event.is_action_pressed("ui_inventory"):
		panels.toggle_panel("inventory"); AudioSynth.play_ui_click()
	elif event.is_action_pressed("ui_character"):
		panels.toggle_panel("character"); AudioSynth.play_ui_click()
	elif event.is_action_pressed("ui_map"):
		panels.toggle_panel("map"); AudioSynth.play_ui_click()
	elif event.is_action_pressed("ui_quests"):
		panels.toggle_panel("quests"); AudioSynth.play_ui_click()
	elif event.is_action_pressed("ui_talents"):
		panels.toggle_panel("talents"); AudioSynth.play_ui_click()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	var blocked := panels.is_open()
	GameState.time_paused = blocked

	if not blocked:
		player.update_aim(camera, get_viewport().get_mouse_position())
	player.step_player(dt, blocked)

	# Check reaching Elvia Town along the country road (completes '去镇上看看'!)
	if not _town_entered_once and WorldMath.is_in_town(player.position.x, player.position.z):
		_town_entered_once = true
		GameState.notify_town_visited()

	# Update enemies
	for e in enemies:
		if is_instance_valid(e):
			e.update_enemy(dt, player.position, player.jump_height)

	# Update drops & prune collected
	for i in range(drops.size() - 1, -1, -1):
		var d := drops[i]
		if not is_instance_valid(d) or d.update_drop(dt, player.position):
			drops.remove_at(i)

	# Smooth spring-follow camera with 6% mouse look-ahead for fluid archery kiting
	_update_camera(minf(1.0, dt * 6.5))

	# Update GPU grass clipmap, grass parting, canopy occlusion fade, scheduled Town NPCs & day/night sky
	world_builder.update_world(dt, player.position, camera.global_position, _cam_focus, blocked)

	# Update 2D projected HUD & WorldOverlay (with live NPC radar dots & 3-second speech bubbles!)
	var near_inter := world_builder.get_nearest_interactable(player.position, 3.6) if not blocked else {}
	world_overlay.update_overlay(dt, camera, enemies, drops, near_inter, world_builder.town_npcs, blocked)
	hud.update_hud(dt, player.position, player.aim_dir, enemies, world_builder.town_npcs)
	if panels.is_open():
		panels.set_world_context(player.position, enemies, world_builder.town_npcs)

	# Optional headless automated smoke verification
	if _smoke_test_mode and not _smoke_assertions_done:
		_smoke_frames += 1
		if _smoke_frames == 5:
			_smoke_assertions_done = true
			_run_smoke_assertions()
	elif _capture_dir != "":
		_step_visual_capture()


func _physics_process(_delta: float) -> void:
	if _smoke_test_mode and _smoke_assertions_done and not _smoke_arrows.is_empty():
		_smoke_phys_ticks += 1
		if _smoke_phys_ticks >= 25:
			for entry in _smoke_arrows:
				var a: WindArrow = entry["arrow"]
				var label: String = entry["label"]
				var expect_surf: String = entry["surface"]
				var max_z: float = float(entry["max_z"])
				assert(is_instance_valid(a), "Arrow freed prematurely: " + label)
				assert(a.is_stuck, "Arrow passed through obstacle (%s) at pos=%s" % [label, str(a.position)])
				assert(a.stuck_surface == expect_surf, "Arrow surface mismatch (%s): got %s expected %s" % [label, a.stuck_surface, expect_surf])
				assert(a.position.z <= max_z, "Arrow penetrated past obstacle center (%s): z=%.2f > %.2f" % [label, a.position.z, max_z])
			print("ARROW_COLLISION_VERIFIED count=%d surfaces=stone,foliage,wood" % _smoke_arrows.size())
			_smoke_arrows.clear()
			print("SMOKE_TEST_PASSED lv=%d hp=%d mp=%d gold=%d enemies=%d interactables=%d npcs=%d aggro=%d" % [
				GameState.level, GameState.get_max_hp(), GameState.get_max_mp(), GameState.gold,
				enemies.size(), world_builder.interactables.size(), world_builder.town_npc_rigs.size(), GameState.active_aggro_count
			])
			get_tree().quit(0)


func _update_camera(lerp_amt: float) -> void:
	var look_ahead := Vector3(player.aim_dir.x, 0.0, player.aim_dir.z) * (_cam_zoom * 0.065)
	var desired_focus := player.position + Vector3(0.0, 1.0, 0.0) + look_ahead
	_cam_focus = _cam_focus.lerp(desired_focus, lerp_amt)

	# ~46° elevation angle above horizon
	var elev_rad := deg_to_rad(46.0)
	var offset := Vector3(0.0, sin(elev_rad) * _cam_zoom, cos(elev_rad) * _cam_zoom)
	camera.position = _cam_focus + offset
	camera.look_at(_cam_focus, Vector3.UP)


func _spawn_world_enemies() -> void:
	# 7 Lv.1 Meadow Slimes patrolling Sunny Meadow & Woodland border
	var slime_spots := [
		Vector2(-7.0, 6.5),
		Vector2(8.5, 11.5),
		Vector2(-3.5, 22.0),
		Vector2(4.5, -1.5),
		Vector2(-15.0, 12.0),
		Vector2(-19.0, -5.0),
		Vector2(-26.0, -16.0)
	]
	for sp in slime_spots:
		_add_enemy("meadow_slime", sp, "")

	# 2 pairs of Lv.2 Wild Bees inside the Jumpable Hedge Glades (group hive aggro!)
	_add_enemy("wild_bee", Vector2(18.5, 16.5), "hive_north")
	_add_enemy("wild_bee", Vector2(21.5, 17.8), "hive_north")

	_add_enemy("wild_bee", Vector2(31.5, 18.5), "hive_east")
	_add_enemy("wild_bee", Vector2(33.8, 21.0), "hive_east")

	# 1 Lv.3 Elite Hornet Queen mini-boss in deep southeast hedge glade
	_add_enemy("hornet_queen", Vector2(27.0, 29.5), "hive_royal")


func _add_enemy(kind: String, pos_xz: Vector2, hive_id: String) -> void:
	var e := EnemyActor.new()
	enemies_container.add_child(e)
	e.setup(
		kind,
		pos_xz,
		vfx,
		hive_id,
		Callable(self, "_on_hive_alerted"),
		Callable(player, "take_enemy_hit")
	)
	e.damaged.connect(_on_enemy_damaged)
	e.died.connect(_on_enemy_died)
	enemies.append(e)


func _get_enemies() -> Array:
	return enemies


func _on_hive_alerted(hive_id: String, source: EnemyActor) -> void:
	for e in enemies:
		if is_instance_valid(e) and e.alive and e != source and e.hive_group == hive_id:
			e.trigger_aggro(false)


func _on_enemy_damaged(
	world_pos: Vector3,
	amount: int,
	is_crit: bool,
	elem_relation: String = "neutral",
	atk_element: String = "none"
) -> void:
	var txt := "%d!" % amount if is_crit else "%d" % amount
	var col := Color("#ffe047") if is_crit else Color("#ffffff")
	var sz := 21 if is_crit else 16
	if elem_relation == "counter":
		txt = "克制 %d!" % amount
		col = GameState.get_element_color(atk_element, Color("#ffe047")).lerp(Color("#fff285"), 0.42)
		sz = 22
	elif elem_relation == "resisted" or elem_relation == "same_element":
		txt = "抵抗 %d" % amount
		col = Color("#b4bec7")
		sz = 14
	world_overlay.spawn_floating_text(world_pos, txt, col, sz, 0.90)


func _on_hero_damaged(amount: int) -> void:
	world_overlay.spawn_floating_text(player.position + Vector3(0, 2.0, 0), "-%d" % amount, Color("#ff645c"), 17, 0.9)


func _on_enemy_died(enemy: EnemyActor, world_pos: Vector3, xp_gain: int, gold_gain: int, drop_list: Array) -> void:
	GameState.add_gold(gold_gain)
	AudioSynth.play_coin()
	GameState.add_xp(xp_gain)
	GameState.notify_enemy_killed(enemy.kind)

	world_overlay.spawn_floating_text(world_pos + Vector3(0, 1.5, 0), "+%d 经验" % xp_gain, Color("#fff285"), 15, 1.15)
	world_overlay.spawn_floating_text(world_pos + Vector3(0.4, 1.1, 0), "+%d 金币" % gold_gain, Color("#ffd147"), 14, 1.05)

	for item_entry in drop_list:
		_spawn_loot_drop(world_pos, String(item_entry["id"]), int(item_entry["count"]))


func _spawn_wind_arrow(
	origin: Vector3,
	dir: Vector3,
	dmg: float,
	kb: float,
	spd: float,
	pierce: int,
	slow_sec: float,
	crit: bool,
	col: Color,
	scl: float,
	proj_kind: String = "arrow",
	return_target: Node3D = null,
	atk_elem: String = "none"
) -> WindArrow:
	var arrow := WindArrow.new()
	projectiles_container.add_child(arrow)
	arrow.setup(origin, dir, dmg, kb, spd, pierce, slow_sec, crit, col, vfx, Callable(self, "_get_enemies"), scl, proj_kind, return_target, atk_elem)
	return arrow


func _spawn_loot_drop(world_pos: Vector3, item_id: String, count: int) -> void:
	var d := LootDrop.new()
	drops_container.add_child(d)
	d.setup(world_pos, item_id, count)
	drops.append(d)


func _on_player_interact() -> void:
	if panels.is_open():
		return
	var near := world_builder.get_nearest_interactable(player.position, 3.8)
	if near.is_empty():
		return
	AudioSynth.play_ui_click()
	panels.open_panel(String(near["kind"]))


func _on_panel_requested(panel_id: String) -> void:
	panels.toggle_panel(panel_id)


func _on_save_requested() -> void:
	if GameState.save_game(player.position):
		GameState.toast_requested.emit("旅行进度已保存", "已写入本地存档文件", Color(0.68, 0.94, 0.56))


func _on_load_requested() -> void:
	if GameState.load_game():
		if GameState.has_saved_pos:
			player.position = GameState.player_saved_pos
			player.position.y = WorldMath.get_walk_height(player.position.x, player.position.z)
		world_builder.snap_npcs_to_clock(GameState.time_hours)
		GameState.toast_requested.emit("已读取本地存档", "欢迎回到伊尔薇亚！", Color(0.68, 0.94, 0.56))


func _on_new_game_requested() -> void:
	GameState.reset_new_game()
	var start_xz := WorldMath.START_POS
	player.position = Vector3(start_xz.x, WorldMath.get_walk_height(start_xz.x, start_xz.y), start_xz.y)
	world_builder.snap_npcs_to_clock(GameState.time_hours)
	_town_entered_once = false


func _run_smoke_assertions() -> void:
	# 1. Verify exact GDD level formulas, combat kill, quest completion, talent unlock & save/load!
	assert(GameState.level == 1 and GameState.get_max_hp() == 106 and GameState.get_max_mp() == 47, "Lv.1 formula mismatch")
	assert(GameState.gold == 4 and GameState.talent_points == 1, "Initial gold/talent mismatch")
	assert(GameState.unlock_talent("multishot"), "Should unlock Q multishot with initial talent point")
	assert(GameState.is_skill_unlocked("Q", 2), "Bow Q skill should be unlocked")
	assert(not GameState.is_skill_unlocked("Q", 1), "Sword Q should remain locked initially")

	# 2. Verify all 4 weapon talent branches, dynamic HUD switching, casting, and free reset!
	GameState.talent_points += 12
	for tid in [
		"whirlwind_slash", "keen_edge", "sword_wave",
		"timber_cleave", "lumberjack_vigor", "throwing_axe",
		"earth_shatter", "ore_prospector", "meteor_strike"
	]:
		assert(GameState.unlock_talent(tid), "Failed to unlock weapon talent: " + tid)

	var expected_hud := {
		1: ["旋风", "剑气"],
		2: ["多重", "贯日"],
		3: ["重劈", "飞斧"],
		4: ["震地", "崩山"]
	}
	for slot in [1, 2, 3, 4]:
		GameState.set_active_slot(slot)
		var q_info := GameState.get_skill_hud_info("Q")
		var r_info := GameState.get_skill_hud_info("R")
		assert(String(q_info["short"]) == expected_hud[slot][0], "Q HUD mismatch on slot %d" % slot)
		assert(String(r_info["short"]) == expected_hud[slot][1], "R HUD mismatch on slot %d" % slot)
		GameState.mp = float(GameState.get_max_mp())
		GameState.skill_cooldowns["Q"] = 0.0
		GameState.skill_cooldowns["R"] = 0.0
		player._cast_skill_q()
		player._cast_skill_r()
		player._attack_cd = 0.0
		player._perform_primary_attack()
		# Step through full swing duration so every delayed melee VFX callback fires and ticks cleanly!
		for _step_i in 8:
			player.step_player(0.05, true)
			vfx._process(0.05)
	GameState.set_active_slot(2)

	var pts_before_reset := GameState.talent_points
	var refunded := GameState.reset_talents()
	assert(refunded == 10, "Expected 10 refunded talents, got %d" % refunded)
	assert(GameState.talent_points == pts_before_reset + 10, "Talent points refund mismatch")
	assert(GameState.unlock_talent("multishot"), "Should re-unlock multishot after reset")

	# 3. Verify Wild Bee hive group alert + first-time tutorial trigger
	var bee: EnemyActor = null
	for e in enemies:
		if e.kind == "wild_bee":
			bee = e
			break
	assert(bee != null, "Wild bee should exist")
	bee.trigger_aggro(true)
	assert(GameState.alert_tutorial_shown, "Alert tutorial should trigger on first wild bee aggro")
	assert(GameState.active_aggro_count >= 2, "Hive group aggro should alert partner bee too")

	# 4. Verify all 15 system, town & story NPC modal panels open and render cleanly
	for pid in ["inventory", "character", "map", "quests", "talents", "settings", "board", "shop", "mayor", "inn", "lilian", "selena", "freya", "campfire", "sign"]:
		panels.open_panel(pid)
		assert(panels.is_open() and panels.active_panel == pid, "Panel failed to open: " + pid)
	panels.close_panel()

	# 5. Simulate killing 5 slimes -> triggers Lv.2 & auto-completes '赶走草甸的史莱姆'
	for i in 5:
		GameState.add_xp(14)
		GameState.notify_enemy_killed("meadow_slime")
	assert(GameState.level >= 2, "Should reach Lv.2+ after 5 slimes + quest reward")
	assert(GameState.completed_quests.has("clear_slimes"), "Slime commission should auto-complete")
	assert(GameState.get_max_hp() == 106 + (GameState.level - 1) * 16, "HP formula mismatch")
	assert(GameState.get_max_mp() == 47 + (GameState.level - 1) * 7, "MP formula mismatch")

	# 6. Verify v0.6.0 ContentLoader JSON databases, 5-element multipliers, and elemental combat settlement!
	assert(GameState.config_loaded, "res://data/elvia_ch1_ch2_config.json failed to load")
	assert(GameState.ITEM_DB.size() == 20, "Expected 20 merged items (7 base + 13 new), got %d" % GameState.ITEM_DB.size())
	assert(GameState.QUEST_TEMPLATES.size() == 13, "Expected 13 merged quests (5 base + 8 new), got %d" % GameState.QUEST_TEMPLATES.size())
	assert(GameState.NPC_DB.size() == 6, "Expected 6 NPCs (3 classic + 3 new), got %d" % GameState.NPC_DB.size())
	assert(GameState.MONSTER_DB.size() == 6, "Expected 6 elemental monsters from config, got %d" % GameState.MONSTER_DB.size())

	var r_ctr := GameState.get_element_damage_info("wind", "wood")
	var r_res := GameState.get_element_damage_info("wind", "ice")
	var r_same := GameState.get_element_damage_info("wind", "wind")
	var r_neu := GameState.get_element_damage_info("wind", "fire")
	var r_none := GameState.get_element_damage_info("none", "wood")
	var r_wf := GameState.get_element_damage_info("water", "fire")
	assert(is_equal_approx(float(r_ctr["mult"]), 1.5) and String(r_ctr["relation"]) == "counter", "Wind -> Wood should be 1.5x counter")
	assert(is_equal_approx(float(r_res["mult"]), 0.6) and String(r_res["relation"]) == "resisted", "Wind -> Ice should be 0.6x resisted")
	assert(is_equal_approx(float(r_same["mult"]), 0.6) and String(r_same["relation"]) == "same_element", "Wind -> Wind should be 0.6x same_element")
	assert(is_equal_approx(float(r_neu["mult"]), 1.0) and String(r_neu["relation"]) == "neutral", "Wind -> Fire should be 1.0x neutral")
	assert(is_equal_approx(float(r_none["mult"]), 1.0), "None -> Wood should be 1.0x neutral")
	assert(is_equal_approx(float(r_wf["mult"]), 1.5), "Water -> Fire should be 1.5x counter")

	# Live combat test against a Wood-element Thorn Slime from MONSTER_DB
	var test_slime := EnemyActor.new()
	enemies_container.add_child(test_slime)
	test_slime.setup("thorn_slime", Vector2(0.0, 20.0), vfx, "", Callable(), Callable())
	assert(test_slime.element == "wood" and test_slime.enemy_level == 7 and int(test_slime.max_hp) == 165, "thorn_slime config mismatch")
	var hp_before := test_slime.hp
	test_slime.take_hit(20.0, Vector3.ZERO, false, 0.0, "wind")
	assert(is_equal_approx(hp_before - test_slime.hp, 30.0), "Wind attack vs Wood thorn_slime should deal 30 dmg (1.5x), dealt %.1f" % (hp_before - test_slime.hp))
	hp_before = test_slime.hp
	test_slime.take_hit(20.0, Vector3.ZERO, false, 0.0, "wood")
	assert(is_equal_approx(hp_before - test_slime.hp, 12.0), "Wood attack vs Wood thorn_slime should deal 12 dmg (0.6x), dealt %.1f" % (hp_before - test_slime.hp))
	test_slime.queue_free()

	# 7. Verify Ch1 Story Trigger Chain: clear_woodland_boss -> ch1_crystal_mystery -> Selena turn-in -> Ch1 side quests!
	assert(GameState.accept_quest("clear_woodland_boss", true), "Should accept clear_woodland_boss")
	GameState.notify_enemy_killed("hornet_queen")
	assert(GameState.completed_quests.has("clear_woodland_boss"), "clear_woodland_boss should auto-complete on hornet_queen kill")
	assert(GameState.available_quests.has("ch1_crystal_mystery"), "ch1_crystal_mystery must unlock automatically after clear_woodland_boss")
	assert(GameState.accept_quest("ch1_crystal_mystery", true), "Should accept ch1_crystal_mystery")
	GameState.add_item("bee_crystal", 1, false)
	assert(GameState.notify_quest_event("talk", "selena"), "Talking to Selena with bee_crystal should complete talk objective")
	assert(GameState.is_quest_ready_to_turn_in("ch1_crystal_mystery"), "ch1_crystal_mystery should be ready to turn in")
	assert(GameState.complete_quest("ch1_crystal_mystery"), "Should complete ch1_crystal_mystery")
	assert(GameState.get_affection("selena") == 15, "Selena affection should be +15")
	assert(GameState.has_flag("npc_selena"), "npc_selena flag should be unlocked")
	assert(GameState.available_quests.has("ch1_mill_reopen"), "ch1_mill_reopen should unlock after ch1_crystal_mystery")
	assert(GameState.available_quests.has("ch1_well_companion"), "ch1_well_companion should unlock after ch1_crystal_mystery")

	# 8. Verify Elemental Gem Forging + Reusable Weapon Infusion Slots + v2 Save/Load + v0.5.0 Legacy Save Compatibility!
	GameState.add_item("wind_core", 1, false)
	GameState.add_item("ore_chunk", 3, false)
	assert(GameState.craft_element_gem("wind"), "Should forge gem_wind_stone")
	assert(GameState.set_weapon_element(1, "wind"), "Should infuse wind into sword slot 1")
	assert(GameState.set_weapon_element(2, "wind"), "Reusable wind gem should also infuse bow slot 2")
	assert(GameState.get_weapon_element(1) == "wind" and GameState.get_weapon_element(2) == "wind", "Weapon elements mismatch")

	assert(world_builder.town_npc_rigs.size() == 6, "Expected 6 detailed town NPC rigs (3 classic + 3 new), got %d" % world_builder.town_npc_rigs.size())
	assert(world_builder.mill_windmill_hub != null, "Expected rotating windmill hub on Lilian's Mill Cottage")

	assert(GameState.save_game(player.position), "Save v2 JSON failed")
	GameState.set_weapon_element(1, "none")
	assert(GameState.load_game(), "Load v2 JSON failed")
	assert(GameState.get_weapon_element(1) == "wind", "v2 Save/Load should restore integer-key weapon_elements[1] == wind")
	assert(GameState.get_affection("selena") == 15, "v2 Save/Load should restore Selena affection")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.SAVE_PATH))

	# Synthetic v0.5.0 legacy save payload (no save_version, no weapon_elements, clear_woodland_boss completed!)
	var legacy_v05_save := {
		"level": 3,
		"xp": 20,
		"hp": 138.0,
		"mp": 61.0,
		"gold": 95,
		"talent_points": 2,
		"weapon_upgrade": 2,
		"active_slot": 2,
		"unlocked_talents": {"multishot": true},
		"inventory": {"red_potion": 3, "bee_crystal": 2},
		"active_quests": {},
		"completed_quests": {"visit_town": true, "clear_slimes": true, "clear_woodland_boss": true},
		"day": 2,
		"time_hours": 10.5,
		"alert_tutorial_shown": true,
		"player_pos": [30.0, 0.45, -28.0]
	}
	assert(GameState.load_save_dict(legacy_v05_save), "v0.5.0 legacy save load failed")
	assert(GameState.weapon_upgrade == 2 and GameState.get_weapon_element(1) == "none", "v0.5.0 legacy save should preserve +2 upgrade and default none element")
	assert(GameState.available_quests.has("ch1_crystal_mystery"), "Loading v0.5.0 save with clear_woodland_boss done must auto-unlock ch1_crystal_mystery")
	# Verify old v0.5.0 town save spot (30, -28) sits on dry land (not in the creek!)
	assert(WorldMath.get_creek_factor(30.0, -28.0) < 0.15, "Old v0.5.0 save spot (30, -28) should remain dry")
	print("V06_PHASE1_VERIFIED items=%d quests=%d npcs=%d monsters=%d ch1_unlocked=true legacy_v05_compat=true" % [
		GameState.ITEM_DB.size(), GameState.QUEST_TEMPLATES.size(), GameState.NPC_DB.size(), GameState.MONSTER_DB.size()
	])

	# 9. Verify 90m x 80m Pelican-Town NavigationRegion3D bake, single-source-of-truth arch bridge elevation,
	#    3-slot NPC walking schedules (07:30 -> 14:00 -> 19:30), narrow-lane passing & 3s speech bubbles!
	assert(world_builder.town_nav_baked and world_builder.town_nav_poly_count > 100, "TownNavRegion failed to bake: polys=%d" % world_builder.town_nav_poly_count)
	for br in WorldMath.BRIDGES:
		var bc: Vector2 = br["center"]
		var crest_y := WorldMath.get_walk_height(bc.x, bc.y)
		var expect_crest := float(br["base_y"]) + float(br["arch_rise"])
		assert(is_equal_approx(crest_y, expect_crest), "Bridge crest height mismatch (%s): got %.3f expected %.3f" % [String(br["id"]), crest_y, expect_crest])
		var end_pt := WorldMath.bridge_local_to_world(br, 0.0, float(br["length"]) * 0.5)
		assert(absf(WorldMath.get_walk_height(end_pt.x, end_pt.y) - float(br["base_y"])) < 0.05, "Bridge mouth should sit flush with town plateau")

	# Simulate 07:30 (Morning) -> 14:00 (Afternoon): verify Selena walks OVER South Arch Bridge!
	GameState.time_hours = 7.5
	world_builder.snap_npcs_to_clock(7.5)
	var selena := world_builder.get_town_npc("selena")
	var lilian := world_builder.get_town_npc("lilian")
	var barton := world_builder.get_town_npc("barton")
	var erin := world_builder.get_town_npc("erin")
	assert(selena != null and lilian != null and barton != null and erin != null, "Scheduled TownNpcAgents missing")
	var selena_morning_xz := Vector2(selena.position.x, selena.position.z)

	GameState.time_hours = 14.0
	var selena_peak_y := 0.0
	for _tick in 360:
		world_builder.update_world(0.1, Vector3(-20.0, 0.0, 20.0), camera.global_position, _cam_focus, false)
		selena_peak_y = maxf(selena_peak_y, selena.position.y)
	assert(selena_peak_y >= 0.80, "Selena should walk OVER South Arch Bridge crest (>=0.80m), peak_y=%.2f" % selena_peak_y)
	var selena_afternoon_xz := Vector2(selena.position.x, selena.position.z)
	assert(selena_afternoon_xz.distance_to(selena_morning_xz) > 25.0, "Selena should have moved from Scholar Cottage to Central Well")
	for npc in world_builder.town_npcs:
		assert(not npc.is_walking(), "NPC %s failed to finish Morning->Afternoon schedule cleanly" % String(npc.npc_id))

	# Simulate 14:00 (Afternoon) -> 19:30 (Evening): verify Lilian crosses bridge to Inn Terrace & Erin/Mira/Freya gather at Campfire!
	GameState.time_hours = 19.5
	var lilian_peak_y := 0.0
	for _tick in 450:
		world_builder.update_world(0.1, Vector3(-20.0, 0.0, 20.0), camera.global_position, _cam_focus, false)
		lilian_peak_y = maxf(lilian_peak_y, lilian.position.y)
	assert(lilian_peak_y >= 0.80, "Lilian should walk OVER an Arch Bridge to Inn Terrace (>=0.80m), peak_y=%.2f" % lilian_peak_y)
	for npc in world_builder.town_npcs:
		assert(not npc.is_walking(), "NPC %s failed to finish Afternoon->Evening schedule cleanly" % String(npc.npc_id))
	var campfire_xz := Vector2(68.5, -38.5)
	assert(Vector2(erin.position.x, erin.position.z).distance_to(campfire_xz) < 5.0, "Erin should be at Campfire Terrace at 19:30")
	assert(Vector2(barton.position.x, barton.position.z).distance_to(Vector2(74.8, -51.5)) < 1.5, "Barton should be at Inn Tea Terrace at 19:30")

	# Verify dynamic interactables sync directly with moved NPC global_position
	var near_barton := world_builder.get_nearest_interactable(barton.global_position, 2.0)
	assert(String(near_barton.get("kind", "")) == "shop", "Dynamic interactable should follow Barton to Inn Tea Terrace")

	# Verify 3-second overhead speech bubble lifecycle (fade-in -> visible -> auto-expire at 3s)
	barton.force_show_bubble("干完活来旅馆茶座喝一杯，痛快！")
	barton.step_npc(0.25, Vector3(-20.0, 0.0, 20.0), world_builder.town_npcs, false, 19.5)
	assert(barton.bubble_text != "" and barton.get_bubble_alpha() >= 0.95, "Speech bubble should become visible")
	for _bt in 32:
		barton.step_npc(0.1, Vector3(-20.0, 0.0, 20.0), world_builder.town_npcs, false, 19.5)
	assert(barton.bubble_timer <= 0.0 and barton.bubble_text == "", "Speech bubble should auto-expire after 3s")

	# Verify narrow-lane head-on passing (Erin & Barton walking opposite directions along the same 2.6m corridor!)
	erin.position = Vector3(50.0, WorldMath.get_walk_height(50.0, -61.0), -61.0)
	barton.position = Vector3(50.0, WorldMath.get_walk_height(50.0, -71.0), -71.0)
	erin._route_queue.assign([Vector2(50.0, -71.0)])
	erin._final_goal_xz = Vector2(50.0, -71.0)
	erin.state = erin.State.WALKING
	erin._set_nav_target(Vector2(50.0, -71.0))
	barton._route_queue.assign([Vector2(50.0, -61.0)])
	barton._final_goal_xz = Vector2(50.0, -61.0)
	barton.state = barton.State.WALKING
	barton._set_nav_target(Vector2(50.0, -61.0))
	for _pt in 120:
		erin.step_npc(0.1, Vector3(-20.0, 0.0, 20.0), world_builder.town_npcs, false, 19.5)
		barton.step_npc(0.1, Vector3(-20.0, 0.0, 20.0), world_builder.town_npcs, false, 19.5)
	assert(not erin.is_walking() and not barton.is_walking(), "Head-on narrow-lane passing should complete without deadlock")

	# Restore legacy save state time (10.5) cleanly before final arrow test
	GameState.time_hours = 10.5
	world_builder.snap_npcs_to_clock(10.5)
	print("PELICAN_TOWN_NAV_VERIFIED nav_polys=%d bridges=%d selena_bridge_y=%.2f lilian_bridge_y=%.2f schedule_3slots=ok bubbles=ok dynamic_map=ok" % [
		world_builder.town_nav_poly_count, WorldMath.BRIDGES.size(), selena_peak_y, lilian_peak_y
	])

	# 10. Launch 3 physics-raycast arrows straight into Boulder (stone), Hedge (foliage), and Tree (wood)!
	# Verified in _physics_process after 25 physics ticks!
	_smoke_arrows.clear()
	_smoke_phys_ticks = 0
	var a_stone := _spawn_wind_arrow(Vector3(-7.5, WorldMath.get_height(-7.5, 13.0) + 0.68, 13.0), Vector3(0.0, 0.0, 1.0), 16.0, 5.0, 28.0, 1, 0.0, false, Color("#d8ff6e"), 1.0)
	var a_hedge := _spawn_wind_arrow(Vector3(5.0, WorldMath.get_height(5.0, 13.2) + 0.68, 13.2), Vector3(0.0, 0.0, 1.0), 16.0, 5.0, 28.0, 1, 0.0, false, Color("#d8ff6e"), 1.0)
	var a_wood := _spawn_wind_arrow(Vector3(-10.5, WorldMath.get_height(-10.5, 18.0) + 0.68, 18.0), Vector3(0.0, 0.0, 1.0), 16.0, 5.0, 28.0, 1, 0.0, false, Color("#d8ff6e"), 1.0)
	_smoke_arrows = [
		{"arrow": a_stone, "label": "meadow_boulder", "surface": "stone", "max_z": 16.5},
		{"arrow": a_hedge, "label": "practice_hedge", "surface": "foliage", "max_z": 16.5},
		{"arrow": a_wood, "label": "meadow_tree", "surface": "wood", "max_z": 22.0}
	]


func _reset_vfx_for_capture() -> void:
	for c in vfx.get_children():
		c.queue_free()
	vfx._particles.clear()
	vfx._slashes.clear()
	vfx._shader_arcs.clear()
	vfx._telegraphs.clear()
	for c in projectiles_container.get_children():
		c.queue_free()
	player._pending_vfx.clear()
	player._backflip_timer = 0.0
	player._backflip_vel = Vector3.ZERO
	player.jump_height = 0.0
	player._jump_vel = 0.0


func _sim_capture_action(total_sec: float, step_dt: float = 0.015) -> void:
	vfx.set_process(false)
	player.capture_freeze = false
	var t := 0.0
	while t < total_sec:
		var dt := minf(step_dt, total_sec - t)
		player.step_player(dt, true)
		vfx._process(dt)
		t += dt
	player.capture_freeze = true


func _clear_all_npc_bubbles() -> void:
	for npc in world_builder.town_npcs:
		if is_instance_valid(npc):
			npc.bubble_timer = 0.0
			npc.bubble_text = ""


func _step_visual_capture() -> void:
	_capture_step += 1
	var town_y := WorldMath.TOWN_PLATEAU_Y

	if _capture_step == 2:
		# === SHOT 1: Morning 07:30 West Town (Town Hall, Well Flowerbed Ring, Windmill & 6-Plot Farm Garden, Creek & South Bridge) ===
		GameState.notify_town_visited()
		GameState.time_hours = 7.5
		GameState.time_changed.emit()
		world_builder.snap_npcs_to_clock(7.5)
		world_builder.update_day_night(7.5)
		_clear_all_npc_bubbles()
		var lilian := world_builder.get_town_npc("lilian")
		var erin := world_builder.get_town_npc("erin")
		if lilian != null:
			lilian.force_show_bubble("暖阳农园的土真松软，早安小嫩芽！")
			lilian.bubble_timer = 2.2
		if erin != null:
			erin.force_show_bubble("晨露真清新，今天也要把镇务打理好。")
			erin.bubble_timer = 2.2
		hud._toast_card.visible = false
		hud._toast_active_timer = 0.0
		hud._toast_queue.clear()

		player.position = Vector3(44.5, WorldMath.get_walk_height(44.5, -56.0), -56.0)
		player.aim_dir = Vector3(-0.2, 0.0, -0.98).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		player.capture_freeze = true
		_cam_zoom = 43.0
		_cam_focus = Vector3(38.0, town_y + 1.2, -62.5)
		_update_camera(1.0)
	elif _capture_step == 4:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("01_morning_0730_west_town.png"))

		# === SHOT 2: Morning 07:30 East Bank (Riverside Blacksmith Forge, North Arch Bridge, Inn Striped Umbrella Tea Tables!) ===
		_clear_all_npc_bubbles()
		var barton := world_builder.get_town_npc("barton")
		var mira := world_builder.get_town_npc("mira")
		if barton != null:
			barton.force_show_bubble("溪水就在工坊边上，淬火最趁手！")
			barton.bubble_timer = 2.2
		if mira != null:
			mira.force_show_bubble("擦干净遮阳伞下的茶桌，准备迎客啦！")
			mira.bubble_timer = 2.2
		player.position = Vector3(74.8, WorldMath.get_walk_height(74.8, -56.5), -56.5)
		player.aim_dir = Vector3(0.45, 0.0, -0.89).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		_cam_zoom = 35.0
		_cam_focus = Vector3(78.5, town_y + 1.2, -55.0)
		_update_camera(1.0)
	elif _capture_step == 6:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("02_morning_0730_east_creek.png"))

		# === SHOT 3: Afternoon 14:00 Mid-Walk across South Arch Bridge & Central Well (Sunlit Grass, Winding Paths, Live Bridge Crossing!) ===
		GameState.time_hours = 14.0
		GameState.time_changed.emit()
		world_builder.snap_npcs_to_clock(7.5)
		# Simulate 7.2 seconds of live walking so Selena & Freya are actively walking across South Bridge & lanes!
		for _st in 72:
			world_builder.update_world(0.1, Vector3(-20.0, 0.0, 20.0), camera.global_position, _cam_focus, false)
		world_builder.update_day_night(14.0)
		_clear_all_npc_bubbles()
		var selena := world_builder.get_town_npc("selena")
		var freya := world_builder.get_town_npc("freya")
		if selena != null:
			selena.force_show_bubble("去古石井观测一下下午的灵脉水纹～")
			selena.bubble_timer = 2.2
		if freya != null:
			freya.force_show_bubble("从南桥上看流水，心情一下子就亮堂了！")
			freya.bubble_timer = 2.2
		# Place Hero standing right near the South Wood-Stone Arch Bridge approach to verify foot-to-bridge alignment too!
		player.position = Vector3(50.0, WorldMath.get_walk_height(50.0, -42.0), -42.0)
		player.aim_dir = Vector3(-0.5, 0.0, -0.86).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		_cam_zoom = 24.0
		_cam_focus = Vector3(50.0, town_y + 1.1, -46.5)
		_update_camera(1.0)
	elif _capture_step == 8:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("03_afternoon_1400_bridge_walk.png"))

		# === SHOT 4: Evening 19:30 (Warm Dusk Glow, Lit Lanterns & Windows, Campfire Terrace Gathering + Inn Umbrella Tea Terrace!) ===
		GameState.time_hours = 19.5
		GameState.time_changed.emit()
		world_builder.snap_npcs_to_clock(19.5)
		world_builder.update_day_night(19.5)
		_clear_all_npc_bubbles()
		var erin := world_builder.get_town_npc("erin")
		var barton := world_builder.get_town_npc("barton")
		var mira := world_builder.get_town_npc("mira")
		if erin != null:
			erin.force_show_bubble("傍晚的篝火最让人安心了。")
			erin.bubble_timer = 2.2
		if barton != null:
			barton.force_show_bubble("干完活来旅馆茶座喝一杯，痛快！")
			barton.bubble_timer = 2.2
		if mira != null:
			mira.force_show_bubble("篝火炖锅已经咕嘟咕嘟响啦！")
			mira.bubble_timer = 2.2
		player.position = Vector3(66.5, WorldMath.get_walk_height(66.5, -42.8), -42.8)
		player.aim_dir = Vector3(0.45, 0.0, 0.89).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		_cam_zoom = 28.0
		_cam_focus = Vector3(72.0, town_y + 1.1, -42.0)
		_update_camera(1.0)
	elif _capture_step == 10:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("04_evening_1930_campfire_tea.png"))

		# === SHOT 5: Afternoon Purple-Roof Scholar Cottage & SW Welcome Archway ===
		GameState.time_hours = 15.0
		GameState.time_changed.emit()
		world_builder.snap_npcs_to_clock(19.5) # Keep Selena at Scholar Cottage to showcase her purple cottage!
		world_builder.update_day_night(15.0)
		_clear_all_npc_bubbles()
		var selena := world_builder.get_town_npc("selena")
		if selena != null:
			selena.force_show_bubble("安静的小屋最适合整理元素样本了。")
			selena.bubble_timer = 2.2
		player.position = Vector3(45.5, WorldMath.get_walk_height(45.5, -29.5), -29.5)
		player.aim_dir = Vector3(0.85, 0.0, 0.52).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		_cam_zoom = 27.0
		_cam_focus = Vector3(49.5, town_y + 1.1, -27.0)
		_update_camera(1.0)
	elif _capture_step == 12:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("05_scholar_cottage_south_gate.png"))

		# === SHOT 6: [M] Interactive World Map with 90x80m Pelican-Town, Blue Creek, 2 Bridges & All 6 Live Moving NPC Badges! ===
		GameState.time_hours = 19.5
		GameState.time_changed.emit()
		world_builder.snap_npcs_to_clock(19.5)
		panels.set_world_context(player.position, enemies, world_builder.town_npcs)
		panels.open_panel("map")
	elif _capture_step == 14:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("06_world_map_dynamic_npcs.png"))
		print("VISUAL_CAPTURE_COMPLETE")
		get_tree().quit(0)
