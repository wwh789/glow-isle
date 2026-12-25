class_name PetCompanion
extends Node3D

## 3D Ghibli Wind-Bell Fox Cub companion (幼年风铃狐):
## - Visible beside the Central Mossy Well from game start (feed 2 forest berries to adopt)
## - Follows hero smoothly across rolling terrain & wood-stone arch bridges via WorldMath.get_walk_height()
## - Actively darts out to pick up nearby LootDrops in its mouth and carries them back to the hero!

enum Mode { WILD_AT_WELL, RESTING, FOLLOWING, FETCHING_OUT, FETCHING_RETURN }

const WELL_POS_XZ := Vector2(46.8, -64.2)
const FOLLOW_SPEED := 6.8
const FETCH_SPEED := 9.2

var mode: int = Mode.WILD_AT_WELL
var pet_id: String = GameState.PET_WIND_FOX_ID
var fetch_target: LootDrop = null
var capture_freeze: bool = false

var _visual: Node3D
var _head_pivot: Node3D
var _ear_l: Node3D
var _ear_r: Node3D
var _tail_pivot: Node3D
var _bell_pivot: Node3D
var _mouth_anchor: Node3D
var _legs: Array[Node3D] = []

var _yaw: float = 0.85
var _anim_t: float = 0.0
var _run_cycle: float = 0.0
var _happy_hop: float = 0.0
var _fetch_timer: float = 0.0
var _is_moving: bool = false
var _on_fetched_cb: Callable = Callable()


func _ready() -> void:
	name = "PetWindFox"
	_build_fox_mesh()
	_place_at_well()


func setup(on_fetched_cb: Callable = Callable()) -> void:
	_on_fetched_cb = on_fetched_cb
	sync_with_game_state(Vector3(WELL_POS_XZ.x, WorldMath.get_walk_height(WELL_POS_XZ.x, WELL_POS_XZ.y), WELL_POS_XZ.y), false)


func _place_at_well() -> void:
	var wy := WorldMath.get_walk_height(WELL_POS_XZ.x, WELL_POS_XZ.y)
	position = Vector3(WELL_POS_XZ.x, wy, WELL_POS_XZ.y)
	_yaw = 0.72
	if _visual != null:
		_visual.rotation.y = _yaw


func _release_fetch_target() -> void:
	if fetch_target != null and is_instance_valid(fetch_target):
		fetch_target.fetched_by_pet = false
	fetch_target = null


var _celebrate_mode: bool = false


func trigger_happy_reaction(celebrate: bool = false) -> void:
	_celebrate_mode = celebrate
	_happy_hop = 0.85 if celebrate else 0.42


func get_mouth_world_pos() -> Vector3:
	if _mouth_anchor != null and is_inside_tree():
		return _mouth_anchor.global_position
	return global_position + Vector3(sin(_yaw) * 0.48, 0.46, cos(_yaw) * 0.48)


func sync_with_game_state(player_pos: Vector3, snap_to_player: bool = false) -> void:
	if not GameState.has_pet(pet_id):
		_release_fetch_target()
		mode = Mode.WILD_AT_WELL
		visible = true
		_place_at_well()
		return

	if not GameState.is_pet_deployed():
		_release_fetch_target()
		mode = Mode.RESTING
		visible = false
		return

	visible = true
	var prev_mode := mode
	if prev_mode == Mode.WILD_AT_WELL or prev_mode == Mode.RESTING or snap_to_player:
		_release_fetch_target()
		mode = Mode.FOLLOWING
		var dist_xz := Vector2(position.x - player_pos.x, position.z - player_pos.z).length()
		if snap_to_player or dist_xz > 14.0 or prev_mode == Mode.RESTING:
			var target_xz := Vector2(player_pos.x + 1.45, player_pos.z + 1.15)
			position = Vector3(target_xz.x, WorldMath.get_walk_height(target_xz.x, target_xz.y), target_xz.y)


