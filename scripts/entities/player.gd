class_name PlayerController
extends CharacterBody3D

## True 3D Ghibli Cel-Shaded Ranger Hero:
## - Decoupled 360° WASD movement + independent mouse ground aiming (fluid kiting!)
## - Parabolic Z/Y jump directly over flower hedges (Layer 5 mask clearance + ground shadow shrink)
## - 4 Swappable 3D weapons/tools (1: Sword, 2: Wind Bow, 3: Axe, 4: Pickaxe)
## - Right-Click Charged Wind Shot, Shift Sprint Dash, and Q/E/G/R Talent Skills!

signal interacted_requested
signal hero_damaged(amount: int)

const BASE_SPEED := 7.6
const GRAVITY := 26.0
const BASE_JUMP_VEL := 10.6
const HEDGE_LAYER_BIT := 1 << 4 # Layer 5 = JumpableHedge

var aim_dir: Vector3 = Vector3(0.0, 0.0, 1.0)
var aim_world_pos: Vector3 = Vector3.ZERO
var jump_height: float = 0.0

var _jump_vel: float = 0.0
var _was_airborne: bool = false
var _invuln_timer: float = 0.0
var _attack_cd: float = 0.0
var _sprint_cd: float = 0.0
var _sprint_timer: float = 0.0
var _backflip_vel: Vector3 = Vector3.ZERO
var _backflip_timer: float = 0.0
var _footstep_timer: float = 0.0
var _swing_timer: float = 0.0
var _charge_time: float = 0.0
var _is_charging: bool = false
var _heal_aura_timer: float = 0.0
var _heal_tick_timer: float = 0.0
var _walk_phase: float = 0.0

var _visual: Node3D
var _shadow: MeshInstance3D
var _torso: Node3D
var _left_leg: Node3D
var _right_leg: Node3D
var _left_arm: Node3D
var _right_arm: Node3D
var _scarf_tail: Node3D
var _charge_ring: MeshInstance3D
var _weapon_meshes: Dictionary = {}
var _flash_mats: Array[ShaderMaterial] = []

var _vfx: VfxSpawner
var _world: WorldBuilder
var _spawn_arrow_cb: Callable
var _enemies_provider: Callable
var _spawn_drop_cb: Callable


func _ready() -> void:
	collision_layer = 1 << 1 # Layer 2 = Player
	collision_mask = (1 << 3) | HEDGE_LAYER_BIT # SolidObstacle + JumpableHedge
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.4
	col.shape = cap
	col.position.y = 0.72
	add_child(col)

	_build_3d_hero_model()
	GameState.weapon_changed.connect(_on_weapon_changed)
	_on_weapon_changed(GameState.active_slot)


func bind_systems(
	world: WorldBuilder,
	vfx: VfxSpawner,
	spawn_arrow_cb: Callable,
	enemies_provider: Callable,
	spawn_drop_cb: Callable
) -> void:
	_world = world
	_vfx = vfx
	_spawn_arrow_cb = spawn_arrow_cb
	_enemies_provider = enemies_provider
	_spawn_drop_cb = spawn_drop_cb


