class_name EnemyActor
extends Node3D

## 3D Cartoon Ghibli Enemies:
## - Lv.1 草甸史莱姆 (passive/retaliate translucent turquoise jelly dome)
## - Lv.2 野蜂 (active aggro + red diamond '!' + hive group aggro + winged lunge slash)
## - Lv.3 精英蜂王 (mini-boss with red ground charge telegraph!)

signal damaged(world_pos: Vector3, amount: int, is_crit: bool, elem_relation: String, atk_element: String)
signal died(enemy: EnemyActor, world_pos: Vector3, xp_gain: int, gold_gain: int, drops: Array)
signal alerted(enemy: EnemyActor)

var kind: String = "meadow_slime"
var display_name: String = "草甸史莱姆"
var enemy_level: int = 1
var hive_group: String = ""
var element: String = "none"
var is_boss: bool = false

var max_hp: float = 45.0
var hp: float = 45.0
var atk: float = 8.0
var move_speed: float = 2.6
var hit_radius: float = 0.72
var aggro_radius: float = 5.2
var is_active_aggro: bool = false
var hover_height: float = 0.0

var home_pos: Vector3 = Vector3.ZERO
var alive: bool = true
var is_aggro: bool = false
var alert_icon_timer: float = 0.0
var respawn_timer: float = 0.0

var _vel: Vector3 = Vector3.ZERO
var _knock_vel: Vector3 = Vector3.ZERO
var _hit_flash_timer: float = 0.0
var _stagger_timer: float = 0.0
var _slow_timer: float = 0.0
var _attack_cd: float = 0.0
var _wander_timer: float = 0.0
var _wander_dir: Vector3 = Vector3.ZERO
var _anim_phase: float = 0.0
var _charge_windup: float = 0.0
var _charge_dash: float = 0.0
var _charge_dir: Vector3 = Vector3.FORWARD
var _charge_cd: float = 4.0

var _visual: Node3D
var _shadow: MeshInstance3D
var _wing_l: Node3D
var _wing_r: Node3D
var _flash_mats: Array[ShaderMaterial] = []
var _vfx: VfxSpawner
var _hive_notify_cb: Callable
var _player_hit_cb: Callable


func setup(
	enemy_kind: String,
	spawn_xz: Vector2,
	vfx: VfxSpawner,
	hive_id: String,
	hive_notify_cb: Callable,
	player_hit_cb: Callable
) -> void:
	kind = enemy_kind
	hive_group = hive_id
	_vfx = vfx
	_hive_notify_cb = hive_notify_cb
	_player_hit_cb = player_hit_cb
	_anim_phase = randf_range(0.0, TAU)
	element = "none"
	is_boss = false

	match kind:
		"meadow_slime":
			display_name = "草甸史莱姆"
			enemy_level = 1
			max_hp = 45.0
			atk = 8.0
			move_speed = 2.55
			hit_radius = 0.72
			aggro_radius = 5.0
			is_active_aggro = false
			hover_height = 0.0
		"wild_bee":
			display_name = "野蜂"
			enemy_level = 2
			max_hp = 65.0
			atk = 13.0
			move_speed = 5.1
			hit_radius = 0.76
			aggro_radius = 11.5
			is_active_aggro = true
			hover_height = 1.25
		"hornet_queen":
			display_name = "精英蜂王"
			enemy_level = 3
			is_boss = true
			max_hp = 200.0
			atk = 20.0
			move_speed = 4.6
			hit_radius = 1.15
			aggro_radius = 13.5
			is_active_aggro = true
			hover_height = 1.55
		_:
			# Load v0.6.0+ elemental monsters & bosses seamlessly from GameState.MONSTER_DB!
			if GameState.MONSTER_DB.has(kind):
				var cfg: Dictionary = GameState.MONSTER_DB[kind]
				var st: Dictionary = cfg.get("stats", {})
				display_name = String(cfg.get("name", kind))
				enemy_level = int(cfg.get("level", 4))
				is_boss = bool(cfg.get("is_boss", false))
				element = String(cfg.get("element", "none"))
				max_hp = float(st.get("max_hp", 100.0))
				atk = float(st.get("atk", 16.0))
				move_speed = float(st.get("move_speed", 3.4))
				aggro_radius = float(st.get("aggro_range", 10.0))
				hit_radius = 1.35 if is_boss else 0.78
				is_active_aggro = true
				hover_height = 1.35 if element == "wind" else 0.0

	hp = max_hp
	home_pos = Vector3(spawn_xz.x, WorldMath.get_height(spawn_xz.x, spawn_xz.y), spawn_xz.y)
	position = home_pos
	_build_3d_model()