func step_pet(delta: float, player_pos: Vector3, player_aim: Vector3, drops: Array, blocked: bool = false) -> void:
	if capture_freeze:
		return
	_anim_t += delta
	if _happy_hop > 0.0:
		_happy_hop = maxf(0.0, _happy_hop - delta)

	# Keep mode strictly synchronized with GameState
	if not GameState.has_pet(pet_id):
		if mode != Mode.WILD_AT_WELL:
			sync_with_game_state(player_pos, false)
	elif not GameState.is_pet_deployed():
		if mode != Mode.RESTING:
			sync_with_game_state(player_pos, false)
		return
	elif mode == Mode.WILD_AT_WELL or mode == Mode.RESTING:
		sync_with_game_state(player_pos, false)

	_is_moving = false

	if mode == Mode.WILD_AT_WELL:
		position.y = WorldMath.get_walk_height(position.x, position.z)
		var to_p := Vector2(player_pos.x - position.x, player_pos.z - position.z)
		if to_p.length() < 8.5 and to_p.length_squared() > 0.01:
			var want_yaw := atan2(to_p.x, to_p.y)
			_yaw = lerp_angle(_yaw, want_yaw, minf(1.0, delta * 5.0))
		_animate_fox(delta)
		return

	if blocked:
		_animate_fox(delta)
		return

	var player_xz := Vector2(player_pos.x, player_pos.z)
	var pet_xz := Vector2(position.x, position.z)
	var fetch_r := GameState.get_pet_fetch_radius()

	match mode:
		Mode.FOLLOWING:
			# Check for nearby fetchable LootDrop first!
			var best_drop := _find_nearest_fetch_drop(player_xz, fetch_r, drops)
			if best_drop != null:
				fetch_target = best_drop
				mode = Mode.FETCHING_OUT
				_fetch_timer = 0.0
			else:
				var aim_xz := Vector2(player_aim.x, player_aim.z)
				if aim_xz.length_squared() < 0.01:
					aim_xz = Vector2(0.0, -1.0)
				else:
					aim_xz = aim_xz.normalized()
				var right_xz := Vector2(-aim_xz.y, aim_xz.x)
				var goal_xz := player_xz + right_xz * 1.15 - aim_xz * 1.25
				var dist_hero := pet_xz.distance_to(player_xz)
				if dist_hero > 18.0:
					pet_xz = goal_xz
					position = Vector3(pet_xz.x, WorldMath.get_walk_height(pet_xz.x, pet_xz.y), pet_xz.y)
				else:
					var diff := goal_xz - pet_xz
					var d := diff.length()
					if d > 0.55:
						var spd := FOLLOW_SPEED * (1.28 if d > 4.5 else 1.0)
						var step_len := minf(d, spd * delta)
						var dir := diff / d
						pet_xz += dir * step_len
						position = Vector3(pet_xz.x, WorldMath.get_walk_height(pet_xz.x, pet_xz.y), pet_xz.y)
						_yaw = lerp_angle(_yaw, atan2(dir.x, dir.y), minf(1.0, delta * 11.0))
						_is_moving = true
					else:
						position.y = WorldMath.get_walk_height(position.x, position.z)
						_yaw = lerp_angle(_yaw, atan2(aim_xz.x, aim_xz.y), minf(1.0, delta * 4.5))

		Mode.FETCHING_OUT:
			_fetch_timer += delta
			if fetch_target == null or not is_instance_valid(fetch_target) or fetch_target.collected:
				_release_fetch_target()
				mode = Mode.FOLLOWING
			else:
				var drop_xz := Vector2(fetch_target.position.x, fetch_target.position.z)
				if drop_xz.distance_to(player_xz) > fetch_r + 5.0 or _fetch_timer > 4.5:
					_release_fetch_target()
					mode = Mode.FOLLOWING
				else:
					var diff := drop_xz - pet_xz
					var d := diff.length()
					if d <= 0.85:
						fetch_target.fetched_by_pet = true
						mode = Mode.FETCHING_RETURN
						_fetch_timer = 0.0
						_happy_hop = 0.24
					else:
						var dir := diff / d
						pet_xz += dir * minf(d, FETCH_SPEED * delta)
						position = Vector3(pet_xz.x, WorldMath.get_walk_height(pet_xz.x, pet_xz.y), pet_xz.y)
						_yaw = lerp_angle(_yaw, atan2(dir.x, dir.y), minf(1.0, delta * 14.0))
						_is_moving = true

		Mode.FETCHING_RETURN:
			_fetch_timer += delta
			if fetch_target == null or not is_instance_valid(fetch_target) or fetch_target.collected:
				_release_fetch_target()
				mode = Mode.FOLLOWING
			else:
				var diff := player_xz - pet_xz
				var d := diff.length()
				if d > 0.05:
					var dir := diff / d
					pet_xz += dir * minf(d, FETCH_SPEED * delta)
					position = Vector3(pet_xz.x, WorldMath.get_walk_height(pet_xz.x, pet_xz.y), pet_xz.y)
					_yaw = lerp_angle(_yaw, atan2(dir.x, dir.y), minf(1.0, delta * 14.0))
					_is_moving = true
				else:
					position.y = WorldMath.get_walk_height(position.x, position.z)

				# Carry the glowing LootDrop right in the fox's mouth!
				fetch_target.position = get_mouth_world_pos()

				if pet_xz.distance_to(player_xz) <= 1.45 or _fetch_timer >= 2.2:
					var iid := fetch_target.item_id
					var cnt := fetch_target.count
					var delivered := fetch_target.collect_now()
					fetch_target = null
					mode = Mode.FOLLOWING
					_happy_hop = 0.34
					if delivered and _on_fetched_cb.is_valid():
						_on_fetched_cb.call(iid, cnt, position + Vector3(0.0, 1.05, 0.0))

	_animate_fox(delta)