func _build_3d_hero_model() -> void:
	_shadow = StyleFactory.make_drop_shadow(0.54, 0.44)
	add_child(_shadow)

	_visual = Node3D.new()
	add_child(_visual)

	# Palette matching reference Elvia hero: deep forest-emerald hair/cap + warm chestnut tunic
	var skin_mat := StyleFactory.make_cel_mat(Color("#f4cfb0"), 0.16)
	var face_mat := StyleFactory.make_textured_cel_mat(StyleFactory.get_hero_face_texture())
	var hair_mat := StyleFactory.make_cel_mat(Color("#2a5440"), 0.22)
	var cap_mat := StyleFactory.make_cel_mat(Color("#36664c"), 0.24)
	var tunic_mat := StyleFactory.make_cel_mat(Color("#995833"), 0.24)
	var vest_mat := StyleFactory.make_cel_mat(Color("#663c24"), 0.16)
	var cream_mat := StyleFactory.make_cel_mat(Color("#f2e6cb"), 0.18)
	var scarf_mat := StyleFactory.make_cel_mat(Color("#b84b36"), 0.22)
	var pants_mat := StyleFactory.make_cel_mat(Color("#474238"), 0.14)
	var boot_mat := StyleFactory.make_cel_mat(Color("#5c3a22"), 0.14)
	var leather_mat := StyleFactory.make_cel_mat(Color("#4f321e"), 0.16)
	var gold_mat := StyleFactory.make_cel_mat(Color("#ebc454"), 0.35, 0.35)
	_flash_mats.append_array([skin_mat, hair_mat, cap_mat, tunic_mat, vest_mat, cream_mat, scarf_mat, pants_mat, boot_mat])

	# Smooth rounded 3D Legs
	_left_leg = _make_leg(-0.14, pants_mat, boot_mat)
	_right_leg = _make_leg(0.14, pants_mat, boot_mat)
	_visual.add_child(_left_leg)
	_visual.add_child(_right_leg)

	# Smooth sculpted 3D Torso
	_torso = Node3D.new()
	_torso.position.y = 0.50
	_visual.add_child(_torso)

	var skirt := CylinderMesh.new()
	skirt.top_radius = 0.22; skirt.bottom_radius = 0.31; skirt.height = 0.24; skirt.radial_segments = 12
	StyleFactory.add_mesh(_torso, skirt, tunic_mat, Vector3(0, 0.08, 0))
	var chest := CapsuleMesh.new()
	chest.radius = 0.22; chest.height = 0.54; chest.radial_segments = 12; chest.rings = 6
	StyleFactory.add_mesh(_torso, chest, tunic_mat, Vector3(0, 0.36, 0), Vector3.ZERO, Vector3(1.04, 1.0, 0.88))
	# Soft rounded shoulder mantle & leather belt
	var mantle := SphereMesh.new()
	mantle.radius = 0.27; mantle.height = 0.24; mantle.radial_segments = 12; mantle.rings = 6
	StyleFactory.add_mesh(_torso, mantle, vest_mat, Vector3(0, 0.52, 0), Vector3.ZERO, Vector3(1.12, 0.72, 0.92))
	var belt := CylinderMesh.new()
	belt.top_radius = 0.245; belt.bottom_radius = 0.255; belt.height = 0.08; belt.radial_segments = 12
	StyleFactory.add_mesh(_torso, belt, leather_mat, Vector3(0, 0.19, 0))
	var buckle := SphereMesh.new()
	buckle.radius = 0.06; buckle.height = 0.10; buckle.radial_segments = 8; buckle.rings = 4
	StyleFactory.add_mesh(_torso, buckle, gold_mat, Vector3(0, 0.19, 0.24))

	# Compact traveler cloak tail & collar
	var collar := CylinderMesh.new()
	collar.top_radius = 0.20; collar.bottom_radius = 0.24; collar.height = 0.10; collar.radial_segments = 12
	StyleFactory.add_mesh(_torso, collar, cream_mat, Vector3(0, 0.60, 0))
	_scarf_tail = Node3D.new()
	_scarf_tail.position = Vector3(0, 0.54, -0.20)
	var tail_m := CapsuleMesh.new()
	tail_m.radius = 0.07; tail_m.height = 0.38; tail_m.radial_segments = 8; tail_m.rings = 4
	StyleFactory.add_mesh(_scarf_tail, tail_m, scarf_mat, Vector3(0, -0.16, -0.07), Vector3(24, 0, -5), Vector3(1.3, 1.0, 0.45))
	_torso.add_child(_scarf_tail)

	# Compact leather backpack & angled arrow quiver on back (-Z)
	var pack := CapsuleMesh.new()
	pack.radius = 0.14; pack.height = 0.34; pack.radial_segments = 10; pack.rings = 4
	StyleFactory.add_mesh(_torso, pack, vest_mat, Vector3(0.05, 0.34, -0.22), Vector3(0, 0, 0), Vector3(1.15, 1.0, 0.72))
	var quiv := CylinderMesh.new()
	quiv.top_radius = 0.085; quiv.bottom_radius = 0.07; quiv.height = 0.52; quiv.radial_segments = 8
	StyleFactory.add_mesh(_torso, quiv, leather_mat, Vector3(-0.14, 0.40, -0.25), Vector3(10, 0, 26))
	var fletch := SphereMesh.new()
	fletch.radius = 0.065; fletch.height = 0.14; fletch.radial_segments = 6; fletch.rings = 4
	StyleFactory.add_mesh(_torso, fletch, cream_mat, Vector3(-0.25, 0.68, -0.22), Vector3(10, 20, 26))

	# Smooth Articulated Arms
	_left_arm = _make_arm(-0.29, tunic_mat, skin_mat)
	_right_arm = _make_arm(0.29, tunic_mat, skin_mat)
	_torso.add_child(_left_arm)
	_torso.add_child(_right_arm)

	# Build 4 Swappable 3D Weapons attached to hands
	_build_weapons(leather_mat, gold_mat)

	# Smooth Chibi Head + Sculpted Layered Forest-Green Hair & Soft Ranger Cap
	var head_root := Node3D.new()
	head_root.position = Vector3(0, 0.70, 0)
	_torso.add_child(head_root)

	var head := SphereMesh.new()
	head.radius = 0.27; head.height = 0.52; head.radial_segments = 14; head.rings = 8
	StyleFactory.add_mesh(head_root, head, skin_mat, Vector3(0, 0.18, 0))
	var face_q := QuadMesh.new()
	face_q.size = Vector2(0.32, 0.32)
	StyleFactory.add_mesh(head_root, face_q, face_mat, Vector3(0, 0.17, 0.258), Vector3.ZERO, Vector3.ONE, false)

	# Layered tousled forest-emerald hair tufts wrapping crown & back of head
	var hair_main := SphereMesh.new()
	hair_main.radius = 0.30; hair_main.height = 0.52; hair_main.radial_segments = 14; hair_main.rings = 8
	StyleFactory.add_mesh(head_root, hair_main, hair_mat, Vector3(0, 0.23, -0.05), Vector3.ZERO, Vector3(1.04, 0.96, 1.04))
	var tuft := SphereMesh.new()
	tuft.radius = 0.14; tuft.height = 0.24; tuft.radial_segments = 8; tuft.rings = 5
	StyleFactory.add_mesh(head_root, tuft, hair_mat, Vector3(-0.22, 0.18, 0.08), Vector3(0, 0, 18))
	StyleFactory.add_mesh(head_root, tuft, hair_mat, Vector3(0.22, 0.18, 0.08), Vector3(0, 0, -18))
	StyleFactory.add_mesh(head_root, tuft, hair_mat, Vector3(0.0, 0.16, -0.24), Vector3(-20, 0, 0), Vector3(1.25, 1.0, 0.9))

	# Soft sculpted ranger beret/hood cap (smooth dome silhouette matching reference!)
	var cap := SphereMesh.new()
	cap.radius = 0.31; cap.height = 0.36; cap.radial_segments = 14; cap.rings = 7
	StyleFactory.add_mesh(head_root, cap, cap_mat, Vector3(0, 0.33, -0.05), Vector3(-14, 0, 0), Vector3(1.08, 0.84, 1.12))
	var cap_tail := CapsuleMesh.new()
	cap_tail.radius = 0.10; cap_tail.height = 0.28; cap_tail.radial_segments = 8; cap_tail.rings = 4
	StyleFactory.add_mesh(head_root, cap_tail, cap_mat, Vector3(0.02, 0.30, -0.28), Vector3(58, 0, 12))

	# Glowing bow charge indicator ring under hero feet
	_charge_ring = MeshInstance3D.new()
	var cr_mesh := TorusMesh.new()
	cr_mesh.inner_radius = 0.62; cr_mesh.outer_radius = 0.74; cr_mesh.rings = 20; cr_mesh.ring_segments = 5
	_charge_ring.mesh = cr_mesh
	var cr_mat := StandardMaterial3D.new()
	cr_mat.albedo_color = Color("#e0ff78")
	cr_mat.emission_enabled = true
	cr_mat.emission = Color("#d2ff59")
	cr_mat.emission_energy_multiplier = 2.0
	cr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_charge_ring.material_override = cr_mat
	_charge_ring.position.y = 0.12
	_charge_ring.visible = false
	_charge_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_charge_ring)


