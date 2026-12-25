extends Node3D

## Main root coordinator for Elvia Pastoral 2.5D/3D ARPG (Godot 4 · Option B).
## Connects the 120m Ghibli World, 46° narrow-FOV spring-follow Camera with aim look-ahead,
## 3D Ranger Hero, Slimes / Wild Bees / Elite Hornet Queen, Loot Drops, HUD, and Town Modals.

var world_builder: WorldBuilder
var vfx: VfxSpawner
var player: PlayerController
var pet_companion: PetCompanion
var camera: Camera3D

var enemies_container: Node3D
var projectiles_container: Node3D
var drops_container: Node3D
var enemies: Array[EnemyActor] = []
var drops: Array[LootDrop] = []

var ui_layer: CanvasLayer
var world_overlay: WorldOverlay
var hud: HudController
var title_screen: TitleScreen
var panels: ModalPanels

var _cam_focus: Vector3 = Vector3.ZERO
var _cam_zoom: float = 18.5
var _town_entered_once: bool = false
var _title_active: bool = false
var _title_cam_time: float = 0.0
var _suppress_autosave: bool = false
var _smoke_test_mode: bool = false
var _smoke_frames: int = 0
var _smoke_assertions_done: bool = false
var _smoke_phys_ticks: int = 0
var _smoke_arrows: Array[Dictionary] = []
var _bridge_test_min_y: float = 99.0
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
	world_builder.apply_graphics_settings(GameState.graphics_grass_density, GameState.graphics_shadows_enabled)
	if not GameState.graphics_settings_changed.is_connected(world_builder.apply_graphics_settings):
		GameState.graphics_settings_changed.connect(world_builder.apply_graphics_settings)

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

	# 3b. 3D Wind-Bell Fox Cub Companion (starts wild beside Central Mossy Well!)
	pet_companion = PetCompanion.new()
	add_child(pet_companion)
	pet_companion.setup(Callable(self, "_on_pet_fetched_loot"))
	world_builder.register_well_fox_interactable(pet_companion)
	if not GameState.pet_changed.is_connected(_on_pet_state_changed):
		GameState.pet_changed.connect(_on_pet_state_changed)
	if not GameState.pet_adopted.is_connected(_on_pet_adopted):
		GameState.pet_adopted.connect(_on_pet_adopted)
	if not GameState.crop_harvested.is_connected(_on_crop_harvested):
		GameState.crop_harvested.connect(_on_crop_harvested)
	if not GameState.loved_gift_given.is_connected(_on_loved_gift_given):
		GameState.loved_gift_given.connect(_on_loved_gift_given)
	if not GameState.autosave_requested.is_connected(_on_autosave_requested):
		GameState.autosave_requested.connect(_on_autosave_requested)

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

	# 6. Build Full 2D UI Layer (WorldOverlay -> HUD -> TitleScreen -> Modals so Settings sits on top)
	ui_layer = CanvasLayer.new()
	ui_layer.name = "UILayer"
	add_child(ui_layer)

	world_overlay = WorldOverlay.new()
	ui_layer.add_child(world_overlay)

	hud = HudController.new()
	hud.panel_requested.connect(_on_panel_requested)
	ui_layer.add_child(hud)

	title_screen = TitleScreen.new()
	title_screen.continue_requested.connect(_on_title_continue)
	title_screen.new_game_requested.connect(_on_title_new_game)
	title_screen.settings_requested.connect(_on_title_settings)
	ui_layer.add_child(title_screen)

	panels = ModalPanels.new()
	panels.save_game_requested.connect(_on_save_requested)
	panels.load_game_requested.connect(_on_load_requested)
	panels.new_game_requested.connect(_on_new_game_requested)
	panels.pet_interacted.connect(_on_pet_interacted)
	panels.closed.connect(_on_panel_closed)
	ui_layer.add_child(panels)

	# Startup mode: Title Screen in normal play; direct entry in automated smoke/capture modes
	if not _smoke_test_mode and _capture_dir == "":
		_title_active = true
		title_screen.visible = true
		title_screen.refresh_state()
		hud.visible = false
		world_overlay.visible = false
		GameState.time_paused = true
	else:
		_title_active = false
		title_screen.visible = false
		hud.visible = true
		world_overlay.visible = true
		if _capture_dir != "":
			_suppress_autosave = true


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			player.set_world_attack_held(false)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			player.set_world_charge_held(false)


func _can_accept_world_mouse(screen_pos: Vector2) -> bool:
	if _title_active or panels.is_open():
		return false
	if hud.is_point_over_hud(screen_pos):
		return false
	if get_viewport().gui_get_hovered_control() != null:
		return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if _title_active:
		if event.is_action_pressed("ui_pause") and panels.is_open():
			panels.close_panel()
			AudioSynth.play_ui_click()
		return

	if event is InputEventMouseButton and event.pressed:
		if _can_accept_world_mouse(event.position):
			if event.button_index == MOUSE_BUTTON_LEFT:
				player.set_world_attack_held(true)
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				player.trigger_world_charge_press()
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_cam_zoom = maxf(13.5, _cam_zoom - 1.2)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_cam_zoom = minf(25.0, _cam_zoom + 1.2)

	if event.is_action_pressed("ui_pause"):
		player.cancel_combat_inputs()
		if panels.is_open():
			panels.close_panel()
		else:
			panels.open_panel("settings")
		AudioSynth.play_ui_click()
	elif event.is_action_pressed("ui_inventory"):
		player.cancel_combat_inputs(); panels.toggle_panel("inventory"); AudioSynth.play_ui_click()
	elif event.is_action_pressed("ui_character"):
		player.cancel_combat_inputs(); panels.toggle_panel("character"); AudioSynth.play_ui_click()
	elif event.is_action_pressed("ui_map"):
		player.cancel_combat_inputs(); panels.toggle_panel("map"); AudioSynth.play_ui_click()
	elif event.is_action_pressed("ui_quests"):
		player.cancel_combat_inputs(); panels.toggle_panel("quests"); AudioSynth.play_ui_click()
	elif event.is_action_pressed("ui_talents"):
		player.cancel_combat_inputs(); panels.toggle_panel("talents"); AudioSynth.play_ui_click()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	if _title_active:
		GameState.time_paused = true
		_title_cam_time += dt
		var sway_x := sin(_title_cam_time * 0.22) * 3.5
		var sway_z := cos(_title_cam_time * 0.16) * 2.2
		_cam_focus = Vector3(26.0 + sway_x, WorldMath.TOWN_PLATEAU_Y + 0.8, -32.0 + sway_z)
		var elev_rad := deg_to_rad(36.0)
		var title_dist := 24.0
		camera.position = _cam_focus + Vector3(0.0, sin(elev_rad) * title_dist, cos(elev_rad) * title_dist)
		camera.look_at(_cam_focus, Vector3.UP)
		world_builder.update_world(dt, player.position, camera.global_position, _cam_focus, true)
		return

	var blocked := panels.is_open()
	GameState.time_paused = blocked

	if not blocked:
		player.update_aim(camera, get_viewport().get_mouse_position())
	player.step_player(dt, blocked)

	# Check reaching Elvia Town along the country road
	if not _town_entered_once and WorldMath.is_in_town(player.position.x, player.position.z):
		_town_entered_once = true
		GameState.notify_town_visited()

	# Update enemies
	for e in enemies:
		if is_instance_valid(e):
			e.update_enemy(dt, player.position, player.jump_height)

	# Update 3D Wind-Bell Fox companion (wild at well / following across bridges / fetching drops!)
	if pet_companion != null and is_instance_valid(pet_companion):
		pet_companion.step_pet(dt, player.position, player.aim_dir, drops, blocked)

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
		# Also drive Hero diagonally (W+D) across BOTH South & North Arch Bridges with real physics!
		if _smoke_phys_ticks == 1:
			var sb: Dictionary = WorldMath.BRIDGES[0]
			var s_start := WorldMath.bridge_local_to_world(sb, 0.0, float(sb["length"]) * 0.5 - 0.5)
			player.position = Vector3(s_start.x, WorldMath.get_walk_height(s_start.x, s_start.y), s_start.y)
			_bridge_test_min_y = player.position.y
		elif _smoke_phys_ticks == 13:
			var nb: Dictionary = WorldMath.BRIDGES[1]
			var n_start := WorldMath.bridge_local_to_world(nb, 0.0, float(nb["length"]) * 0.5 - 0.5)
			player.position = Vector3(n_start.x, WorldMath.get_walk_height(n_start.x, n_start.y), n_start.y)
		if _smoke_phys_ticks <= 24:
			var diag_dir := Vector3(1.0, 0.0, -1.0).normalized()
			player.velocity = diag_dir * 6.5
			player.move_and_slide()
			player.position.y = WorldMath.get_walk_height(player.position.x, player.position.z)
			_bridge_test_min_y = minf(_bridge_test_min_y, player.position.y)

		if _smoke_phys_ticks >= 25:
			assert(_bridge_test_min_y >= 0.35, "Hero fell toward creek during W+D diagonal bridge walk: min_y=%.2f" % _bridge_test_min_y)
			print("BRIDGE_GUARDRAILS_VERIFIED min_y=%.2f" % _bridge_test_min_y)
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
			if FileAccess.file_exists(GameState.SAVE_PATH):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.SAVE_PATH))
			if FileAccess.file_exists(GameState.SETTINGS_PATH):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.SETTINGS_PATH))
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
	player.cancel_combat_inputs()
	var near := world_builder.get_nearest_interactable(player.position, 3.8)
	if near.is_empty():
		return
	if String(near.get("kind", "")) == "well_berries":
		if GameState.pick_well_berries():
			var bpos: Vector3 = near.get("pos", player.position)
			vfx.spawn_burst(bpos + Vector3(0.0, 0.55, 0.0), Color("#ff88a8"), 12, 2.8, 2.2, 0.85)
			world_overlay.spawn_floating_text(bpos + Vector3(0.0, 1.3, 0.0), "采摘 林间甜莓 ×2", Color("#ffadc4"), 16, 1.25)
			world_builder.update_world(0.01, player.position, camera.global_position, _cam_focus, false)
		return
	AudioSynth.play_ui_click()
	panels.open_panel(String(near["kind"]))


