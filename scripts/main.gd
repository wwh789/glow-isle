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

	# Update GPU grass clipmap, grass parting, canopy occlusion fade, campfire flicker & day/night sky
	world_builder.update_world(dt, player.position, camera.global_position, _cam_focus)

	# Update 2D projected HUD & WorldOverlay
	var near_inter := world_builder.get_nearest_interactable(player.position, 3.6) if not blocked else {}
	world_overlay.update_overlay(dt, camera, enemies, drops, near_inter)
	hud.update_hud(dt, player.position, player.aim_dir, enemies)
	if panels.is_open():
		panels.set_world_context(player.position, enemies)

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


func _on_enemy_damaged(world_pos: Vector3, amount: int, is_crit: bool) -> void:
	var txt := "%d!" % amount if is_crit else "%d" % amount
	var col := Color("#ffe047") if is_crit else Color("#ffffff")
	world_overlay.spawn_floating_text(world_pos, txt, col, 21 if is_crit else 16, 0.85)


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
	return_target: Node3D = null
) -> WindArrow:
	var arrow := WindArrow.new()
	projectiles_container.add_child(arrow)
	arrow.setup(origin, dir, dmg, kb, spd, pierce, slow_sec, crit, col, vfx, Callable(self, "_get_enemies"), scl, proj_kind, return_target)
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
			player.position.y = WorldMath.get_height(player.position.x, player.position.z)
		GameState.toast_requested.emit("已读取本地存档", "欢迎回到伊尔薇亚！", Color(0.68, 0.94, 0.56))


func _on_new_game_requested() -> void:
	GameState.reset_new_game()
	var start_xz := WorldMath.START_POS
	player.position = Vector3(start_xz.x, WorldMath.get_height(start_xz.x, start_xz.y), start_xz.y)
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
		player.step_player(0.05, true)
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

	# 4. Verify all 12 system & town modal panels open and render cleanly
	for pid in ["inventory", "character", "map", "quests", "talents", "settings", "board", "shop", "mayor", "inn", "campfire", "sign"]:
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

	# 6. Verify 3 detailed town NPC rigs + Save & Load JSON
	assert(world_builder.town_npc_rigs.size() == 3, "Expected 3 detailed town NPC rigs")
	assert(GameState.save_game(player.position), "Save JSON failed")
	assert(GameState.load_game(), "Load JSON failed")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.SAVE_PATH))

	# 7. Launch 3 physics-raycast arrows straight into Boulder (stone), Hedge (foliage), and Tree (wood)!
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