func _build_3d_model() -> void:
	_visual = Node3D.new()
	add_child(_visual)

	if kind == "meadow_slime" or (kind != "wild_bee" and kind != "hornet_queen" and hover_height <= 0.1):
		var scl := 1.45 if is_boss else 1.0
		_shadow = StyleFactory.make_drop_shadow(0.68 * scl, 0.56 * scl)
		add_child(_shadow)

		var base_col := Color("#47d4a5") if kind == "meadow_slime" else GameState.get_element_color(element, Color("#47d4a5"))
		var jelly_mat := StyleFactory.make_translucent_mat(base_col, 0.78)
		var core_mat := StyleFactory.make_cel_mat(base_col.darkened(0.42), 0.3)
		var eye_mat := StyleFactory.make_cel_mat(Color("#142622"), 0.05)
		var gloss_mat := StandardMaterial3D.new()
		gloss_mat.albedo_color = Color(1, 1, 1, 0.8)
		gloss_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gloss_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mats.append_array([jelly_mat, core_mat])

		var body_root := Node3D.new()
		body_root.scale = Vector3.ONE * scl
		_visual.add_child(body_root)

		# Inner jelly nucleus
		var core := SphereMesh.new()
		core.radius = 0.28; core.height = 0.44; core.radial_segments = 8; core.rings = 4
		StyleFactory.add_mesh(body_root, core, core_mat, Vector3(0, 0.34, 0), Vector3.ZERO, Vector3.ONE, false)

		# Rounded bouncy translucent outer dome
		var dome := SphereMesh.new()
		dome.radius = 0.62; dome.height = 0.96; dome.radial_segments = 12; dome.rings = 6
		StyleFactory.add_mesh(body_root, dome, jelly_mat, Vector3(0, 0.42, 0), Vector3.ZERO, Vector3(1.08, 0.84, 1.08))

		# Cute eyes facing +Z
		var eye := SphereMesh.new()
		eye.radius = 0.085; eye.height = 0.17; eye.radial_segments = 6; eye.rings = 4
		StyleFactory.add_mesh(body_root, eye, eye_mat, Vector3(-0.2, 0.44, 0.56), Vector3.ZERO, Vector3.ONE, false)
		StyleFactory.add_mesh(body_root, eye, eye_mat, Vector3(0.2, 0.44, 0.56), Vector3.ZERO, Vector3.ONE, false)
		var glint := SphereMesh.new()
		glint.radius = 0.09; glint.height = 0.12
		StyleFactory.add_mesh(body_root, glint, gloss_mat, Vector3(-0.24, 0.66, 0.32), Vector3.ZERO, Vector3(1.4, 0.8, 0.8), false)
		return

	# Wild Bee, Elite Hornet Queen, or Airborne Elemental Spirit/Boss
	var scl := 1.22 if (kind == "hornet_queen" or is_boss) else 0.72
	_shadow = StyleFactory.make_drop_shadow(0.62 * scl, 0.52 * scl)
	add_child(_shadow)

	var body_col := Color("#e89a2c") if kind == "wild_bee" else (Color("#d96b27") if kind == "hornet_queen" else GameState.get_element_color(element, Color("#5eead4")))
	var amber_mat := StyleFactory.make_cel_mat(body_col, 0.28)
	var stripe_mat := StyleFactory.make_cel_mat(Color("#38261a"), 0.1)
	var eye_mat := StyleFactory.make_cel_mat(Color("#1f1714"), 0.25)
	var wing_mat := StyleFactory.make_translucent_mat(Color("#eaf7ff"), 0.58)
	_flash_mats.append_array([amber_mat, stripe_mat])

	var body_root := Node3D.new()
	body_root.scale = Vector3.ONE * scl
	_visual.add_child(body_root)

	# Striped abdomen (-Z) + thorax + head (+Z)
	var ab := SphereMesh.new()
	ab.radius = 0.36; ab.height = 0.92; ab.radial_segments = 10; ab.rings = 6
	StyleFactory.add_mesh(body_root, ab, amber_mat, Vector3(0, 0.0, -0.22), Vector3(84, 0, 0))

	var band := CylinderMesh.new()
	band.top_radius = 0.365; band.bottom_radius = 0.365; band.height = 0.13; band.radial_segments = 10
	StyleFactory.add_mesh(body_root, band, stripe_mat, Vector3(0, 0.02, -0.14), Vector3(84, 0, 0))
	StyleFactory.add_mesh(body_root, band, stripe_mat, Vector3(0, -0.02, -0.38), Vector3(84, 0, 0))

	# Sharp dark stinger
	var stg := CylinderMesh.new()
	stg.top_radius = 0.01; stg.bottom_radius = 0.11; stg.height = 0.34; stg.radial_segments = 6
	StyleFactory.add_mesh(body_root, stg, stripe_mat, Vector3(0, -0.08, -0.76), Vector3(-98, 0, 0))

	# Head + fierce compound eyes + antennae
	var head := SphereMesh.new()
	head.radius = 0.26; head.height = 0.48; head.radial_segments = 8; head.rings = 5
	StyleFactory.add_mesh(body_root, head, amber_mat, Vector3(0, 0.1, 0.34))
	var eye := SphereMesh.new()
	eye.radius = 0.095; eye.height = 0.16; eye.radial_segments = 6; eye.rings = 4
	StyleFactory.add_mesh(body_root, eye, eye_mat, Vector3(-0.15, 0.14, 0.52), Vector3.ZERO, Vector3.ONE, false)
	StyleFactory.add_mesh(body_root, eye, eye_mat, Vector3(0.15, 0.14, 0.52), Vector3.ZERO, Vector3.ONE, false)

	# Royal gold crown for Bosses
	if kind == "hornet_queen" or is_boss:
		var crown_mat := StyleFactory.make_cel_mat(Color("#ffd84d"), 0.5, 0.35)
		var cr := CylinderMesh.new()
		cr.top_radius = 0.22; cr.bottom_radius = 0.16; cr.height = 0.18; cr.radial_segments = 6
		StyleFactory.add_mesh(body_root, cr, crown_mat, Vector3(0, 0.38, 0.32))

	# Flapping translucent wings
	_wing_l = Node3D.new()
	_wing_l.position = Vector3(-0.18, 0.26, 0.05)
	_wing_r = Node3D.new()
	_wing_r.position = Vector3(0.18, 0.26, 0.05)
	var wm := BoxMesh.new()
	wm.size = Vector3(0.62, 0.03, 0.32)
	StyleFactory.add_mesh(_wing_l, wm, wing_mat, Vector3(-0.3, 0, -0.05), Vector3(0, 15, 0), Vector3.ONE, false)
	StyleFactory.add_mesh(_wing_r, wm, wing_mat, Vector3(0.3, 0, -0.05), Vector3(0, -15, 0), Vector3.ONE, false)
	body_root.add_child(_wing_l)
	body_root.add_child(_wing_r)