func _on_panel_requested(panel_id: String) -> void:
	player.cancel_combat_inputs()
	panels.toggle_panel(panel_id)


func _on_panel_closed() -> void:
	player.cancel_combat_inputs()


func _on_title_continue() -> void:
	_on_load_requested()
	_title_active = false
	title_screen.visible = false
	hud.visible = true
	world_overlay.visible = true
	player.cancel_combat_inputs()
	_town_entered_once = GameState.has_flag("town_visited") or WorldMath.is_in_town(player.position.x, player.position.z)
	_cam_focus = player.position + Vector3(0.0, 1.0, 0.0)
	_update_camera(1.0)


func _on_title_new_game() -> void:
	_on_new_game_requested()
	_title_active = false
	title_screen.visible = false
	hud.visible = true
	world_overlay.visible = true
	player.cancel_combat_inputs()
	_cam_focus = player.position + Vector3(0.0, 1.0, 0.0)
	_update_camera(1.0)
	GameState.toast_requested.emit(
		"欢迎来到伊尔薇亚暖阳草甸",
		"沿乡间土路向东北进镇见艾琳，开启温暖小镇生活",
		Color(0.76, 0.94, 0.45)
	)


func _on_title_settings() -> void:
	panels.open_panel("settings")


func _on_save_requested() -> void:
	if GameState.save_game(player.position):
		hud.show_autosave_badge()
		GameState.toast_requested.emit("旅行进度已保存", "已写入本地存档文件", Color(0.68, 0.94, 0.56))


func _on_autosave_requested(_reason: String) -> void:
	if _suppress_autosave:
		return
	if GameState.save_game(player.position):
		hud.show_autosave_badge()


func _on_pet_adopted(_pet_id: String) -> void:
	if panels.is_open() and panels.active_panel == "well_fox":
		panels.close_panel()
	if pet_companion != null and is_instance_valid(pet_companion):
		pet_companion.sync_with_game_state(player.position, false)
		pet_companion.trigger_happy_reaction(true)
		vfx.spawn_wind_bell_celebration(pet_companion.global_position)
		world_overlay.spawn_floating_text(
			pet_companion.global_position + Vector3(0.0, 1.8, 0.0),
			"风铃叮当，小狐狸决定跟你回家了！",
			Color("#7bf5e2"),
			17,
			1.6
		)


func _on_crop_harvested(plot_indices: Array, crop_counts: Dictionary) -> void:
	var has_melon := crop_counts.has("jade_melon")
	var first_pos := Vector3(WorldMath.FARM_GARDEN_CENTER.x, WorldMath.TOWN_PLATEAU_Y + 0.65, WorldMath.FARM_GARDEN_CENTER.y)
	for i in plot_indices.size():
		var ppos := world_builder.get_farm_plot_world_pos(int(plot_indices[i]))
		if i == 0:
			first_pos = ppos
		vfx.spawn_petal_harvest(ppos, has_melon and not crop_counts.has("berry"))
	var parts: Array[String] = []
	for cid_v in crop_counts.keys():
		var cid := String(cid_v)
		var cname := String(GameState.ITEM_DB.get(cid, {"name": cid}).get("name", cid))
		parts.append("%s ×%d" % [cname, int(crop_counts[cid])])
	var label := "晨露果香！收获 " + "、".join(parts) if not parts.is_empty() else "晨露果香！丰收啦"
	world_overlay.spawn_floating_text(first_pos + Vector3(0.0, 1.3, 0.0), label, Color("#d8ff8a"), 16, 1.5)


func _on_loved_gift_given(npc_id: String, _item_id: String, reaction_line: String) -> void:
	var npc := world_builder.get_town_npc(npc_id)
	var anchor := npc.global_position if npc != null else player.position
	vfx.spawn_heart_bloom(anchor)
	if npc != null and npc.has_method("force_show_bubble"):
		npc.force_show_bubble(reaction_line)
	world_overlay.spawn_floating_text(anchor + Vector3(0.0, 2.2, 0.0), "★ 最爱礼物！好感 +20", Color("#ff9eb5"), 17, 1.5)


func _on_pet_fetched_loot(item_id: String, count: int, world_pos: Vector3) -> void:
	var info: Dictionary = GameState.ITEM_DB.get(item_id, {"name": item_id})
	world_overlay.spawn_floating_text(world_pos, "风铃狐叼回 %s ×%d" % [String(info.get("name", item_id)), count], Color("#6ff5df"), 15, 1.15)


func _on_pet_state_changed() -> void:
	if pet_companion != null and is_instance_valid(pet_companion):
		pet_companion.sync_with_game_state(player.position, false)


func _on_pet_interacted() -> void:
	if pet_companion != null and is_instance_valid(pet_companion):
		pet_companion.sync_with_game_state(player.position, false)
		pet_companion.trigger_happy_reaction()