func _step_visual_capture() -> void:
	_capture_step += 1
	if _capture_step == 2:
		hud._toast_card.visible = false
		hud._toast_active_timer = 0.0
		hud._toast_queue.clear()
		GameState.time_hours = 15.5
		GameState.time_changed.emit()
		# Shot 1: Arrows realistically embedded in BOTH roadside boulder (stone) and shade tree (wood)!
		player.capture_freeze = true
		GameState.set_active_slot(2)
		var hp := Vector2(-8.6, 19.6)
		player.position = Vector3(hp.x, WorldMath.get_height(hp.x, hp.y), hp.y)
		player.aim_dir = Vector3(0.32, 0.0, -0.95).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		_cam_zoom = 12.2
		_cam_focus = Vector3(-9.6, WorldMath.get_height(-9.6, 17.5) + 0.9, 17.5)
		_update_camera(1.0)
		# Fire 2 arrows into boulder (-7.5, 16.5) and 2 arrows into shade tree (-12.2, 17.8) from south side
		var d_rock := Vector3(-7.5 - hp.x, 0.0, 16.5 - hp.y).normalized()
		var d_rock2 := Vector3(-7.3 - (hp.x + 0.8), 0.0, 16.5 - (hp.y - 0.1)).normalized()
		var d_tree := Vector3(-12.2 - hp.x, 0.0, 17.8 - hp.y).normalized()
		var d_tree2 := Vector3(-12.2 - (hp.x - 0.3), 0.0, 17.9 - (hp.y + 0.5)).normalized()
		_capture_arrows.clear()
		_capture_arrows.append(_spawn_wind_arrow(Vector3(hp.x, WorldMath.get_height(hp.x, hp.y) + 0.68, hp.y), d_rock, 16.0, 5.0, 28.0, 1, 0.0, false, Color("#d8ff6e"), 1.0))
		_capture_arrows.append(_spawn_wind_arrow(Vector3(hp.x + 0.8, WorldMath.get_height(hp.x + 0.8, hp.y - 0.1) + 0.68, hp.y - 0.1), d_rock2, 16.0, 5.0, 28.0, 1, 0.0, false, Color("#ffe866"), 1.2))
		_capture_arrows.append(_spawn_wind_arrow(Vector3(hp.x, WorldMath.get_height(hp.x, hp.y) + 0.68, hp.y), d_tree, 16.0, 5.0, 28.0, 1, 0.0, false, Color("#d8ff6e"), 1.0))
		_capture_arrows.append(_spawn_wind_arrow(Vector3(hp.x - 0.3, WorldMath.get_height(hp.x - 0.3, hp.y + 0.5) + 0.68, hp.y + 0.5), d_tree2, 16.0, 5.0, 28.0, 1, 0.0, false, Color("#b8ff66"), 1.15))
	elif _capture_step == 14:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("01_arrow_stuck_obstacles.png"))
		# Shot 2: Expanded 6-Branch Weapon Talent Tree Modal with filter toolbar & Reset button!
		GameState.talent_points = 12
		GameState.unlock_talent("whirlwind_slash")
		GameState.unlock_talent("multishot")
		GameState.talent_points = 3
		panels.open_panel("talents")
	elif _capture_step == 18:
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("02_talent_tree_all_weapons.png"))
		# Unlock remaining weapon skills for live action captures!
		panels.close_panel()
		GameState.talent_points = 15
		for tid in ["keen_edge", "sword_wave", "swift_wind", "piercing_sun", "timber_cleave", "lumberjack_vigor", "throwing_axe", "earth_shatter", "ore_prospector", "meteor_strike"]:
			GameState.unlock_talent(tid)
		hud._toast_card.visible = false
		hud._toast_active_timer = 0.0
		hud._toast_queue.clear()
		player.capture_freeze = true
		var st := WorldMath.START_POS + Vector2(-1.2, 1.5)
		player.position = Vector3(st.x, WorldMath.get_height(st.x, st.y), st.y)
		player.aim_dir = Vector3(0.75, 0.0, 0.66).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		_cam_zoom = 11.8
		_cam_focus = player.position + Vector3(0.3, 0.85, 0.2)
		_update_camera(1.0)
		# Shot 3: Sword Q — Whirlwind Slash + cyan shockwave ring + HUD Q 旋风 / R 剑气
		GameState.set_active_slot(1)
		GameState.mp = float(GameState.get_max_mp())
		GameState.skill_cooldowns["Q"] = 0.0
		player._cast_skill_q()
		player._action_time = 0.14
		player._animate_limbs(1.0, false, false)
	elif _capture_step == 19:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("03_sword_whirlwind.png"))
		# Shot 4: Axe R — Spinning Boomerang Throwing Axe mid-flight + HUD Q 重劈 / R 飞斧
		for c in projectiles_container.get_children():
			c.queue_free()
		GameState.set_active_slot(3)
		GameState.mp = float(GameState.get_max_mp())
		GameState.skill_cooldowns["R"] = 0.0
		player.aim_dir = Vector3(0.82, 0.0, 0.57).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		player._action_kind = "axe_chop"
		player._action_dur = 0.36
		player._action_time = 0.16
		player._animate_limbs(1.0, false, false)
		var axe_p := _spawn_wind_arrow(player.position + Vector3(0.0, 0.72, 0.0), player.aim_dir, 24.0, 8.5, 22.0, 12, 1.5, false, Color("#ffaa4c"), 1.22, "boomerang_axe", player)
		axe_p.position = player.position + player.aim_dir * 2.55 + Vector3(0.0, 0.78, 0.0)
		axe_p.set_physics_process(false)
		GameState.consume_skill("R", 20.0, 9.0)
		_cam_focus = player.position + player.aim_dir * 1.4 + Vector3(0.0, 0.85, 0.0)
		_update_camera(1.0)
	elif _capture_step == 20:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("04_axe_boomerang.png"))
		# Shot 5: Pickaxe Q — Earth Shatter Shockwave Slam + HUD Q 震地 / R 崩山
		for c in projectiles_container.get_children():
			c.queue_free()
		GameState.set_active_slot(4)
		GameState.mp = float(GameState.get_max_mp())
		GameState.skill_cooldowns["Q"] = 0.0
		player.aim_dir = Vector3(0.65, 0.0, 0.76).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		player._cast_skill_q()
		player._action_time = 0.22
		player._animate_limbs(1.0, false, false)
		_cam_focus = player.position + Vector3(0.2, 0.85, 0.2)
		_update_camera(1.0)
	elif _capture_step == 21:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("05_pickaxe_shatter.png"))
		print("VISUAL_CAPTURE_COMPLETE")
		get_tree().quit(0)