func get_hud_anchor() -> Vector3:
	return position + Vector3(0.0, hover_height + (1.85 if (kind == "hornet_queen" or is_boss) else 1.25), 0.0)


func trigger_aggro(propagate_hive: bool = true) -> void:
	if not alive or is_aggro:
		return
	is_aggro = true
	alert_icon_timer = 2.6
	GameState.active_aggro_count += 1
	if is_active_aggro:
		AudioSynth.play_alert()
		GameState.trigger_first_alert_tutorial()
	alerted.emit(self)
	if propagate_hive and hive_group != "" and _hive_notify_cb.is_valid():
		_hive_notify_cb.call(hive_group, self)


func _clear_aggro() -> void:
	if is_aggro:
		is_aggro = false
		GameState.active_aggro_count = maxi(0, GameState.active_aggro_count - 1)


func take_hit(amount: float, knock_vec: Vector3, is_crit: bool, slow_sec: float = 0.0, attack_element: String = "none") -> void:
	if not alive:
		return
	var elem_info := GameState.get_element_damage_info(attack_element, element)
	var mult := float(elem_info["mult"])
	var relation := String(elem_info["relation"])
	var dmg := maxi(1, roundi(amount * mult))
	hp = maxf(0.0, hp - float(dmg))
	_hit_flash_timer = 0.085
	_stagger_timer = 0.14
	_knock_vel = Vector3(knock_vec.x, 0.0, knock_vec.z)
	if slow_sec > 0.0:
		_slow_timer = maxf(_slow_timer, slow_sec)

	for m in _flash_mats:
		m.set_shader_parameter("hit_flash", 1.0)
	_visual.scale = Vector3(1.24, 0.78, 1.24)

	if kind == "meadow_slime" or hover_height <= 0.1:
		AudioSynth.play_hit_slime()
	else:
		AudioSynth.play_hit_bee()

	trigger_aggro(true)
	damaged.emit(get_hud_anchor(), dmg, is_crit, relation, attack_element)

	if hp <= 0.0:
		_die()


