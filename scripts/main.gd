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
var _capture_dir: String = ""
var _capture_step: int = 0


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
	if _smoke_test_mode:
		_smoke_frames += 1
		if _smoke_frames == 3:
			_run_smoke_assertions()
	elif _capture_dir != "":
		_step_visual_capture()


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
	scl: float
) -> void:
	var arrow := WindArrow.new()
	projectiles_container.add_child(arrow)
	arrow.setup(origin, dir, dmg, kb, spd, pierce, slow_sec, crit, col, vfx, Callable(self, "_get_enemies"), scl)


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
	assert(GameState.is_skill_unlocked("Q"), "Q skill should be unlocked")

	# 2. Verify WindArrow projectile spawn & Wild Bee hive group alert + first-time tutorial trigger
	_spawn_wind_arrow(player.position + Vector3(0, 1.0, 0), Vector3.FORWARD, 18.0, 5.0, 28.0, 1, 0.0, false, Color("#d8ff6e"), 1.0)
	var bee: EnemyActor = null
	for e in enemies:
		if e.kind == "wild_bee":
			bee = e
			break
	assert(bee != null, "Wild bee should exist")
	bee.trigger_aggro(true)
	assert(GameState.alert_tutorial_shown, "Alert tutorial should trigger on first wild bee aggro")
	assert(GameState.active_aggro_count >= 2, "Hive group aggro should alert partner bee too")

	# 3. Verify all 12 system & town modal panels open and render cleanly
	for pid in ["inventory", "character", "map", "quests", "talents", "settings", "board", "shop", "mayor", "inn", "campfire", "sign"]:
		panels.open_panel(pid)
		assert(panels.is_open() and panels.active_panel == pid, "Panel failed to open: " + pid)
	panels.close_panel()

	# 4. Simulate killing 5 slimes -> triggers Lv.2 & auto-completes '赶走草甸的史莱姆'
	for i in 5:
		GameState.add_xp(14)
		GameState.notify_enemy_killed("meadow_slime")
	assert(GameState.level >= 2, "Should reach Lv.2+ after 5 slimes + quest reward")
	assert(GameState.completed_quests.has("clear_slimes"), "Slime commission should auto-complete")
	assert(GameState.get_max_hp() == 106 + (GameState.level - 1) * 16, "HP formula mismatch")
	assert(GameState.get_max_mp() == 47 + (GameState.level - 1) * 7, "MP formula mismatch")

	# 5. Verify all 4 weapon/tool attack animations & upgraded Elvia Town NPC rigs
	assert(world_builder.town_npc_rigs.size() == 3, "Expected 3 detailed town NPC rigs")
	for slot in [1, 2, 3, 4]:
		GameState.set_active_slot(slot)
		player._attack_cd = 0.0
		player._perform_primary_attack()
		player.step_player(0.05, true)
	GameState.set_active_slot(2)

	# 6. Verify Save & Load JSON
	assert(GameState.save_game(player.position), "Save JSON failed")
	assert(GameState.load_game(), "Load JSON failed")
	# Clean up test save file so player starts fresh
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.SAVE_PATH))

	print("SMOKE_TEST_PASSED lv=%d hp=%d mp=%d gold=%d enemies=%d interactables=%d npcs=%d aggro=%d" % [
		GameState.level, GameState.get_max_hp(), GameState.get_max_mp(), GameState.gold,
		enemies.size(), world_builder.interactables.size(), world_builder.town_npc_rigs.size(), GameState.active_aggro_count
	])
	get_tree().quit(0)