func _find_nearest_fetch_drop(player_xz: Vector2, fetch_r: float, drops: Array) -> LootDrop:
	var best: LootDrop = null
	var best_d := fetch_r
	for d_v in drops:
		if not is_instance_valid(d_v) or not (d_v is LootDrop):
			continue
		var d: LootDrop = d_v as LootDrop
		if not d.is_ready_for_pet():
			continue
		var d_xz := Vector2(d.position.x, d.position.z)
		var dist := d_xz.distance_to(player_xz)
		if dist <= best_d and dist >= 0.75:
			best_d = dist
			best = d
	return best


func _animate_fox(delta: float) -> void:
	if _visual == null:
		return
	_visual.rotation.y = _yaw

	var hop_y := 0.0
	if _happy_hop > 0.0:
		if _celebrate_mode:
			var t := clampf(1.0 - _happy_hop / 0.85, 0.0, 1.0)
			hop_y += absf(sin(t * PI * 2.0)) * 0.40
		else:
			hop_y += sin((_happy_hop / 0.42) * PI) * 0.28

	if _is_moving:
		_run_cycle += delta * (15.5 if mode != Mode.FOLLOWING else 12.5)
		var stride := sin(_run_cycle)
		hop_y += absf(stride) * 0.09
		_visual.position.y = hop_y
		_visual.rotation.x = 0.08 + sin(_run_cycle * 2.0) * 0.04
		if _legs.size() == 4:
			_legs[0].rotation.x = stride * 0.68
			_legs[1].rotation.x = -stride * 0.68
			_legs[2].rotation.x = -stride * 0.62
			_legs[3].rotation.x = stride * 0.62
		if _tail_pivot != null:
			_tail_pivot.rotation.y = sin(_run_cycle * 0.9) * 0.42
			_tail_pivot.rotation.x = 0.25 + cos(_run_cycle) * 0.12
		if _bell_pivot != null:
			_bell_pivot.rotation.z = sin(_run_cycle * 1.4) * 0.35
	else:
		_visual.position.y = hop_y + sin(_anim_t * 3.2) * 0.018
		_visual.rotation.x = 0.0
		for leg in _legs:
			leg.rotation.x = lerpf(leg.rotation.x, 0.0, minf(1.0, delta * 10.0))
		if _tail_pivot != null:
			var wag_spd := 9.5 if _happy_hop > 0.0 else 4.2
			var wag_amp := 0.52 if _happy_hop > 0.0 else 0.28
			_tail_pivot.rotation.y = sin(_anim_t * wag_spd) * wag_amp
			_tail_pivot.rotation.x = 0.32 + sin(_anim_t * 2.4) * 0.06
		if _bell_pivot != null:
			_bell_pivot.rotation.z = sin(_anim_t * 4.5) * 0.12

	if _head_pivot != null:
		_head_pivot.rotation.z = sin(_anim_t * 1.9) * 0.07
		_head_pivot.rotation.x = -0.06 if mode == Mode.FETCHING_RETURN else sin(_anim_t * 2.6) * 0.04
	if _ear_l != null and _ear_r != null:
		var twitch := sin(_anim_t * 5.2) * 0.06
		_ear_l.rotation.z = 0.24 + twitch
		_ear_r.rotation.z = -0.24 - twitch * 0.7


