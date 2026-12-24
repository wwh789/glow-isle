class_name LootDrop
extends Node3D

## Glowing parabolic loot drop with automatic magnetic pickup & capsule nameplate anchor.

var item_id: String = "slime_gel"
var count: int = 1
var collected: bool = false
var fetched_by_pet: bool = false

var _vel: Vector3 = Vector3.ZERO
var _age: float = 0.0
var _visual: Node3D
var _shadow: MeshInstance3D
var _halo: MeshInstance3D


func setup(spawn_pos: Vector3, id: String, qty: int = 1) -> void:
	item_id = id
	count = qty
	position = spawn_pos + Vector3(0, 0.5, 0)
	var ang := randf_range(0.0, TAU)
	var sp := randf_range(1.8, 3.4)
	_vel = Vector3(cos(ang) * sp, randf_range(4.2, 5.8), sin(ang) * sp)

	_shadow = StyleFactory.make_drop_shadow(0.36, 0.28)
	add_child(_shadow)

	_visual = Node3D.new()
	var item_info: Dictionary = GameState.ITEM_DB.get(id, {"color": Color("#ffe580")})
	var col: Color = item_info.get("color", Color("#ffe580"))

	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 0.95
	mat.roughness = 0.28

	if id == "bee_crystal":
		var cry := CylinderMesh.new()
		cry.top_radius = 0.02; cry.bottom_radius = 0.2; cry.height = 0.52; cry.radial_segments = 6
		StyleFactory.add_mesh(_visual, cry, mat, Vector3(0, 0.28, 0), Vector3(12, 0, 14), Vector3.ONE, false)
	elif id == "bee_stinger":
		var stg := CylinderMesh.new()
		stg.top_radius = 0.01; stg.bottom_radius = 0.12; stg.height = 0.48; stg.radial_segments = 5
		StyleFactory.add_mesh(_visual, stg, mat, Vector3(0, 0.24, 0), Vector3(0, 0, 48), Vector3.ONE, false)
	else:
		var orb := SphereMesh.new()
		orb.radius = 0.22; orb.height = 0.36; orb.radial_segments = 7; orb.rings = 4
		StyleFactory.add_mesh(_visual, orb, mat, Vector3(0, 0.22, 0), Vector3.ZERO, Vector3(1.1, 0.85, 1.1), false)

	# Ground glow halo ring so drops catch the eye in tall grass
	var halo := TorusMesh.new()
	halo.inner_radius = 0.24
	halo.outer_radius = 0.36
	halo.rings = 14
	halo.ring_segments = 5
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(col.r, col.g, col.b, 0.72)
	hmat.emission_enabled = true
	hmat.emission = col
	hmat.emission_energy_multiplier = 1.4
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo = StyleFactory.add_mesh(self, halo, hmat, Vector3(0, 0.09, 0), Vector3.ZERO, Vector3.ONE, false)

	add_child(_visual)


func get_display_label() -> String:
	var info: Dictionary = GameState.ITEM_DB.get(item_id, {"name": item_id})
	return "%s x%d" % [String(info["name"]), count]


func get_label_world_pos() -> Vector3:
	return position + Vector3(0, 1.05, 0)


func is_ready_for_pet() -> bool:
	return not collected and not fetched_by_pet and _age > 0.22


func collect_now() -> bool:
	if collected:
		return false
	collected = true
	GameState.add_item(item_id, count, true)
	AudioSynth.play_pickup()
	queue_free()
	return true


func update_drop(delta: float, player_pos: Vector3) -> bool:
	if collected:
		return true
	_age += delta

	if fetched_by_pet:
		_visual.rotation.y += delta * 4.5
		_visual.position.y = 0.02
		_visual.scale = Vector3.ONE * 0.68
		if _shadow != null:
			_shadow.visible = false
		if _halo != null:
			_halo.visible = false
		return false
	_visual.scale = Vector3.ONE
	if _shadow != null:
		_shadow.visible = true
	if _halo != null:
		_halo.visible = true

	# Parabolic bounce onto rolling ground / arch bridge deck
	var ground_y := WorldMath.get_walk_height(position.x, position.z)
	if position.y > ground_y + 0.02 or _vel.y > 0.0:
		_vel.y -= 15.0 * delta
		position += _vel * delta
		if position.y <= ground_y:
			position.y = ground_y
			_vel.x *= 0.45
			_vel.z *= 0.45
			_vel.y = absf(_vel.y) * 0.35 if absf(_vel.y) > 1.4 else 0.0
	else:
		position.y = ground_y

	_visual.rotation.y += delta * 2.5
	_visual.position.y = 0.14 + sin(_age * 4.2) * 0.08
	_shadow.position.y = 0.05

	# Magnetic pickup toward player (automatically expands when Wind-Bell Fox is deployed!)
	if _age > 0.35:
		var flat_dist := Vector2(player_pos.x - position.x, player_pos.z - position.z).length()
		var mag_r := GameState.get_pickup_radius()
		if flat_dist < mag_r:
			var pull_dir := (player_pos + Vector3(0, 0.5, 0) - position).normalized()
			position += pull_dir * (11.5 * delta)
		if flat_dist < 0.85:
			collect_now()
			return true
	return false