func _on_load_requested() -> void:
	if GameState.load_game():
		if GameState.has_saved_pos:
			player.position = GameState.player_saved_pos
			player.position.y = WorldMath.get_walk_height(player.position.x, player.position.z)
		_town_entered_once = GameState.has_flag("town_visited") or WorldMath.is_in_town(player.position.x, player.position.z)
		world_builder.snap_npcs_to_clock(GameState.time_hours)
		world_builder.sync_farm_visuals()
		if pet_companion != null and is_instance_valid(pet_companion):
			pet_companion.sync_with_game_state(player.position, true)
		GameState.toast_requested.emit("已读取本地存档", "欢迎回到伊尔薇亚！", Color(0.68, 0.94, 0.56))


func _on_new_game_requested() -> void:
	GameState.reset_new_game()
	var start_xz := WorldMath.START_POS
	player.position = Vector3(start_xz.x, WorldMath.get_walk_height(start_xz.x, start_xz.y), start_xz.y)
	world_builder.snap_npcs_to_clock(GameState.time_hours)
	world_builder.sync_farm_visuals()
	if pet_companion != null and is_instance_valid(pet_companion):
		pet_companion.sync_with_game_state(player.position, true)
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

	# 4. Verify all 17 system, town, farm, well-fox & story NPC modal panels open and render cleanly
	for pid in ["inventory", "character", "map", "quests", "talents", "settings", "board", "shop", "mayor", "inn", "lilian", "selena", "freya", "farm", "well_fox", "campfire", "sign"]:
		panels.open_panel(pid)
		assert(panels.is_open() and panels.active_panel == pid, "Panel failed to open: " + pid)
	panels.close_panel()

	# 5. clear_slimes is optional in v0.6.1 (not auto-accepted at New Game); step 4 opening 'mayor' already completed visit_town!
	assert(not GameState.active_quests.has("clear_slimes"), "clear_slimes must NOT be auto-accepted at New Game in v0.6.1")
	assert(GameState.completed_quests.has("visit_town"), "Opening mayor modal in step 4 should have completed visit_town")
	assert(GameState.accept_quest("clear_slimes", true), "Should accept optional clear_slimes commission")
	for i in 5:
		GameState.add_xp(14)
		GameState.notify_enemy_killed("meadow_slime")
	assert(GameState.level >= 2, "Should reach Lv.2+ after 5 slimes + quest reward")
	assert(GameState.completed_quests.has("clear_slimes"), "Slime commission should auto-complete")
	assert(GameState.get_max_hp() == 106 + (GameState.level - 1) * 16, "HP formula mismatch")
	assert(GameState.get_max_mp() == 47 + (GameState.level - 1) * 7, "MP formula mismatch")

	# 6. Verify v0.6.1 ContentLoader JSON databases, 5-element multipliers, and elemental combat settlement!
	assert(GameState.config_loaded, "res://data/elvia_ch1_ch2_config.json failed to load")
	assert(GameState.ITEM_DB.size() == 20, "Expected 20 merged items (7 base + 13 new), got %d" % GameState.ITEM_DB.size())
	assert(GameState.QUEST_TEMPLATES.size() == 15, "Expected 15 merged quests (5 base + 10 config), got %d" % GameState.QUEST_TEMPLATES.size())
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

	# 7. Verify Ch1 Story Trigger Chain: clear_woodland_boss -> ch1_crystal_mystery -> Selena turn-in -> ch1_highland_scout!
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
	assert(GameState.available_quests.has("ch1_highland_scout"), "ch1_highland_scout should unlock after ch1_crystal_mystery")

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

	# Restore legacy save state time (10.5) cleanly before MVP2 & final arrow test
	GameState.time_hours = 10.5
	world_builder.snap_npcs_to_clock(10.5)
	print("PELICAN_TOWN_NAV_VERIFIED nav_polys=%d bridges=%d selena_bridge_y=%.2f lilian_bridge_y=%.2f schedule_3slots=ok bubbles=ok dynamic_map=ok" % [
		world_builder.town_nav_poly_count, WorldMath.BRIDGES.size(), selena_peak_y, lilian_peak_y
	])

	# 9b. Verify Stage-2 MVP: 6-Plot Farming + Well Fox (anti-double-consume & fetch) + 6-NPC Social/Gift/Key-Item Block + Save Compat!
	_run_mvp2_smoke_assertions()
	_run_v061_smoke_assertions()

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