func _die() -> void:
	alive = false
	_clear_aggro()
	visible = false
	respawn_timer = 26.0 if not is_boss else 48.0

	if _vfx != null:
		var pop_col := Color("#5ef0ba") if kind == "meadow_slime" else (Color("#ffbb42") if element == "none" else GameState.get_element_color(element, Color("#ffbb42")))
		_vfx.spawn_burst(position + Vector3(0, hover_height + 0.5, 0), pop_col, 14, 5.4, 9.0, 1.05)

	var bonus := GameState.get_drop_rate_bonus()
	var drops: Array = []
	var xp_gain := 14
	var gold_gain := 2

	if kind == "meadow_slime":
		xp_gain = 14
		gold_gain = 2
		if randf() < (0.65 + bonus):
			drops.append({"id": "slime_gel", "count": 1})
	elif kind == "wild_bee":
		xp_gain = 20
		gold_gain = 2
		if randf() < (0.70 + bonus):
			drops.append({"id": "bee_stinger", "count": 1})
		if randf() < (0.25 + bonus):
			drops.append({"id": "bee_crystal", "count": 1})
	elif kind == "hornet_queen":
		xp_gain = 60
		gold_gain = 14
		drops.append({"id": "bee_crystal", "count": 1})
		drops.append({"id": "bee_stinger", "count": 2})
	elif GameState.MONSTER_DB.has(kind):
		var rew: Dictionary = (GameState.MONSTER_DB[kind] as Dictionary).get("rewards", {})
		xp_gain = int(rew.get("exp", 30))
		gold_gain = int(rew.get("gold", 5))
		for d_v in rew.get("drops", []):
			if typeof(d_v) != TYPE_DICTIONARY:
				continue
			var d_entry: Dictionary = d_v as Dictionary
			var ch := float(d_entry.get("chance", 1.0))
			if ch >= 1.0 or randf() < (ch + bonus):
				var lo := int(d_entry.get("min", 1))
				var hi := maxi(lo, int(d_entry.get("max", lo)))
				drops.append({"id": String(d_entry.get("item_id", "")), "count": randi_range(lo, hi)})

	died.emit(self, position, xp_gain, gold_gain, drops)