func _make_leg(x_off: float, pants_mat: Material, boot_mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(x_off, 0.50, 0)
	var thigh := CapsuleMesh.new()
	thigh.radius = 0.088; thigh.height = 0.32; thigh.radial_segments = 10; thigh.rings = 4
	StyleFactory.add_mesh(pivot, thigh, pants_mat, Vector3(0, -0.16, 0))
	var boot := CapsuleMesh.new()
	boot.radius = 0.095; boot.height = 0.24; boot.radial_segments = 10; boot.rings = 4
	StyleFactory.add_mesh(pivot, boot, boot_mat, Vector3(0, -0.39, 0.03), Vector3(82, 0, 0), Vector3(0.95, 1.0, 0.92))
	return pivot


func _make_arm(x_off: float, sleeve_mat: Material, skin_mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(x_off, 0.50, 0)
	var sleeve := CapsuleMesh.new()
	sleeve.radius = 0.078; sleeve.height = 0.34; sleeve.radial_segments = 10; sleeve.rings = 4
	StyleFactory.add_mesh(pivot, sleeve, sleeve_mat, Vector3(0, -0.17, 0))
	var hand := SphereMesh.new()
	hand.radius = 0.076; hand.height = 0.15; hand.radial_segments = 10; hand.rings = 5
	StyleFactory.add_mesh(pivot, hand, skin_mat, Vector3(0, -0.35, 0.02))
	return pivot


func _build_weapons(wood_mat: Material, gold_mat: Material) -> void:
	var steel_mat := StyleFactory.make_cel_mat(Color("#d5e2f0"), 0.45, 0.3)
	var bow_wood := StyleFactory.make_cel_mat(Color("#9e6b3b"), 0.22)
	var string_mat := StandardMaterial3D.new()
	string_mat.albedo_color = Color("#f6ffd6")
	string_mat.emission_enabled = true
	string_mat.emission = Color("#d8ff7a")
	string_mat.emission_energy_multiplier = 1.2
	string_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Slot 1: Iron Sword (Right hand)
	var sword := Node3D.new()
	sword.position = Vector3(0, -0.36, 0.1)
	sword.rotation_degrees = Vector3(68, 0, -10)
	var hilt := CylinderMesh.new(); hilt.top_radius = 0.03; hilt.bottom_radius = 0.035; hilt.height = 0.28
	StyleFactory.add_mesh(sword, hilt, wood_mat, Vector3(0, 0.04, 0))
	var guard := BoxMesh.new(); guard.size = Vector3(0.28, 0.06, 0.08)
	StyleFactory.add_mesh(sword, guard, gold_mat, Vector3(0, 0.2, 0))
	var blade := BoxMesh.new(); blade.size = Vector3(0.11, 0.78, 0.04)
	StyleFactory.add_mesh(sword, blade, steel_mat, Vector3(0, 0.62, 0))
	_right_arm.add_child(sword)
	_weapon_meshes[1] = sword

	# Slot 2: Wind Bow (Left hand held forward!)
	var bow := Node3D.new()
	bow.position = Vector3(0.02, -0.28, 0.28)
	bow.rotation_degrees = Vector3(12, 0, 8)
	var limb := BoxMesh.new(); limb.size = Vector3(0.06, 0.44, 0.08)
	StyleFactory.add_mesh(bow, limb, bow_wood, Vector3(0, 0.24, -0.05), Vector3(-22, 0, 0))
	StyleFactory.add_mesh(bow, limb, bow_wood, Vector3(0, -0.24, -0.05), Vector3(22, 0, 0))
	var grip := CylinderMesh.new(); grip.top_radius = 0.04; grip.bottom_radius = 0.04; grip.height = 0.2
	StyleFactory.add_mesh(bow, grip, gold_mat, Vector3(0, 0, 0.02))
	var bowstring := CylinderMesh.new(); bowstring.top_radius = 0.012; bowstring.bottom_radius = 0.012; bowstring.height = 0.84
	StyleFactory.add_mesh(bow, bowstring, string_mat, Vector3(0, 0, -0.15), Vector3.ZERO, Vector3.ONE, false)
	_left_arm.add_child(bow)
	_weapon_meshes[2] = bow

	# Slot 3: Forester Axe (Right hand)
	var axe := Node3D.new()
	axe.position = Vector3(0, -0.36, 0.1)
	axe.rotation_degrees = Vector3(65, 0, 0)
	var a_handle := CylinderMesh.new(); a_handle.top_radius = 0.032; a_handle.bottom_radius = 0.038; a_handle.height = 0.82
	StyleFactory.add_mesh(axe, a_handle, wood_mat, Vector3(0, 0.34, 0))
	var a_head := BoxMesh.new(); a_head.size = Vector3(0.07, 0.26, 0.32)
	StyleFactory.add_mesh(axe, a_head, steel_mat, Vector3(0, 0.68, 0.12))
	_right_arm.add_child(axe)
	_weapon_meshes[3] = axe

	# Slot 4: Pickaxe (Right hand)
	var pick := Node3D.new()
	pick.position = Vector3(0, -0.36, 0.1)
	pick.rotation_degrees = Vector3(65, 0, 0)
	StyleFactory.add_mesh(pick, a_handle, wood_mat, Vector3(0, 0.34, 0))
	var p_head := BoxMesh.new(); p_head.size = Vector3(0.58, 0.09, 0.09)
	StyleFactory.add_mesh(pick, p_head, steel_mat, Vector3(0, 0.7, 0))
	_right_arm.add_child(pick)
	_weapon_meshes[4] = pick


func _on_weapon_changed(slot: int) -> void:
	for k in _weapon_meshes.keys():
		(_weapon_meshes[k] as Node3D).visible = (int(k) == slot)


func update_aim(cam: Camera3D, mouse_pos: Vector2) -> void:
	var ray_orig := cam.project_ray_origin(mouse_pos)
	var ray_dir := cam.project_ray_normal(mouse_pos)
	var ground_plane := Plane(Vector3.UP, position.y + 0.6)
	var hit: Variant = ground_plane.intersects_ray(ray_orig, ray_dir)
	if hit != null:
		aim_world_pos = hit as Vector3
		var d := Vector3(aim_world_pos.x - position.x, 0.0, aim_world_pos.z - position.z)
		if d.length_squared() > 0.002:
			aim_dir = d.normalized()


func take_enemy_hit(damage: float, push_dir: Vector3) -> void:
	if _invuln_timer > 0.0:
		return
	_invuln_timer = 0.85
	var dead := GameState.take_damage(damage)
	AudioSynth.play_hit_bee()
	hero_damaged.emit(roundi(damage))

	for m in _flash_mats:
		m.set_shader_parameter("hit_flash", 1.0)
	_backflip_vel = push_dir * 7.0
	_backflip_timer = 0.14

	if dead:
		# Respawn gently at Elvia Town campfire / starting meadow with full HP!
		GameState.hp = float(GameState.get_max_hp())
		GameState.mp = float(GameState.get_max_mp())
		GameState.stats_changed.emit()
		var respawn_xz := WorldMath.TOWN_CENTER + Vector2(0, 4.0) if GameState.completed_quests.has("visit_town") else WorldMath.START_POS
		position = Vector3(respawn_xz.x, WorldMath.get_height(respawn_xz.x, respawn_xz.y), respawn_xz.y)
		jump_height = 0.0
		_jump_vel = 0.0
		GameState.toast_requested.emit("重整旗鼓！", "已在安全地点恢复全部生命与法力", Color(0.96, 0.72, 0.45))


func step_player(delta: float, input_blocked: bool) -> void:
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_sprint_cd = maxf(0.0, _sprint_cd - delta)
	_sprint_timer = maxf(0.0, _sprint_timer - delta)
	_backflip_timer = maxf(0.0, _backflip_timer - delta)
	_swing_timer = maxf(0.0, _swing_timer - delta)

	if _invuln_timer > 0.0:
		_invuln_timer = maxf(0.0, _invuln_timer - delta)
		if _invuln_timer <= 0.7:
			for m in _flash_mats:
				m.set_shader_parameter("hit_flash", 0.0)

	# Nature Heal aura tick (Skill G: 5s duration, 9 HP/sec + soft knockback pulse!)
	if _heal_aura_timer > 0.0:
		_heal_aura_timer -= delta
		_heal_tick_timer -= delta
		if _heal_tick_timer <= 0.0:
			_heal_tick_timer = 1.0
			GameState.heal_hp(9.0)
			if _vfx != null:
				_vfx.spawn_heal_aura(position, 2.7)
				_vfx.spawn_burst(position + Vector3(0, 0.8, 0), Color("#90f79e"), 6, 2.4, 1.5, 0.7)
			if _enemies_provider.is_valid():
				for e in _enemies_provider.call():
					if is_instance_valid(e) and e.alive:
						var dv := Vector3(e.position.x - position.x, 0.0, e.position.z - position.z)
						if dv.length() < 3.4:
							e.take_hit(4.0, dv.normalized() * 6.0, false)

	var move_vec := Vector3.ZERO
	if not input_blocked:
		var ix := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
		var iz := Input.get_action_strength("move_down") - Input.get_action_strength("move_up")
		move_vec = Vector3(ix, 0.0, iz)
		if move_vec.length_squared() > 1.0:
			move_vec = move_vec.normalized()

		# Jump (Space) — parabolic arc capable of jumping directly over flower hedges!
		if Input.is_action_just_pressed("jump") and jump_height <= 0.02:
			_jump_vel = BASE_JUMP_VEL * GameState.get_jump_mult()
			jump_height = 0.03
			_was_airborne = true
			AudioSynth.play_jump()
			if _vfx != null:
				_vfx.spawn_dust(position, 6)

		# Sprint dash (Shift)
		if Input.is_action_just_pressed("sprint") and _sprint_cd <= 0.0 and move_vec.length_squared() > 0.01:
			_sprint_timer = 0.22
			_sprint_cd = 1.55
			AudioSynth.play_jump()
			if _vfx != null:
				_vfx.spawn_dust(position, 8)

		# Hotbar weapon switch (1~4)
		if Input.is_action_just_pressed("slot_1"): GameState.set_active_slot(1)
		elif Input.is_action_just_pressed("slot_2"): GameState.set_active_slot(2)
		elif Input.is_action_just_pressed("slot_3"): GameState.set_active_slot(3)
		elif Input.is_action_just_pressed("slot_4"): GameState.set_active_slot(4)

		# Quick potion (F)
		if Input.is_action_just_pressed("use_potion"):
			GameState.use_red_potion()

		# Interact (Enter / T)
		if Input.is_action_just_pressed("interact"):
			interacted_requested.emit()

		# Active Talent Skills (Q / E / G / R)
		if Input.is_action_just_pressed("skill_q"):
			_cast_multishot()
		if Input.is_action_just_pressed("skill_e"):
			_cast_backflip_shot()
		if Input.is_action_just_pressed("skill_g"):
			_cast_nature_heal()
		if Input.is_action_just_pressed("skill_r"):
			_cast_piercing_sun()

		# Left-click continuous/tap primary attack
		if Input.is_action_pressed("attack") and not _is_charging and _attack_cd <= 0.0:
			_perform_primary_attack()

		# Right-click: either interact near NPC/Board/Campfire OR Charged Wind Shot!
		if Input.is_action_just_pressed("charge_attack"):
			var near_npc := _world.get_nearest_interactable(position, 3.6) if _world != null else {}
			if not near_npc.is_empty():
				interacted_requested.emit()
			elif GameState.active_slot == 2:
				_is_charging = true
				_charge_time = 0.0
		if _is_charging:
			if Input.is_action_pressed("charge_attack") and GameState.active_slot == 2:
				_charge_time = minf(0.75, _charge_time + delta)
				_charge_ring.visible = true
				var f := clampf(_charge_time / 0.65, 0.15, 1.0)
				_charge_ring.scale = Vector3.ONE * lerpf(1.4, 0.72, f)
				_charge_ring.rotation.y += delta * 4.5
			else:
				_release_charged_shot()
	else:
		_is_charging = false
		_charge_ring.visible = false

	# Parabolic jump height simulation + seamless Layer 5 (JumpableHedge) clearance!
	if jump_height > 0.0 or _jump_vel > 0.0:
		_jump_vel -= GRAVITY * delta
		jump_height += _jump_vel * delta
		if jump_height <= 0.0:
			jump_height = 0.0
			_jump_vel = 0.0
			if _was_airborne:
				_was_airborne = false
				AudioSynth.play_land()
				if _vfx != null:
					_vfx.spawn_dust(position, 5)
				if GameState.has_talent("nimble_leap"):
					GameState.restore_mp(3.0)

	# Clear hedge collision while airborne above 0.36m so player leaps cleanly over hedges!
	if jump_height > 0.36:
		collision_mask = 1 << 3
	else:
		collision_mask = (1 << 3) | HEDGE_LAYER_BIT

	# Calculate horizontal velocity (decoupled from aim direction!)
	var spd := BASE_SPEED * GameState.get_move_speed_mult()
	if _is_charging or (not input_blocked and Input.is_action_pressed("attack") and GameState.active_slot == 2):
		spd *= GameState.get_draw_move_penalty()
	if _sprint_timer > 0.0:
		spd *= 1.95
	if jump_height > 0.05 and GameState.has_talent("nimble_leap"):
		spd *= 1.12

	var horiz := move_vec * spd
	if _backflip_timer > 0.0:
		horiz += _backflip_vel

	velocity = Vector3(horiz.x, 0.0, horiz.z)
	move_and_slide()
	position.x = clampf(position.x, -54.5, 54.5)
	position.z = clampf(position.z, -54.5, 54.5)
	position.y = WorldMath.get_height(position.x, position.z)

	# Visual elevation + grounded shrinking/fading elliptical shadow
	_visual.position.y = jump_height
	var sh_scale := clampf(1.0 - jump_height * 0.16, 0.48, 1.0)
	_shadow.scale = Vector3(sh_scale, 1.0, sh_scale)

	# Smoothly face mouse aim while shooting/charging, or face movement direction while exploring
	var attacking_or_aiming := _is_charging or _swing_timer > 0.0 or (not input_blocked and Input.is_action_pressed("attack"))
	var look_dir := aim_dir if attacking_or_aiming else (move_vec if move_vec.length_squared() > 0.01 else aim_dir)
	var target_yaw := atan2(look_dir.x, look_dir.z)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, minf(1.0, delta * 15.0))

	# Footstep grass rustle + limb animation
	var moving := move_vec.length_squared() > 0.02
	if moving and jump_height <= 0.02:
		_footstep_timer -= delta
		if _footstep_timer <= 0.0:
			_footstep_timer = 0.28 if _sprint_timer <= 0.0 else 0.16
			AudioSynth.play_footstep()
			if _vfx != null and randf() < 0.45:
				_vfx.spawn_burst(position + Vector3(0, 0.1, 0), Color("#b9d66b"), 2, 1.6, 5.5, 0.55)

	_animate_limbs(delta, moving)


func _animate_limbs(delta: float, moving: bool) -> void:
	if jump_height > 0.08:
		_left_leg.rotation.x = 0.45
		_right_leg.rotation.x = -0.35
		_scarf_tail.rotation.x = 0.65
	elif moving:
		_walk_phase += delta * 11.5
		var sw := sin(_walk_phase) * 0.68
		_left_leg.rotation.x = sw
		_right_leg.rotation.x = -sw
		_torso.position.y = 0.52 + absf(cos(_walk_phase)) * 0.05
		_scarf_tail.rotation.x = 0.55 + sin(_walk_phase * 2.0) * 0.16
	else:
		_walk_phase += delta * 2.4
		_left_leg.rotation.x = lerpf(_left_leg.rotation.x, 0.0, minf(1.0, delta * 10.0))
		_right_leg.rotation.x = lerpf(_right_leg.rotation.x, 0.0, minf(1.0, delta * 10.0))
		_torso.position.y = 0.52 + sin(_walk_phase) * 0.018
		_scarf_tail.rotation.x = 0.25 + sin(_walk_phase) * 0.08

	if GameState.active_slot == 2:
		# Aiming bow pose: left arm extended holding bow, right arm drawing string!
		_left_arm.rotation.x = -1.25
		_right_arm.rotation.x = -1.15 if _is_charging else -0.55
	elif _swing_timer > 0.0:
		var p := 1.0 - (_swing_timer / 0.2)
		_right_arm.rotation.x = -1.85 + p * 2.45
		_left_arm.rotation.x = 0.25
	else:
		var sw := sin(_walk_phase) * (0.55 if moving else 0.05)
		_left_arm.rotation.x = -sw
		_right_arm.rotation.x = sw - 0.12


func _perform_primary_attack() -> void:
	if GameState.active_slot == 2:
		# Fast straight wind-trail arrow (default kiting weapon!)
		_attack_cd = 0.34
		var base_dmg := float(GameState.get_base_atk()) * randf_range(0.95, 1.12)
		var crit := randf() < 0.16
		if crit:
			base_dmg *= 1.55
		_fire_arrow(aim_dir, base_dmg, 5.2, 30.0, 1, 0.0, crit, Color("#d8ff6e"), 1.0)
		AudioSynth.play_bow_shoot(false)
		return

	# Melee slash / gather swing (Sword / Axe / Pickaxe)
	_attack_cd = 0.38
	_swing_timer = 0.2
	AudioSynth.play_sword_swing()
	var slash_col := Color("#ffffff") if GameState.active_slot == 1 else Color("#ffe59e")
	if _vfx != null:
		_vfx.spawn_slash_arc(position + Vector3(0, 0.95, 0), aim_dir, slash_col, 2.2, false)

	var hit_center := position + aim_dir * 1.45
	if _enemies_provider.is_valid():
		var base_dmg := float(GameState.get_base_atk()) * (1.2 if GameState.active_slot == 1 else 0.85)
		for e in _enemies_provider.call():
			if is_instance_valid(e) and e.alive:
				var d := Vector2(e.position.x - hit_center.x, e.position.z - hit_center.z).length()
				if d <= float(e.hit_radius) + 1.55:
					var crit := randf() < 0.18
					e.take_hit(base_dmg * (1.55 if crit else 1.0), aim_dir * 8.5, crit)

	# Check gatherable resource nodes (berry bushes, branches, iron ore!)
	if _world != null and (GameState.active_slot == 3 or GameState.active_slot == 4 or GameState.active_slot == 1):
		var res := _world.hit_gather_node(hit_center, 2.0, GameState.active_slot)
		if bool(res.get("hit", false)):
			AudioSynth.play_hit_bee()
			if _vfx != null:
				_vfx.spawn_burst((res["pos"] as Vector3) + Vector3(0, 0.6, 0), Color("#d4e675"), 7, 3.2)
			if bool(res.get("destroyed", false)) and _spawn_drop_cb.is_valid():
				_spawn_drop_cb.call(res["pos"], String(res["item"]), 1)


func _release_charged_shot() -> void:
	var ratio := clampf(_charge_time / 0.65, 0.0, 1.0)
	_is_charging = false
	_charge_time = 0.0
	_charge_ring.visible = false
	if ratio < 0.25:
		_perform_primary_attack()
		return
	_attack_cd = 0.42
	var dmg := float(GameState.get_base_atk()) * lerpf(1.25, 1.85, ratio)
	var crit := ratio >= 0.95 or randf() < 0.25
	if crit:
		dmg *= 1.45
	_fire_arrow(aim_dir, dmg, 10.5, 34.0, 2, 0.0, crit, Color("#ffe866"), 1.35)
	AudioSynth.play_bow_shoot(true)


func _cast_multishot() -> void:
	if not GameState.can_cast_skill("Q", 12.0):
		if not GameState.is_skill_unlocked("Q"):
			GameState.toast_requested.emit("技能未解锁：多重箭 (Q)", "按 N 打开天赋树消耗 1 天赋点解锁", Color(0.95, 0.82, 0.42))
		return
	GameState.consume_skill("Q", 12.0, 5.0)
	AudioSynth.play_bow_shoot(true)
	var dmg := float(GameState.get_base_atk()) * 1.1
	for deg in [-14.0, 0.0, 14.0]:
		var dir := aim_dir.rotated(Vector3.UP, deg_to_rad(deg))
		_fire_arrow(dir, dmg, 6.5, 31.0, 2, 0.0, false, Color("#b8ff66"), 1.15)


func _cast_backflip_shot() -> void:
	if not GameState.can_cast_skill("E", 10.0):
		if not GameState.is_skill_unlocked("E"):
			GameState.toast_requested.emit("技能未解锁：后跃射击 (E)", "按 N 打开天赋树解锁守林分支", Color(0.95, 0.82, 0.42))
		return
	GameState.consume_skill("E", 10.0, 6.0)
	AudioSynth.play_jump()
	AudioSynth.play_bow_shoot(false)
	_jump_vel = 7.8 * GameState.get_jump_mult()
	jump_height = maxf(jump_height, 0.05)
	_was_airborne = true
	_backflip_vel = -aim_dir * 13.5
	_backflip_timer = 0.26
	var dmg := float(GameState.get_base_atk()) * 1.15
	_fire_arrow(aim_dir, dmg, 7.5, 30.0, 1, 3.5, false, Color("#7ef2ff"), 1.2)


func _cast_nature_heal() -> void:
	if not GameState.can_cast_skill("G", 18.0):
		if not GameState.is_skill_unlocked("G"):
			GameState.toast_requested.emit("技能未解锁：自然愈合 (G)", "按 N 打开天赋树解锁守林分支", Color(0.95, 0.82, 0.42))
		return
	GameState.consume_skill("G", 18.0, 16.0)
	AudioSynth.play_heal()
	_heal_aura_timer = 5.0
	_heal_tick_timer = 0.05
	GameState.toast_requested.emit("展开自然愈合结界", "持续 5 秒回复生命并轻击退近身敌人", Color(0.55, 0.94, 0.62))


func _cast_piercing_sun() -> void:
	if not GameState.can_cast_skill("R", 25.0):
		if not GameState.is_skill_unlocked("R"):
			GameState.toast_requested.emit("技能未解锁：贯日蓄力箭 (R)", "按 N 打开天赋树解锁游侠终极天赋", Color(0.95, 0.82, 0.42))
		return
	GameState.consume_skill("R", 25.0, 12.0)
	AudioSynth.play_bow_shoot(true)
	var dmg := float(GameState.get_base_atk()) * 2.4
	_fire_arrow(aim_dir, dmg, 13.0, 38.0, 8, 0.0, true, Color("#ffdf4d"), 1.75)


func _fire_arrow(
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
	if _spawn_arrow_cb.is_valid():
		var origin := position + Vector3(0, jump_height + 1.0, 0) + dir * 0.7
		_spawn_arrow_cb.call(origin, dir, dmg, kb, spd, pierce, slow_sec, crit, col, scl)