func _run_mvp2_smoke_assertions() -> void:
	# === A. Farming MVP: 1 Trial Plot -> ch1_mill_reopen unlocks 6 plots, Seed Shop, Pie Baking, Unified Day Rollover ===
	GameState.reset_new_game()
	world_builder.sync_farm_visuals()
	assert(GameState.get_unlocked_farm_plot_count() == 1, "Only Plot 1 should be unlocked at start")
	var garden_near := world_builder.get_nearest_interactable(Vector3(WorldMath.FARM_GARDEN_CENTER.x + 1.0, WorldMath.TOWN_PLATEAU_Y, WorldMath.FARM_GARDEN_CENTER.y), 3.6)
	assert(String(garden_near.get("kind", "")) == "farm", "SunnyFarmGarden must be registered as interactive 'farm'")
	var pstates: Array = world_builder.farm_garden_rig.get("plot_states", [])
	assert(pstates.size() == 6 and String(pstates[0]) == "empty" and String(pstates[1]) == "locked", "Initial 3D farm states mismatch: %s" % str(pstates))

	# Lilian Seed Shop: sweet_berry_seed (5g) & jade_melon_seed (14g)
	GameState.add_gold(100)
	var gold_before := GameState.gold
	assert(GameState.buy_lilian_seed("sweet_berry_seed", 3), "Failed to buy sweet_berry_seed")
	assert(GameState.buy_lilian_seed("jade_melon_seed", 2), "Failed to buy jade_melon_seed")
	assert(GameState.gold == gold_before - 15 - 28, "Seed shop gold deduction mismatch")
	assert(not GameState.plant_farm_plot(1, "sweet_berry_seed"), "Locked plot 2 must reject planting before ch1_mill_reopen")

	# Plant & water sweet_berry_seed in Plot 1 -> natural midnight rollover matures in 1 day (3~4 berries)!
	assert(GameState.plant_farm_plot(0, "sweet_berry_seed"), "Should plant sweet_berry_seed in Plot 1")
	assert(GameState.water_farm_plot(0), "Should water Plot 1")
	assert(String(world_builder.farm_garden_rig["plot_states"][0]) == "wet_soil", "Plot 1 3D state should be wet_soil")

	var day_start := GameState.day
	GameState.time_paused = false
	GameState.time_hours = 23.995
	GameState._process(0.5)
	assert(GameState.day == day_start + 1, "Natural 24:00 rollover should increment day")
	assert(int(GameState.farm_plots[0]["days_grown"]) == 1 and not bool(GameState.farm_plots[0]["watered_today"]), "Natural rollover should advance watered crop & clear watered_today")
	assert(bool(GameState.farm_plots[0]["ready"]), "Sweet berry should mature in 1 watered day in v0.6.1")
	assert(String(world_builder.farm_garden_rig["plot_states"][0]) == "mature_berry", "Plot 1 3D state should be mature_berry after Day 1")

	var hres := GameState.harvest_farm_plot(0)
	assert(bool(hres["ok"]) and String(hres["crop_id"]) == "berry" and int(hres["count"]) >= 3 and int(hres["count"]) <= 4, "Sweet berry harvest yield should be 3..4")
	assert(String(world_builder.farm_garden_rig["plot_states"][0]) == "empty", "Plot 1 should return to empty after harvest")

	# Plant & water jade_melon_seed -> campfire rest rollover advances to sprout_melon (unified rollover)
	assert(GameState.plant_farm_plot(0, "jade_melon_seed"), "Should plant jade_melon_seed in Plot 1")
	assert(GameState.water_farm_plot(0), "Should water jade_melon_seed in Plot 1")
	GameState.rest_at_campfire()
	if FileAccess.file_exists(GameState.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.SAVE_PATH))
	assert(GameState.day == day_start + 2 and is_equal_approx(GameState.time_hours, 7.0), "Campfire rest should advance day to 07:00")
	assert(int(GameState.farm_plots[0]["days_grown"]) == 1 and not bool(GameState.farm_plots[0]["ready"]), "Jade melon should be sprouting after 1 day")
	assert(String(world_builder.farm_garden_rig["plot_states"][0]) == "sprout_melon", "Plot 1 3D state should be sprout_melon")
	# Reset Plot 1 cleanly for the 6-plot unlock test below
	GameState.farm_plots[0] = {"plot_id": 0, "seed_id": "", "days_grown": 0, "watered_today": false, "ready": false}
	world_builder.sync_farm_visuals()

	# Sweet Berry Pie baking & speed buff check
	GameState.add_item("berry", 3, false)
	var pie_gold_before := GameState.gold
	assert(GameState.bake_sweet_berry_pie(), "Should bake sweet_berry_pie")
	assert(GameState.gold == pie_gold_before - GameState.PIE_RECIPE_GOLD and GameState.get_item_count("sweet_berry_pie") == 1, "Sweet berry pie cost/output mismatch")
	GameState.hp = 40.0
	assert(GameState.use_consumable_item("sweet_berry_pie"), "Should eat sweet_berry_pie")
	assert(GameState.hp >= 105.0 and GameState.get_move_speed_mult() > 1.05, "Sweet berry pie should heal 70 HP and grant +10% move speed")

	# Complete ch1_mill_reopen -> unlocks all 6 plots + test water_all_farm_plots + jade_melon 3D mature visual!
	GameState.completed_quests["cozy_pie_and_gift"] = true
	assert(GameState.accept_quest("ch1_mill_reopen", true), "Should accept ch1_mill_reopen")
	GameState.add_item("wood_branch", 4, false)
	GameState.add_item("ore_chunk", 3, false)
	assert(GameState.is_quest_ready_to_turn_in("ch1_mill_reopen"), "ch1_mill_reopen should be ready with wood/ore")
	assert(GameState.complete_quest("ch1_mill_reopen"), "Should complete ch1_mill_reopen")
	assert(GameState.get_unlocked_farm_plot_count() == 6, "All 6 farm plots must unlock after ch1_mill_reopen")
	assert(GameState.plant_farm_plot(1, "jade_melon_seed") and GameState.plant_farm_plot(2, "sweet_berry_seed"), "Should plant unlocked plots 2 & 3")
	assert(GameState.water_all_farm_plots() == 2, "water_all_farm_plots should water both newly planted plots")
	for _d in 3:
		GameState.advance_day_rollover(false)
		GameState.water_all_farm_plots()
	assert(bool(GameState.farm_plots[1]["ready"]) and String(world_builder.farm_garden_rig["plot_states"][1]) == "mature_melon", "Jade melon should mature in 3 days with mature_melon 3D visual")

	# === B. Pet Companion MVP: Well Fox Visible at Start, Anti-Double-Consume (Both Orders!), Arch Bridge Follow & Active Fetch ===
	# Order 1: Adopt at Well FIRST (exact 2 berries -> 0 left), THEN accept ch1_well_companion (auto_complete: true!)
	GameState.reset_new_game()
	pet_companion.sync_with_game_state(player.position, true)
	world_builder.update_world(0.05, player.position, camera.global_position, _cam_focus, false)
	assert(pet_companion.visible and pet_companion.mode == PetCompanion.Mode.WILD_AT_WELL, "Wild fox must be visible beside well at game start")
	var well_fox_near := world_builder.get_nearest_interactable(pet_companion.global_position, 3.0)
	assert(String(well_fox_near.get("kind", "")) == "well_fox", "Well fox should be interactable before adoption")

	GameState.inventory.erase("berry")
	GameState.add_item("berry", 2, false)
	var f1 := GameState.feed_well_fox()
	assert(bool(f1["ok"]) and not bool(f1["adopted"]) and GameState.get_item_count("berry") == 1, "First berry feed mismatch")
	var f2 := GameState.feed_well_fox()
	assert(bool(f2["ok"]) and bool(f2["adopted"]) and GameState.get_item_count("berry") == 0, "Second berry feed should adopt fox & consume last berry")
	assert(GameState.has_pet("pet_wind_fox") and GameState.is_pet_deployed(), "Wind-Bell Fox should be owned and deployed")
	world_builder.update_world(0.05, player.position, camera.global_position, _cam_focus, false)
	var well_after := world_builder.get_nearest_interactable(Vector3(PetCompanion.WELL_POS_XZ.x, WorldMath.TOWN_PLATEAU_Y, PetCompanion.WELL_POS_XZ.y), 2.0)
	assert(String(well_after.get("kind", "")) != "well_fox", "Well fox interactable must disable after adoption")

	# Accept ch1_well_companion AFTER adoption with 0 berries -> auto-completes with NO double-consume!
	GameState.completed_quests["visit_town"] = true
	assert(GameState.accept_quest("ch1_well_companion", true), "Should accept ch1_well_companion after adoption")
	assert(GameState.completed_quests.has("ch1_well_companion"), "Adopted fox must auto-complete ch1_well_companion without double-consume")
	assert(GameState.get_item_count("berry") == 0, "ch1_well_companion must not double-consume berries")
	assert(GameState.get_item_count("sweet_berry_seed") == 2 and GameState.get_item_count("pet_treat_berry") == 2 and GameState.get_affection("freya") == 15, "ch1_well_companion rewards mismatch")

	# Order 2: Accept ch1_well_companion FIRST, THEN feed exact 2 berries -> auto-completes with 0 berries!
	GameState.reset_new_game()
	pet_companion.sync_with_game_state(player.position, true)
	GameState.completed_quests["visit_town"] = true
	assert(GameState.accept_quest("ch1_well_companion", true), "Should accept ch1_well_companion before feeding")
	GameState.add_item("berry", 2, false)
	assert(bool(GameState.feed_well_fox()["ok"]) and bool(GameState.feed_well_fox()["adopted"]), "Feeding 2 berries should advance quest and adopt")
	assert(GameState.get_item_count("berry") == 0 and GameState.completed_quests.has("ch1_well_companion"), "Quest must auto-complete when berries reach 0")

	# Pet care (daily pet +5, feed treat +15, buy treat 18g) & deploy/rest pickup radius toggle
	var r_deployed := GameState.get_pickup_radius()
	assert(GameState.set_pet_deployed(false), "Should switch pet to rest")
	var r_rest := GameState.get_pickup_radius()
	assert(r_deployed >= r_rest + 2.0, "Deployed Wind-Bell Fox must expand LootDrop pickup radius (%.2f vs %.2f)" % [r_deployed, r_rest])
	assert(GameState.set_pet_deployed(true), "Should switch pet back to deployed")
	assert(GameState.pet_companion_daily() and GameState.get_pet_affection() == 5, "Daily pet should grant +5 affection")
	assert(not GameState.pet_companion_daily(), "Daily pet should block second pet on same day")
	GameState.advance_day_rollover(false)
	assert(GameState.pet_companion_daily() and GameState.get_pet_affection() == 10, "Daily pet should reset after day rollover")
	GameState.add_gold(50)
	var g_treat := GameState.gold
	assert(GameState.buy_pet_treat(1) and GameState.gold == g_treat - 18, "Buying pet treat should cost 18 gold")
	assert(GameState.feed_pet_treat() and GameState.get_pet_affection() == 25, "Feeding pet treat should grant +15 affection")

	# Verify pet follows hero smoothly over South Arch Bridge using WorldMath.get_walk_height()!
	player.position = Vector3(52.3, WorldMath.get_walk_height(52.3, -38.0), -38.0)
	pet_companion.sync_with_game_state(player.position, true)
	player.position = Vector3(47.7, WorldMath.get_walk_height(47.7, -46.0), -46.0)
	var pet_bridge_peak_y := 0.0
	for _pb in 36:
		pet_companion.step_pet(0.08, player.position, Vector3(0, 0, -1), [], false)
		pet_bridge_peak_y = maxf(pet_bridge_peak_y, pet_companion.position.y)
	assert(pet_bridge_peak_y >= 0.80, "Pet should climb South Arch Bridge (>=0.80m), peak_y=%.2f" % pet_bridge_peak_y)

	# Verify pet actively darts to a distant LootDrop (6.5m away) and carries it back into inventory!
	player.position = Vector3(0.0, WorldMath.get_walk_height(0.0, 12.0), 12.0)
	pet_companion.sync_with_game_state(player.position, true)
	var wf_before := GameState.get_item_count("wind_feather")
	var test_drop := LootDrop.new()
	drops_container.add_child(test_drop)
	test_drop.setup(Vector3(6.5, WorldMath.get_walk_height(6.5, 12.0), 12.0), "wind_feather", 1)
	test_drop.position = Vector3(6.5, WorldMath.get_walk_height(6.5, 12.0), 12.0)
	test_drop._vel = Vector3.ZERO
	test_drop._age = 0.45
	drops.append(test_drop)
	var fetched_ok := false
	for _ft in 45:
		pet_companion.step_pet(0.08, player.position, Vector3(1, 0, 0), drops, false)
		for di in range(drops.size() - 1, -1, -1):
			var d_it := drops[di]
			if not is_instance_valid(d_it) or d_it.update_drop(0.08, player.position):
				drops.remove_at(di)
		if GameState.get_item_count("wind_feather") > wf_before:
			fetched_ok = true
			break
	assert(fetched_ok, "Wind-Bell Fox must actively run to distant LootDrop and bring it back to inventory")

	# === C. All 6 Villagers Daily Chat (+5), Daily Gift (+20/+10/+5/-5), Romanceable Scope & Strict Key-Item Filtering ===
	GameState.reset_new_game()
	for nid in GameState.ALL_TOWN_NPC_IDS:
		var expect_rom: bool = (nid == "lilian" or nid == "selena" or nid == "freya")
		assert(GameState.is_npc_romanceable(nid) == expect_rom, "romanceable flag mismatch for %s" % nid)
		var c_ok := GameState.chat_with_npc(nid)
		assert(bool(c_ok["ok"]) and GameState.get_affection(nid) == 5, "Daily chat should grant +5 affection for %s" % nid)
		var c_dup := GameState.chat_with_npc(nid)
		assert(not bool(c_dup["ok"]), "Second chat on same day must be blocked for %s" % nid)

	# Gift preference tiers across all 6 villagers
	GameState.add_item("sweet_berry_pie", 1, false)
	GameState.add_item("bee_crystal", 1, false)
	GameState.add_item("ore_chunk", 1, false)
	GameState.add_item("berry", 1, false)
	GameState.add_item("wood_branch", 1, false)
	GameState.add_item("slime_gel", 1, false)

	var g_lilian := GameState.give_gift_to_npc("lilian", "sweet_berry_pie")
	assert(bool(g_lilian["ok"]) and int(g_lilian["delta"]) == 20 and GameState.get_affection("lilian") == 25, "Lilian loved gift (+20) mismatch")
	var g_barton := GameState.give_gift_to_npc("barton", "bee_crystal")
	assert(bool(g_barton["ok"]) and int(g_barton["delta"]) == 20 and GameState.get_affection("barton") == 25, "Barton loved gift (+20) mismatch")
	var g_selena := GameState.give_gift_to_npc("selena", "ore_chunk")
	assert(bool(g_selena["ok"]) and int(g_selena["delta"]) == 10 and GameState.get_affection("selena") == 15, "Selena liked gift (+10) mismatch")
	var g_erin := GameState.give_gift_to_npc("erin", "berry")
	assert(bool(g_erin["ok"]) and int(g_erin["delta"]) == 10 and GameState.get_affection("erin") == 15, "Erin liked gift (+10) mismatch")
	var g_freya := GameState.give_gift_to_npc("freya", "wood_branch")
	assert(bool(g_freya["ok"]) and int(g_freya["delta"]) == 5 and GameState.get_affection("freya") == 10, "Freya neutral gift (+5) mismatch")
	var g_mira := GameState.give_gift_to_npc("mira", "slime_gel")
	assert(bool(g_mira["ok"]) and int(g_mira["delta"]) == -5 and GameState.get_affection("mira") == 0, "Mira disliked gift (-5) mismatch")
	GameState.add_item("berry", 1, false)
	assert(not bool(GameState.give_gift_to_npc("lilian", "berry")["ok"]), "Second gift on same day must be blocked")

	# Strict key_item / quest_item / element_gem filtering in BOTH list and settlement!
	GameState.advance_day_rollover(false)
	assert(GameState.can_chat_npc_today("lilian") and GameState.can_gift_npc_today("lilian"), "Daily chat/gift must reset after day rollover")
	GameState.add_item("wind_core", 1, false)
	GameState.add_item("caravan_supply_box", 1, false)
	GameState.add_item("gem_wind_stone", 1, false)
	var gift_list := GameState.get_giftable_inventory_items()
	assert(not gift_list.has("wind_core") and not gift_list.has("caravan_supply_box") and not gift_list.has("gem_wind_stone"), "Giftable list must strictly filter key_item, quest_item, and element_gem")
	assert(not bool(GameState.give_gift_to_npc("lilian", "wind_core")["ok"]) and GameState.get_item_count("wind_core") == 1, "Settlement must block key_item gifting")
	assert(not bool(GameState.give_gift_to_npc("mira", "caravan_supply_box")["ok"]) and GameState.get_item_count("caravan_supply_box") == 1, "Settlement must block quest_item gifting")
	assert(not bool(GameState.give_gift_to_npc("selena", "gem_wind_stone")["ok"]) and GameState.get_item_count("gem_wind_stone") == 1, "Settlement must block element_gem gifting")
	assert(GameState.can_gift_npc_today("lilian"), "Blocked ungiftable item must not consume daily gift slot")

	# === D. Save v2 Roundtrip + Backward Compatibility with v0.6.0-r1 v2 Saves & v0.5.0 Legacy Saves ===
	GameState.add_item("berry", 2, false)
	GameState.feed_well_fox()
	GameState.feed_well_fox()
	GameState.pet_companion_daily()
	GameState.add_item("sweet_berry_seed", 1, false)
	GameState.plant_farm_plot(0, "sweet_berry_seed")
	GameState.water_farm_plot(0)
	GameState.chat_with_npc("erin")
	assert(GameState.save_game(player.position), "Save v2 MVP2 payload failed")
	GameState.reset_new_game()
	assert(GameState.load_game(), "Load v2 MVP2 payload failed")
	assert(GameState.has_pet("pet_wind_fox") and GameState.get_pet_affection() == 5, "v2 load should restore adopted pet & affection")
	assert(String(GameState.farm_plots[0]["seed_id"]) == "sweet_berry_seed" and bool(GameState.farm_plots[0]["watered_today"]), "v2 load should restore farm plot state")
	assert(not GameState.can_chat_npc_today("erin") and GameState.get_affection("erin") == 20, "v2 load should restore daily social & affection")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.SAVE_PATH))

	# Older v0.6.0-r1 SAVE_VERSION=2 save (missing daily_social and newer pets_state keys)
	var legacy_v2_r1_save := {
		"save_version": 2,
		"level": 4,
		"xp": 35,
		"hp": 154.0,
		"mp": 68.0,
		"gold": 120,
		"talent_points": 1,
		"weapon_upgrade": 2,
		"active_slot": 2,
		"weapon_elements": {"1": "wind", "2": "none", "3": "none", "4": "none"},
		"unlocked_elements": {"wind": true},
		"unlocked_talents": {"multishot": true},
		"inventory": {"red_potion": 3, "berry": 4},
		"active_quests": {},
		"completed_quests": {"visit_town": true, "clear_woodland_boss": true, "ch1_crystal_mystery": true},
		"available_quests": {"ch1_mill_reopen": true, "ch1_well_companion": true},
		"npc_affection": {"selena": 15},
		"world_flags": {"npc_selena": true},
		"farm_plots": [{"plot_id": 0, "seed_id": "", "days_grown": 0, "watered_today": false, "ready": false}],
		"pets_state": {"owned": ["pet_wind_fox"], "active_pet": "pet_wind_fox", "affection": {}},
		"day": 3,
		"time_hours": 14.5,
		"alert_tutorial_shown": true,
		"player_pos": [44.0, 0.45, -56.0]
	}
	assert(GameState.load_save_dict(legacy_v2_r1_save), "v0.6.0-r1 v2 save compatibility load failed")
	assert(GameState.farm_plots.size() == 6 and GameState.get_unlocked_farm_plot_count() == 1, "Legacy v2 save should normalize 6 farm plots with 1 unlocked")
	assert(GameState.has_pet("pet_wind_fox") and GameState.is_pet_deployed() and GameState.get_well_fox_feeds() == 2, "Legacy v2 save should normalize owned pet defaults")
	assert(GameState.can_chat_npc_today("selena") and GameState.get_affection("selena") == 15, "Legacy v2 save should initialize clean daily_social and preserve affection")

	pet_companion.sync_with_game_state(player.position, true)
	world_builder.sync_farm_visuals()
	print("MVP2_VERIFIED farm_6plots=ok well_fox_no_double_consume=ok pet_bridge_y=%.2f pet_fetch=ok social_6npcs=ok key_item_blocked=ok legacy_compat=ok" % pet_bridge_peak_y)