func update_enemy(delta: float, player_pos: Vector3, player_jump_h: float) -> void:
	if not alive:
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			alive = true
			hp = max_hp
			position = home_pos
			_knock_vel = Vector3.ZERO
			_charge_windup = 0.0
			_charge_dash = 0.0
			visible = true
		return

	_anim_phase += delta
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_slow_timer = maxf(0.0, _slow_timer - delta)
	alert_icon_timer = maxf(0.0, alert_icon_timer - delta)

	# 0.08s crisp white hit flash recovery + elastic squash restore
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
		if _hit_flash_timer == 0.0:
			for m in _flash_mats:
				m.set_shader_parameter("hit_flash", 0.0)
	_visual.scale = _visual.scale.lerp(Vector3.ONE, minf(1.0, delta * 14.0))

	# Decay knockback
	_knock_vel = _knock_vel.lerp(Vector3.ZERO, minf(1.0, delta * 9.0))
	var dist_player := Vector2(player_pos.x - position.x, player_pos.z - position.z).length()
	var dist_home := Vector2(home_pos.x - position.x, home_pos.z - position.z).length()

	# Town is a safe sanctuary — de-aggro if player retreats into town or far from home
	if WorldMath.is_in_town(player_pos.x, player_pos.z) or dist_home > 24.0:
		if is_aggro:
			_clear_aggro()

	# Check aggro trigger
	if not is_aggro and not WorldMath.is_in_town(player_pos.x, player_pos.z):
		if dist_player <= aggro_radius:
			trigger_aggro(true)

	var desired_vel := Vector3.ZERO
	var speed_mult := 0.55 if _slow_timer > 0.0 else 1.0

	if _stagger_timer > 0.0:
		_stagger_timer -= delta
	elif _charge_windup > 0.0:
		_charge_windup -= delta
		_visual.rotation.y = atan2(_charge_dir.x, _charge_dir.z)
		if _charge_windup <= 0.0:
			_charge_dash = 0.48
			AudioSynth.play_sword_swing()
	elif _charge_dash > 0.0:
		_charge_dash -= delta
		desired_vel = _charge_dir * 17.0
	elif is_aggro:
		var to_p := Vector3(player_pos.x - position.x, 0.0, player_pos.z - position.z)
		if to_p.length() > 0.1:
			var dir := to_p.normalized()
			desired_vel = dir * move_speed * speed_mult
			_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(dir.x, dir.z), minf(1.0, delta * 10.0))

			# Elite Hornet Queen telegraphed charge dash!
			if kind == "hornet_queen":
				_charge_cd -= delta
				if _charge_cd <= 0.0 and dist_player < 11.5 and dist_player > 3.2:
					_charge_cd = 5.6
					_charge_dir = dir
					_charge_windup = 0.95
					if _vfx != null:
						_vfx.spawn_charge_telegraph(position, dir, 11.0, 2.3, 0.95)
	else:
		# Peaceful meadow wander around home
		_wander_timer -= delta
		if _wander_timer <= 0.0:
			_wander_timer = randf_range(1.6, 3.2)
			if dist_home > 5.0:
				var back := Vector3(home_pos.x - position.x, 0.0, home_pos.z - position.z).normalized()
				_wander_dir = back
			else:
				var a := randf_range(0.0, TAU)
				_wander_dir = Vector3(cos(a), 0.0, sin(a))
		desired_vel = _wander_dir * (move_speed * 0.36)
		if desired_vel.length() > 0.1:
			_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(desired_vel.x, desired_vel.z), minf(1.0, delta * 5.0))

	_vel = desired_vel + _knock_vel
	var next_x := clampf(position.x + _vel.x * delta, -54.0, 54.0)
	var next_z := clampf(position.z + _vel.z * delta, -54.0, 54.0)
	if not WorldMath.is_in_town(next_x, next_z):
		position.x = next_x
		position.z = next_z
	position.y = WorldMath.get_height(position.x, position.z)

	# Visual hover/hop + wing flap animation + drop shadow scaling
	if kind == "meadow_slime":
		var hop_speed := 7.2 if is_aggro else 3.4
		var hop := maxf(0.0, sin(_anim_phase * hop_speed)) * (0.42 if is_aggro else 0.16)
		_visual.position.y = hop
		var sh := maxf(0.6, 1.0 - hop * 0.45)
		_shadow.scale = Vector3(sh, 1.0, sh)
	else:
		var bob := sin(_anim_phase * 5.8) * 0.18
		_visual.position.y = hover_height + bob
		var flap := sin(_anim_phase * 42.0) * 38.0
		if _wing_l != null and _wing_r != null:
			_wing_l.rotation_degrees.z = flap + 12.0
			_wing_r.rotation_degrees.z = -flap - 12.0
		var sh := clampf(0.88 - bob * 0.25, 0.68, 1.0)
		_shadow.scale = Vector3(sh, 1.0, sh)

	# Melee / swoop stinger attack check (jumping over slime avoids ground bump!)
	var strike_range := hit_radius + 0.65
	if is_aggro and _attack_cd <= 0.0 and dist_player <= strike_range:
		var vertical_ok := true
		if kind == "meadow_slime" and player_jump_h > 0.95:
			vertical_ok = false
		if vertical_ok:
			_attack_cd = 1.15 if kind != "wild_bee" else 0.95
			var push := Vector3(player_pos.x - position.x, 0.0, player_pos.z - position.z).normalized()
			if kind != "meadow_slime" and _vfx != null:
				# Crisp white diagonal sting slash effect matching GDD!
				_vfx.spawn_slash_arc(player_pos + Vector3(0, 1.0, 0), -push, Color("#ffffff"), 1.35, true)
			if _player_hit_cb.is_valid():
				_player_hit_cb.call(atk, push)