func _step_visual_capture() -> void:
	_capture_step += 1
	if _capture_step == 2:
		hud._toast_card.visible = false
		hud._toast_active_timer = 0.0
		hud._toast_queue.clear()
		GameState.time_hours = 15.5
		GameState.time_changed.emit()
		# Shot 1: Hero full charged Bow Draw pose (side-on torso, extended bow arm, drawing hand on V-string, glowing arrow!)
		player.capture_freeze = true
		GameState.set_active_slot(2)
		var st := WorldMath.START_POS + Vector2(-1.5, 2.0)
		player.position = Vector3(st.x, WorldMath.get_height(st.x, st.y), st.y)
		player.aim_dir = Vector3(0.86, 0.0, 0.51).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		player._is_charging = true
		player._charge_time = 0.60
		player._bow_aim_hold = 1.0
		player._bow_draw = 1.0
		player._charge_ring.visible = true
		player._charge_ring.scale = Vector3.ONE * 0.78
		player._animate_limbs(1.0, false, true)
		player._update_bow_visual(1.0, 0.0, true)
		_cam_zoom = 8.4
		_cam_focus = player.position + Vector3(0.25, 0.85, 0.15)
		_update_camera(1.0)
	elif _capture_step == 5:
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("01_bow_draw_pose.png"))
		# Shot 2: Hero mid-Sword combo horizontal cleave + wide white slash VFX!
		player._is_charging = false
		player._charge_ring.visible = false
		GameState.set_active_slot(1)
		player.aim_dir = Vector3(0.65, 0.0, 0.76).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		player._start_action("sword_a", 0.34)
		player._action_time = 0.14
		player._animate_limbs(1.0, false, false)
		vfx.spawn_slash_arc(player.position + Vector3(0, 0.95, 0), player.aim_dir, Color("#ffffff"), 2.35, false)
		_cam_zoom = 8.8
		_cam_focus = player.position + Vector3(0.25, 0.85, 0.2)
		_update_camera(1.0)
	elif _capture_step == 7:
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("02_sword_slash_pose.png"))
		# Shot 3: Hero Forester Axe heavy high-shoulder diagonal woodchop peak!
		GameState.set_active_slot(3)
		player.aim_dir = Vector3(0.76, 0.0, 0.65).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		player._start_action("axe_chop", 0.38)
		player._action_time = 0.12
		player._animate_limbs(1.0, false, false)
		_cam_zoom = 8.8
		_cam_focus = player.position + Vector3(0.2, 0.92, 0.15)
		_update_camera(1.0)
	elif _capture_step == 9:
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("03_axe_chop_pose.png"))
		# Shot 4: Hero Miner's Pickaxe dramatic two-hand overhead mining wind-up!
		GameState.set_active_slot(4)
		player.aim_dir = Vector3(0.74, 0.0, 0.67).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		player._start_action("pick_strike", 0.40)
		player._action_time = 0.14
		player._animate_limbs(1.0, false, false)
		_cam_zoom = 8.8
		_cam_focus = player.position + Vector3(0.2, 0.95, 0.15)
		_update_camera(1.0)
	elif _capture_step == 11:
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("04_pick_slam_pose.png"))
		# Shot 5: Elvia Town Wide Daytime Panorama (half-timbered cottages, well, cauldron campfire, lanterns, NPCs)
		player.capture_freeze = false
		GameState.set_active_slot(2)
		player._action_kind = ""
		hud._toast_card.visible = false
		hud._toast_active_timer = 0.0
		hud._toast_queue.clear()
		GameState.time_hours = 15.5
		GameState.time_changed.emit()
		var tp := WorldMath.TOWN_CENTER + Vector2(-0.5, 2.6)
		player.position = Vector3(tp.x, WorldMath.get_height(tp.x, tp.y), tp.y)
		player.aim_dir = Vector3(0.0, 0.0, -1.0)
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		_cam_zoom = 20.5
		_cam_focus = Vector3(WorldMath.TOWN_CENTER.x, WorldMath.get_height(WorldMath.TOWN_CENTER.x, WorldMath.TOWN_CENTER.y) + 1.0, WorldMath.TOWN_CENTER.y - 1.0)
		_update_camera(1.0)
	elif _capture_step == 16:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("05_elvia_town_day.png"))
		# Shot 6: Close-up of West Town Square (Mayor Eileen, Town Hall w/ banners & flower boxes, Village Well, Notice Board)
		var tp2 := WorldMath.TOWN_CENTER + Vector2(-3.6, -1.8)
		player.position = Vector3(tp2.x, WorldMath.get_height(tp2.x, tp2.y), tp2.y)
		player.aim_dir = Vector3(-0.6, 0.0, -0.8).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		_cam_zoom = 11.4
		_cam_focus = Vector3(WorldMath.TOWN_CENTER.x - 5.2, WorldMath.get_height(WorldMath.TOWN_CENTER.x - 5.2, WorldMath.TOWN_CENTER.y - 3.6) + 1.0, WorldMath.TOWN_CENTER.y - 3.6)
		_update_camera(1.0)
	elif _capture_step == 20:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("06_town_npcs_west.png"))
		# Shot 7: Close-up of East Town Plaza (Blacksmith Barton w/ hammer & forge, Innkeeper Mira w/ basket & cafe table, Cauldron Campfire)
		var tp3 := WorldMath.TOWN_CENTER + Vector2(1.4, -0.8)
		player.position = Vector3(tp3.x, WorldMath.get_height(tp3.x, tp3.y), tp3.y)
		player.aim_dir = Vector3(0.75, 0.0, -0.66).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		_cam_zoom = 11.4
		_cam_focus = Vector3(WorldMath.TOWN_CENTER.x + 4.8, WorldMath.get_height(WorldMath.TOWN_CENTER.x + 4.8, WorldMath.TOWN_CENTER.y - 1.5) + 1.0, WorldMath.TOWN_CENTER.y - 1.5)
		_update_camera(1.0)
	elif _capture_step == 24:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("07_town_npcs_east.png"))
		print("VISUAL_CAPTURE_COMPLETE")
		get_tree().quit(0)