func _run_v061_smoke_assertions() -> void:
	# 1. Title Screen state & live autosaves (town entry, quest complete, pet adoption)
	var save_abs := ProjectSettings.globalize_path(GameState.SAVE_PATH)
	var cfg_abs := ProjectSettings.globalize_path(GameState.SETTINGS_PATH)
	if FileAccess.file_exists(GameState.SAVE_PATH):
		DirAccess.remove_absolute(save_abs)
	GameState.reset_new_game()
	player.position = Vector3(46.0, WorldMath.get_walk_height(46.0, -70.0), -70.0)
	title_screen.refresh_state()
	assert(not GameState.has_save_file() and title_screen._continue_btn.disabled, "Title Continue should be disabled when no save exists")

	GameState.notify_town_visited()
	assert(GameState.has_save_file() and bool(GameState.get_save_summary().get("exists", false)), "Town entry must trigger autosave")
	assert(GameState.load_game() and GameState.player_saved_pos.distance_to(player.position) < 0.1, "Autosave must store live player.position")

	DirAccess.remove_absolute(save_abs)
	assert(GameState.notify_quest_event("talk", "mayor"), "Talking to Erin/mayor should complete visit_town")
	assert(GameState.completed_quests.has("visit_town") and GameState.has_save_file(), "Quest completion must trigger autosave")

	DirAccess.remove_absolute(save_abs)
	assert(GameState.can_pick_well_berries() and GameState.pick_well_berries(), "Wellside starter berries must be pickable")
	assert(bool(GameState.feed_well_fox()["ok"]) and bool(GameState.feed_well_fox()["adopted"]), "Feeding 2 well berries must adopt Wind-Bell Fox")
	assert(GameState.has_save_file(), "Pet adoption must trigger autosave")
	title_screen.refresh_state()
	assert(not title_screen._continue_btn.disabled, "Title Continue should enable once autosave exists")

	# 2. HUD & modal mouse blocking (clicking bottom-right map button or minimap must NOT fire arrow/attack)
	hud.visible = true
	_title_active = false
	panels.close_panel()
	player.cancel_combat_inputs()
	var map_rect := hud.get_system_button_rect("map")
	assert(map_rect.size.x > 10.0 and map_rect.size.y > 10.0, "Map HUD button rect should be valid")
	assert(hud.is_point_over_hud(map_rect.get_center()), "is_point_over_hud must detect bottom-right map button")
	var mm_rect := hud.minimap.get_global_rect()
	assert(hud.is_point_over_hud(mm_rect.position + mm_rect.size * 0.5), "is_point_over_hud must detect minimap circle")

	var ev_map := InputEventMouseButton.new()
	ev_map.button_index = MOUSE_BUTTON_LEFT
	ev_map.pressed = true
	ev_map.position = map_rect.get_center()
	_unhandled_input(ev_map)
	assert(not player._world_attack_held, "Clicking map HUD button must NOT trigger world attack")

	panels.open_panel("settings")
	var ev_mid := InputEventMouseButton.new()
	ev_mid.button_index = MOUSE_BUTTON_LEFT
	ev_mid.pressed = true
	ev_mid.position = Vector2(640.0, 360.0)
	_unhandled_input(ev_mid)
	assert(not player._world_attack_held, "Clicking while modal open must NOT trigger world attack")
	panels.close_panel()

	_unhandled_input(ev_mid)
	assert(player._world_attack_held, "Clicking open world center must engage world attack")
	player.cancel_combat_inputs()

	# 3. Responsive 640x360 Title Screen & Modal Panel bounds verification
	var orig_root_sz := get_tree().root.size
	get_tree().root.size = Vector2i(640, 360)
	title_screen.size = Vector2(640.0, 360.0)
	title_screen._sync_card_layout()
	var t_rect := title_screen.get_card_rect()
	assert(t_rect.size.x <= 640.5 and t_rect.size.y <= 360.5, "Title card overflowed 640x360: %s" % str(t_rect))
	panels.size = Vector2(640.0, 360.0)
	panels._sync_window_bounds()
	for pid in ["settings", "talents", "farm", "lilian", "map", "character", "board", "shop"]:
		panels.open_panel(pid)
		var wr := panels.get_window_rect()
		assert(wr.size.x <= 640.5 and wr.size.y <= 360.5, "Panel %s overflowed 640x360: %s" % [pid, str(wr)])
		var btns := panels.get_visible_buttons()
		assert(btns.size() >= 1, "Panel %s should expose at least one visible button at 640x360" % pid)
		var close_ok := false
		for b in btns:
			if b.text.contains("关闭"):
				var br := b.get_global_rect()
				close_ok = br.position.x >= wr.position.x - 2.0 and br.end.x <= wr.end.x + 2.0 and br.end.y <= wr.end.y + 2.0
				break
		assert(close_ok, "Header close button must fit inside 640x360 window rect for panel: %s (wr=%s)" % [pid, str(wr)])
	panels.close_panel()
	get_tree().root.size = orig_root_sz
	panels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panels._sync_window_bounds()
	title_screen._sync_card_layout()

	# 4. Full 5-Step Cozy Main Quest Walkthrough
	GameState.reset_new_game()
	assert(GameState.active_quests.has("visit_town") and not GameState.active_quests.has("clear_slimes"), "New Game should track visit_town only, not clear_slimes")
	assert(GameState.notify_quest_event("talk", "mayor"), "Step 1: Erin talk should complete visit_town")
	assert(GameState.completed_quests.has("visit_town") and GameState.active_quests.has("ch1_well_companion"), "Step 1->2 transition mismatch")
	assert(GameState.can_pick_well_berries() and GameState.pick_well_berries(), "Step 2: Pick 2 wellside berries")
	assert(bool(GameState.feed_well_fox()["ok"]) and bool(GameState.feed_well_fox()["adopted"]), "Step 2: Adopt fox with 2 well berries")
	assert(GameState.completed_quests.has("ch1_well_companion") and GameState.active_quests.has("cozy_first_harvest"), "Step 2->3 transition mismatch")
	assert(GameState.get_item_count("sweet_berry_seed") >= 2, "Step 2 reward should include 2 sweet_berry_seed")
	assert(GameState.plant_farm_plot(0, "sweet_berry_seed") and GameState.water_farm_plot(0), "Step 3: Plant & water Plot 1")
	GameState.rest_at_campfire()
	var step3_h := GameState.harvest_farm_plot(0)
	assert(bool(step3_h["ok"]) and int(step3_h["count"]) >= 3, "Step 3: 1-day sweet berry should yield >= 3 berries for pie")
	assert(GameState.completed_quests.has("cozy_first_harvest") and GameState.active_quests.has("cozy_pie_and_gift"), "Step 3->4 transition mismatch")
	GameState.add_gold(10)
	assert(GameState.bake_sweet_berry_pie(), "Step 4: Bake sweet_berry_pie")
	var gift_res := GameState.give_gift_to_npc("lilian", "sweet_berry_pie")
	assert(bool(gift_res["ok"]) and String(gift_res["tier"]) == "loved", "Step 4: Lilian should love sweet_berry_pie")
	assert(GameState.completed_quests.has("cozy_pie_and_gift") and GameState.active_quests.has("ch1_mill_reopen"), "Step 4->5 transition mismatch")
	GameState.add_item("wood_branch", 3, false)
	GameState.add_item("ore_chunk", 2, false)
	assert(GameState.complete_quest("ch1_mill_reopen") and GameState.get_unlocked_farm_plot_count() == 6, "Step 5: Repairing windmill should unlock all 6 plots")

	# 5. NPC Gift Hints & Obtainable Loved Gifts + High-Price (>= 14g) 2-Click Confirmation
	for nid in GameState.ALL_TOWN_NPC_IDS:
		assert(GameState.get_npc_gift_hint(nid).strip_edges() != "", "NPC %s missing gift_hint" % nid)
		var info := GameState.get_npc_info(nid)
		var prefs: Dictionary = info.get("gift_preferences", {})
		var has_valid_loved := false
		for lid_v in prefs.get("loved", []):
			var lid := String(lid_v)
			if GameState.ITEM_DB.has(lid) and GameState.is_item_giftable(lid):
				has_valid_loved = true
				break
		assert(has_valid_loved, "NPC %s has no obtainable giftable loved item in ITEM_DB" % nid)

	GameState.gold = 100
	var melon_before := GameState.get_item_count("jade_melon_seed")
	panels.open_panel("lilian")
	var buy14_btn: Button = null
	for b in panels.get_visible_buttons():
		if b.text == "买 1 粒 (14币)":
			buy14_btn = b
			break
	assert(buy14_btn != null, "Expected '买 1 粒 (14币)' button in Lilian panel")
	buy14_btn.pressed.emit()
	assert(GameState.gold == 100 and panels._pending_purchase_key == "buy_melon_seed_1", "First click on 14g seed must ask confirmation without spending gold")
	var confirm_btn: Button = null
	for b in panels.get_visible_buttons():
		if b.text == "再点确认 (-14币)":
			confirm_btn = b
			break
	assert(confirm_btn != null, "Expected '再点确认 (-14币)' button after first click")
	confirm_btn.pressed.emit()
	assert(GameState.gold == 86 and GameState.get_item_count("jade_melon_seed") == melon_before + 1, "Second click should purchase jade_melon_seed for 14g")
	panels.close_panel()

	# 6. Grass Density & Shadows Settings + Persistence
	GameState.set_grass_density("high")
	var cnt_high := world_builder.grass_mmi.multimesh.instance_count
	GameState.set_grass_density("medium")
	var cnt_med := world_builder.grass_mmi.multimesh.instance_count
	GameState.set_grass_density("low")
	var cnt_low := world_builder.grass_mmi.multimesh.instance_count
	assert(cnt_high > cnt_med and cnt_med > cnt_low and cnt_low > 0, "Grass density counts invalid: high=%d med=%d low=%d" % [cnt_high, cnt_med, cnt_low])
	GameState.set_shadows_enabled(false)
	assert(not world_builder.sun_light.shadow_enabled, "Shadows toggle OFF failed")
	GameState.set_shadows_enabled(true)
	assert(world_builder.sun_light.shadow_enabled, "Shadows toggle ON failed")
	GameState.graphics_grass_density = "high"
	GameState.graphics_shadows_enabled = false
	GameState.load_user_settings()
	assert(GameState.graphics_grass_density == "low" and GameState.graphics_shadows_enabled, "elvia_settings.json failed to restore persisted graphics settings")
	GameState.set_grass_density("high")
	GameState.set_shadows_enabled(true)
	if FileAccess.file_exists(GameState.SAVE_PATH):
		DirAccess.remove_absolute(save_abs)
	if FileAccess.file_exists(GameState.SETTINGS_PATH):
		DirAccess.remove_absolute(cfg_abs)

	# 7. Positive feedback VFX & SFX smoke calls
	vfx.spawn_wind_bell_celebration(pet_companion.global_position)
	vfx.spawn_petal_harvest(world_builder.get_farm_plot_world_pos(0), false)
	vfx.spawn_heart_bloom(player.position)
	AudioSynth.play_wind_chime()
	AudioSynth.play_harvest_chime()
	AudioSynth.play_loved_gift()
	vfx._process(0.1)

	print("V061_COZY_VERIFIED title=ok hud_gate=ok modal_640x360=ok cozy_chain=5steps confirm_14g=ok gfx_settings=ok feedback=ok")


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
		# === SHOT 1: Sunny Farm Garden 3D Growth States (Empty / Wet Soil / Sprouts / Mature Sweet Berry & Jade Melon + Spinning Windmill) ===
		GameState.reset_new_game()
		GameState.notify_town_visited()
		GameState.completed_quests["clear_woodland_boss"] = true
		GameState.completed_quests["ch1_crystal_mystery"] = true
		GameState.completed_quests["ch1_mill_reopen"] = true
		GameState.unlock_flag("system_farming_6plots")
		GameState.gold = 148
		GameState.day = 4
		GameState.time_hours = 10.5
		GameState.stats_changed.emit()
		GameState.time_changed.emit()

		# Configure all 6 raised wooden planter beds to showcase every 3D growth state simultaneously!
		GameState.farm_plots[0] = {"plot_id": 0, "seed_id": "sweet_berry_seed", "days_grown": 2, "watered_today": true, "ready": true}
		GameState.farm_plots[1] = {"plot_id": 1, "seed_id": "jade_melon_seed", "days_grown": 3, "watered_today": true, "ready": true}
		GameState.farm_plots[2] = {"plot_id": 2, "seed_id": "sweet_berry_seed", "days_grown": 1, "watered_today": true, "ready": false}
		GameState.farm_plots[3] = {"plot_id": 3, "seed_id": "jade_melon_seed", "days_grown": 1, "watered_today": false, "ready": false}
		GameState.farm_plots[4] = {"plot_id": 4, "seed_id": "sweet_berry_seed", "days_grown": 0, "watered_today": true, "ready": false}
		GameState.farm_plots[5] = {"plot_id": 5, "seed_id": "", "days_grown": 0, "watered_today": false, "ready": false}
		GameState.add_item("sweet_berry_seed", 4, false)
		GameState.add_item("jade_melon_seed", 3, false)
		GameState.add_item("berry", 5, false)
		GameState.add_item("jade_melon", 2, false)
		GameState.add_item("sweet_berry_pie", 2, false)
		world_builder.sync_farm_visuals()
		world_builder.snap_npcs_to_clock(10.5)
		world_builder.update_day_night(10.5)
		_clear_all_npc_bubbles()
		var lilian := world_builder.get_town_npc("lilian")
		if lilian != null:
			lilian.force_show_bubble("甜莓和翡翠藤瓜都熟透啦，快来收获吧！")
			lilian.bubble_timer = 2.4
		hud._toast_card.visible = false
		hud._toast_active_timer = 0.0
		hud._toast_queue.clear()

		player.position = Vector3(26.4, WorldMath.get_walk_height(26.4, -54.8), -54.8)
		player.aim_dir = Vector3(-0.62, 0.0, 0.78).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		player.capture_freeze = true
		_cam_zoom = 20.5
		_cam_focus = Vector3(24.5, town_y + 0.85, -54.2)
		_update_camera(1.0)
	elif _capture_step == 4:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("01_farm_3d_growth.png"))

		# === SHOT 2: Sunny Farm Garden Interactive Modal Panel (6 Plots + Seed Counts + Water All / Harvest) ===
		panels.open_panel("farm")
	elif _capture_step == 6:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("02_farm_panel.png"))

		# === SHOT 3: Adopted 3D Wind-Bell Fox Following Hero & Actively Fetching Glowing LootDrops Near South Arch Bridge ===
		panels.close_panel()
		_clear_all_npc_bubbles()
		GameState.time_hours = 14.5
		GameState.time_changed.emit()
		world_builder.snap_npcs_to_clock(14.5)
		world_builder.update_day_night(14.5)
		GameState.unlock_pet(GameState.PET_WIND_FOX_ID)
		GameState.set_pet_deployed(true)
		GameState.add_pet_affection(20)
		hud._toast_card.visible = false
		hud._toast_active_timer = 0.0
		hud._toast_queue.clear()

		# Position Hero near South Bridge south end & Wind-Bell Fox facing camera-front carrying glowing crystal back!
		player.position = Vector3(51.8, WorldMath.get_walk_height(51.8, -39.2), -39.2)
		player.aim_dir = Vector3(-0.55, 0.0, -0.83).normalized()
		player._visual.rotation.y = atan2(player.aim_dir.x, player.aim_dir.z)
		pet_companion.sync_with_game_state(player.position, true)

		# Clear existing drops and place 2 vivid glowing LootDrops — fox is mid-fetch carrying a Wind Crystal Shard back!
		for old_d in drops:
			if is_instance_valid(old_d):
				old_d.queue_free()
		drops.clear()

		var carry_drop := LootDrop.new()
		drops_container.add_child(carry_drop)
		carry_drop.setup(Vector3(49.8, WorldMath.get_walk_height(49.8, -42.2), -42.2), "wind_crystal_shard", 1)
		carry_drop.position = Vector3(49.8, WorldMath.get_walk_height(49.8, -42.2), -42.2)
		carry_drop._vel = Vector3.ZERO
		carry_drop._age = 0.5
		carry_drop.fetched_by_pet = true
		carry_drop.update_drop(0.01, player.position)
		drops.append(carry_drop)

		var ground_drop := LootDrop.new()
		drops_container.add_child(ground_drop)
		ground_drop.setup(Vector3(47.8, WorldMath.get_walk_height(47.8, -45.2), -45.2), "bee_crystal", 1)
		ground_drop.position = Vector3(47.8, WorldMath.get_walk_height(47.8, -45.2), -45.2)
		ground_drop._vel = Vector3.ZERO
		ground_drop._age = 0.5
		drops.append(ground_drop)

		# Pose the Wind-Bell Fox mid-stride on the South Arch Bridge crest facing SE toward Hero (front-3/4 view showing golden bell & carried crystal!)
		var fox_xz := Vector2(49.8, -42.2)
		pet_companion.position = Vector3(fox_xz.x, WorldMath.get_walk_height(fox_xz.x, fox_xz.y), fox_xz.y)
		pet_companion.mode = PetCompanion.Mode.FETCHING_RETURN
		pet_companion.fetch_target = carry_drop
		pet_companion._yaw = atan2(player.position.x - fox_xz.x, player.position.z - fox_xz.y)
		pet_companion._is_moving = true
		pet_companion._animate_fox(0.08)
		pet_companion.capture_freeze = true
		carry_drop.position = pet_companion.get_mouth_world_pos()
		world_overlay.spawn_floating_text(pet_companion.position + Vector3(0.0, 1.55, 0.0), "风铃狐主动叼回！", Color("#6ff5df"), 16, 2.0)

		_cam_zoom = 13.8
		_cam_focus = Vector3(49.8, town_y + 1.0, -42.2)
		_update_camera(1.0)
		hud._toast_card.visible = false
	elif _capture_step == 8:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("03_pet_fox_fetch.png"))

		# === SHOT 4: NPC Daily Chat + Gift Affection Panel (Lilian Loved Gift +20 Feedback, Filtered Gifts, Seed Shop & Pie Bakery!) ===
		GameState.add_item("wind_core", 1, false)
		GameState.add_item("caravan_supply_box", 1, false)
		GameState.add_item("gem_wind_stone", 1, false)
		GameState.add_item("wood_branch", 4, false)
		GameState.add_affection("lilian", 20)
		GameState.chat_with_npc("lilian")
		var g_res := GameState.give_gift_to_npc("lilian", "sweet_berry_pie")
		panels.open_panel("lilian")
		panels.set_social_feedback(
			"lilian",
			"★ 赠礼反馈（最爱 +20 好感）｜ 关键道具/任务物品/灵石已严格过滤保护",
			String(g_res.get("line", "天哪，竟然是「暖炉甜莓派」？！这正是我最喜欢的，太谢谢你了！")),
			Color("#fff1df"),
			true
		)
		panels._rebuild()
	elif _capture_step == 10:
		hud._toast_card.visible = false
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join("04_npc_social_gift_panel.png"))
		print("VISUAL_CAPTURE_COMPLETE")
		get_tree().quit(0)