func _build_fox_mesh() -> void:
	add_child(StyleFactory.make_drop_shadow(0.46, 0.36))

	_visual = Node3D.new()
	add_child(_visual)

	var fur_orange := StyleFactory.make_cel_mat(Color("#f09b4e"), 0.26)
	var fur_cream := StyleFactory.make_cel_mat(Color("#fff6e3"), 0.20)
	var ear_inner := StyleFactory.make_cel_mat(Color("#f2b8b5"), 0.16)
	var wind_teal := StyleFactory.make_cel_mat(Color("#5eead4"), 0.34, 0.35)
	var dark_eye := StyleFactory.make_cel_mat(Color("#241c17"), 0.10, 0.20)
	var glint_white := StyleFactory.make_cel_mat(Color("#ffffff"), 0.45, 0.15)
	var bell_mat := StandardMaterial3D.new()
	bell_mat.albedo_color = Color("#ffd95e")
	bell_mat.emission_enabled = true
	bell_mat.emission = Color("#ffcc44")
	bell_mat.emission_energy_multiplier = 0.85
	bell_mat.roughness = 0.25

	# Plump fox torso + fluffy cream chest tuft
	var body_m := CapsuleMesh.new(); body_m.radius = 0.175; body_m.height = 0.56; body_m.radial_segments = 10; body_m.rings = 5
	StyleFactory.add_mesh(_visual, body_m, fur_orange, Vector3(0.0, 0.34, 0.0), Vector3(90, 0, 0), Vector3(1.0, 1.0, 0.94))
	var chest_m := SphereMesh.new(); chest_m.radius = 0.165; chest_m.height = 0.30; chest_m.radial_segments = 10; chest_m.rings = 5
	StyleFactory.add_mesh(_visual, chest_m, fur_cream, Vector3(0.0, 0.33, 0.17), Vector3.ZERO, Vector3(1.0, 1.04, 0.95))

	# 4 articulated nimble fox legs with snowy paws
	_legs.clear()
	var leg_offsets := [
		Vector3(-0.105, 0.24, 0.16),
		Vector3(0.105, 0.24, 0.16),
		Vector3(-0.105, 0.24, -0.17),
		Vector3(0.105, 0.24, -0.17)
	]
	var leg_m := CapsuleMesh.new(); leg_m.radius = 0.048; leg_m.height = 0.24; leg_m.radial_segments = 8; leg_m.rings = 3
	var paw_m := SphereMesh.new(); paw_m.radius = 0.055; paw_m.height = 0.08; paw_m.radial_segments = 7; paw_m.rings = 3
	for lo in leg_offsets:
		var leg_p := Node3D.new()
		leg_p.position = lo
		StyleFactory.add_mesh(leg_p, leg_m, fur_orange, Vector3(0.0, -0.10, 0.0))
		StyleFactory.add_mesh(leg_p, paw_m, fur_cream, Vector3(0.0, -0.21, 0.02))
		_visual.add_child(leg_p)
		_legs.append(leg_p)

	# Teal Wind Ribbon Collar + Glowing Golden Wind-Bell
	var collar_m := TorusMesh.new(); collar_m.inner_radius = 0.12; collar_m.outer_radius = 0.165; collar_m.rings = 14; collar_m.ring_segments = 6
	StyleFactory.add_mesh(_visual, collar_m, wind_teal, Vector3(0.0, 0.44, 0.21), Vector3(68, 0, 0))
	_bell_pivot = Node3D.new()
	_bell_pivot.position = Vector3(0.0, 0.36, 0.31)
	var bell_m := SphereMesh.new(); bell_m.radius = 0.062; bell_m.height = 0.12; bell_m.radial_segments = 8; bell_m.rings = 5
	StyleFactory.add_mesh(_bell_pivot, bell_m, bell_mat, Vector3(0.0, -0.04, 0.0), Vector3.ZERO, Vector3.ONE, false)
	_visual.add_child(_bell_pivot)

	# Articulated Head + Snout + Big Expressive Ears with Teal Wind Tips
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 0.52, 0.25)
	_visual.add_child(_head_pivot)

	var head_m := SphereMesh.new(); head_m.radius = 0.19; head_m.height = 0.34; head_m.radial_segments = 10; head_m.rings = 6
	StyleFactory.add_mesh(_head_pivot, head_m, fur_orange, Vector3(0.0, 0.05, 0.0), Vector3.ZERO, Vector3(1.10, 0.96, 1.04))
	var cheek_m := SphereMesh.new(); cheek_m.radius = 0.13; cheek_m.height = 0.18; cheek_m.radial_segments = 8; cheek_m.rings = 4
	StyleFactory.add_mesh(_head_pivot, cheek_m, fur_cream, Vector3(-0.08, -0.01, 0.09), Vector3.ZERO, Vector3(1.0, 0.85, 0.9))
	StyleFactory.add_mesh(_head_pivot, cheek_m, fur_cream, Vector3(0.08, -0.01, 0.09), Vector3.ZERO, Vector3(1.0, 0.85, 0.9))

	var snout_m := CylinderMesh.new(); snout_m.top_radius = 0.035; snout_m.bottom_radius = 0.10; snout_m.height = 0.20; snout_m.radial_segments = 8
	StyleFactory.add_mesh(_head_pivot, snout_m, fur_cream, Vector3(0.0, 0.00, 0.20), Vector3(92, 0, 0))
	var nose_m := SphereMesh.new(); nose_m.radius = 0.032; nose_m.height = 0.05; nose_m.radial_segments = 6; nose_m.rings = 3
	StyleFactory.add_mesh(_head_pivot, nose_m, dark_eye, Vector3(0.0, 0.01, 0.295), Vector3.ZERO, Vector3.ONE, false)

	# Sparkling Eyes
	var eye_m := SphereMesh.new(); eye_m.radius = 0.034; eye_m.height = 0.068; eye_m.radial_segments = 7; eye_m.rings = 4
	var glint_m := SphereMesh.new(); glint_m.radius = 0.012; glint_m.height = 0.024; glint_m.radial_segments = 5; glint_m.rings = 2
	for sx in [-1.0, 1.0]:
		StyleFactory.add_mesh(_head_pivot, eye_m, dark_eye, Vector3(sx * 0.085, 0.065, 0.155), Vector3.ZERO, Vector3.ONE, false)
		StyleFactory.add_mesh(_head_pivot, glint_m, glint_white, Vector3(sx * 0.078, 0.078, 0.184), Vector3.ZERO, Vector3.ONE, false)

	# Big Pointed Fox Ears with Wind-Teal Accent Tips
	var ear_m := CylinderMesh.new(); ear_m.top_radius = 0.015; ear_m.bottom_radius = 0.085; ear_m.height = 0.26; ear_m.radial_segments = 6
	var ear_in_m := CylinderMesh.new(); ear_in_m.top_radius = 0.01; ear_in_m.bottom_radius = 0.052; ear_in_m.height = 0.18; ear_in_m.radial_segments = 6
	var ear_tip_m := CylinderMesh.new(); ear_tip_m.top_radius = 0.01; ear_tip_m.bottom_radius = 0.036; ear_tip_m.height = 0.09; ear_tip_m.radial_segments = 6

	_ear_l = Node3D.new()
	_ear_l.position = Vector3(-0.11, 0.17, -0.01)
	StyleFactory.add_mesh(_ear_l, ear_m, fur_orange, Vector3(0.0, 0.11, 0.0))
	StyleFactory.add_mesh(_ear_l, ear_in_m, ear_inner, Vector3(0.0, 0.09, 0.026), Vector3.ZERO, Vector3.ONE, false)
	StyleFactory.add_mesh(_ear_l, ear_tip_m, wind_teal, Vector3(0.0, 0.22, 0.0), Vector3.ZERO, Vector3.ONE, false)
	_head_pivot.add_child(_ear_l)

	_ear_r = Node3D.new()
	_ear_r.position = Vector3(0.11, 0.17, -0.01)
	StyleFactory.add_mesh(_ear_r, ear_m, fur_orange, Vector3(0.0, 0.11, 0.0))
	StyleFactory.add_mesh(_ear_r, ear_in_m, ear_inner, Vector3(0.0, 0.09, 0.026), Vector3.ZERO, Vector3.ONE, false)
	StyleFactory.add_mesh(_ear_r, ear_tip_m, wind_teal, Vector3(0.0, 0.22, 0.0), Vector3.ZERO, Vector3.ONE, false)
	_head_pivot.add_child(_ear_r)

	# Mouth carry anchor for fetching LootDrops visually
	_mouth_anchor = Node3D.new()
	_mouth_anchor.position = Vector3(0.0, -0.02, 0.34)
	_head_pivot.add_child(_mouth_anchor)

	# Signature Oversized Fluffy Tail with Cream Tip & Wind-Teal Ribbon!
	_tail_pivot = Node3D.new()
	_tail_pivot.position = Vector3(0.0, 0.36, -0.25)
	_visual.add_child(_tail_pivot)
	var tail_base_m := CapsuleMesh.new(); tail_base_m.radius = 0.135; tail_base_m.height = 0.56; tail_base_m.radial_segments = 9; tail_base_m.rings = 4
	StyleFactory.add_mesh(_tail_pivot, tail_base_m, fur_orange, Vector3(0.0, 0.12, -0.24), Vector3(62, 0, 0), Vector3(1.05, 1.0, 1.05))
	var tail_tip_m := CylinderMesh.new(); tail_tip_m.top_radius = 0.025; tail_tip_m.bottom_radius = 0.13; tail_tip_m.height = 0.26; tail_tip_m.radial_segments = 8
	StyleFactory.add_mesh(_tail_pivot, tail_tip_m, fur_cream, Vector3(0.0, 0.24, -0.50), Vector3(-62, 0, 0))
	var tail_band_m := TorusMesh.new(); tail_band_m.inner_radius = 0.09; tail_band_m.outer_radius = 0.125; tail_band_m.rings = 10; tail_band_m.ring_segments = 5
	StyleFactory.add_mesh(_tail_pivot, tail_band_m, wind_teal, Vector3(0.0, 0.06, -0.10), Vector3(62, 0, 0))
