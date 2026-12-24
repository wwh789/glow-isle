class_name WindArrow
extends Node3D

## High-speed glowing lime-gold wind arrow, sword crescent wave, and boomerang throwing axe.
## Uses PhysicsServer3D raycasting for realistic obstacle collision (embedding arrows into wood,
## stone, and foliage with surface-matched particles, quiver, and audio) and segment-swept enemy hits.

const SOLID_MASK := 1 << 3 # Layer 4 = SolidObstacle
const ARROW_OBSTACLE_MASK := (1 << 3) | (1 << 4) # Layer 4 + Layer 5 (JumpableHedge)

var proj_kind: String = "arrow" # "arrow" | "sword_wave" | "boomerang_axe"
var attack_element: String = "none"
var direction: Vector3 = Vector3.FORWARD
var speed: float = 28.0
var damage: float = 16.0
var knockback: float = 5.5
var pierce_left: int = 1
var slow_duration: float = 0.0
var is_crit: bool = false
var trail_color: Color = Color("#d8ff6e")
var life: float = 1.4
var is_stuck: bool = false
var stuck_surface: String = ""

var _hit_ids: Dictionary = {}
var _trail_timer: float = 0.0
var _stuck_timer: float = 0.0
var _quiver_timer: float = 0.0
var _prev_pos: Vector3 = Vector3.ZERO
var _jump_offset: float = 0.0
var _visual_root: Node3D
var _ribbon_mesh: MeshInstance3D
var _tip_mesh: MeshInstance3D
var _shaft_mat: StandardMaterial3D
var _return_target: Node3D = null
var _returning: bool = false
var _flight_age: float = 0.0
var _vfx: VfxSpawner
var _enemies_provider: Callable


func setup(
	start_pos: Vector3,
	dir: Vector3,
	dmg: float,
	kb: float,
	spd: float,
	pierce: int,
	slow_sec: float,
	crit: bool,
	col: Color,
	vfx: VfxSpawner,
	enemies_provider: Callable,
	scale_mult: float = 1.0,
	kind: String = "arrow",
	return_target: Node3D = null,
	atk_elem: String = "none"
) -> void:
	proj_kind = kind
	attack_element = atk_elem
	_return_target = return_target
	direction = Vector3(dir.x, 0.0, dir.z).normalized()
	if direction.length_squared() < 0.001:
		direction = Vector3.FORWARD

	_prev_pos = start_pos
	_jump_offset = maxf(0.0, start_pos.y - (WorldMath.get_height(start_pos.x, start_pos.z) + 0.68))
	position = start_pos + direction * 0.28

	damage = dmg
	knockback = kb
	speed = spd
	pierce_left = pierce
	slow_duration = slow_sec
	is_crit = crit
	trail_color = col
	_vfx = vfx
	_enemies_provider = enemies_provider
	if proj_kind == "boomerang_axe":
		life = 2.6
	elif proj_kind == "sword_wave":
		life = 0.85

	rotation.y = atan2(direction.x, direction.z)
	scale = Vector3.ONE * scale_mult

	_visual_root = Node3D.new()
	add_child(_visual_root)
	_build_projectile_mesh()


func _build_projectile_mesh() -> void:
	if proj_kind == "sword_wave":
		_build_sword_wave_mesh()
		return
	elif proj_kind == "boomerang_axe":
		_build_boomerang_axe_mesh()
		return

	_shaft_mat = StandardMaterial3D.new()
	_shaft_mat.albedo_color = Color("#f6e7c0")
	_shaft_mat.emission_enabled = true
	_shaft_mat.emission = trail_color
	_shaft_mat.emission_energy_multiplier = 1.45
	_shaft_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.042
	shaft.bottom_radius = 0.042
	shaft.height = 1.05
	shaft.radial_segments = 6
	StyleFactory.add_mesh(_visual_root, shaft, _shaft_mat, Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE, false)

	var tip_mat := StandardMaterial3D.new()
	tip_mat.albedo_color = Color("#d8e4f0")
	tip_mat.emission_enabled = true
	tip_mat.emission = trail_color
	tip_mat.emission_energy_multiplier = 1.2
	tip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var tip := CylinderMesh.new()
	tip.top_radius = 0.005
	tip.bottom_radius = 0.105
	tip.height = 0.28
	tip.radial_segments = 4
	_tip_mesh = StyleFactory.add_mesh(_visual_root, tip, tip_mat, Vector3(0, 0, 0.62), Vector3(90, 0, 0), Vector3.ONE, false)

	# Crisp white cross-fletching feathers so embedded arrows look unmistakable!
	var fletch_mat := StandardMaterial3D.new()
	fletch_mat.albedo_color = Color("#ffffff")
	fletch_mat.emission_enabled = true
	fletch_mat.emission = trail_color
	fletch_mat.emission_energy_multiplier = 0.35
	fletch_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var fletch := BoxMesh.new()
	fletch.size = Vector3(0.24, 0.025, 0.26)
	StyleFactory.add_mesh(_visual_root, fletch, fletch_mat, Vector3(0, 0, -0.42), Vector3.ZERO, Vector3.ONE, false)
	StyleFactory.add_mesh(_visual_root, fletch, fletch_mat, Vector3(0, 0, -0.42), Vector3(0, 0, 90), Vector3.ONE, false)

	# Glowing wind-ribbon streak directly behind arrow (hidden on embed!)
	var ribbon_mat := StandardMaterial3D.new()
	ribbon_mat.albedo_color = Color(trail_color.r, trail_color.g, trail_color.b, 0.65)
	ribbon_mat.emission_enabled = true
	ribbon_mat.emission = trail_color
	ribbon_mat.emission_energy_multiplier = 2.0
	ribbon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ribbon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ribbon := BoxMesh.new()
	ribbon.size = Vector3(0.16, 0.04, 1.35)
	_ribbon_mesh = StyleFactory.add_mesh(_visual_root, ribbon, ribbon_mat, Vector3(0, 0, -0.78), Vector3.ZERO, Vector3.ONE, false)


func _build_sword_wave_mesh() -> void:
	var wave_mat := StandardMaterial3D.new()
	wave_mat.albedo_color = Color(trail_color.r, trail_color.g, trail_color.b, 0.90)
	wave_mat.emission_enabled = true
	wave_mat.emission = trail_color
	wave_mat.emission_energy_multiplier = 2.4
	wave_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wave_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var center_seg := BoxMesh.new()
	center_seg.size = Vector3(1.25, 0.14, 0.34)
	StyleFactory.add_mesh(_visual_root, center_seg, wave_mat, Vector3(0, 0, 0.25), Vector3.ZERO, Vector3.ONE, false)

	var side_seg := BoxMesh.new()
	side_seg.size = Vector3(0.95, 0.11, 0.26)
	StyleFactory.add_mesh(_visual_root, side_seg, wave_mat, Vector3(-0.92, 0, -0.10), Vector3(0, 34, 0), Vector3.ONE, false)
	StyleFactory.add_mesh(_visual_root, side_seg, wave_mat, Vector3(0.92, 0, -0.10), Vector3(0, -34, 0), Vector3.ONE, false)

	var tail_mat := StandardMaterial3D.new()
	tail_mat.albedo_color = Color(trail_color.r, trail_color.g, trail_color.b, 0.38)
	tail_mat.emission_enabled = true
	tail_mat.emission = trail_color
	tail_mat.emission_energy_multiplier = 1.6
	tail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var tail := BoxMesh.new()
	tail.size = Vector3(1.85, 0.05, 0.90)
	_ribbon_mesh = StyleFactory.add_mesh(_visual_root, tail, tail_mat, Vector3(0, -0.02, -0.45), Vector3.ZERO, Vector3.ONE, false)


func _build_boomerang_axe_mesh() -> void:
	var wood_mat := StyleFactory.make_cel_mat(Color("#8c5c34"), 0.18)
	var steel_mat := StyleFactory.make_cel_mat(Color("#e2edf8"), 0.48, 0.25)
	var dark_mat := StyleFactory.make_cel_mat(Color("#5f6b7d"), 0.25)

	var handle := CylinderMesh.new()
	handle.top_radius = 0.045; handle.bottom_radius = 0.05; handle.height = 1.05; handle.radial_segments = 8
	StyleFactory.add_mesh(_visual_root, handle, wood_mat, Vector3.ZERO, Vector3(0, 0, 90), Vector3.ONE, false)

	var collar := BoxMesh.new(); collar.size = Vector3(0.18, 0.12, 0.16)
	StyleFactory.add_mesh(_visual_root, collar, dark_mat, Vector3(0.38, 0.0, 0.0), Vector3.ZERO, Vector3.ONE, false)

	var blade := BoxMesh.new(); blade.size = Vector3(0.32, 0.08, 0.42)
	StyleFactory.add_mesh(_visual_root, blade, steel_mat, Vector3(0.38, 0.0, 0.22), Vector3.ZERO, Vector3.ONE, false)

	var edge := PrismMesh.new(); edge.size = Vector3(0.46, 0.16, 0.06)
	StyleFactory.add_mesh(_visual_root, edge, steel_mat, Vector3(0.38, 0.0, 0.46), Vector3(0, 90, -90), Vector3.ONE, false)

	# Glowing amber spin halo ring
	var halo_mat := StandardMaterial3D.new()
	halo_mat.albedo_color = Color(trail_color.r, trail_color.g, trail_color.b, 0.58)
	halo_mat.emission_enabled = true
	halo_mat.emission = trail_color
	halo_mat.emission_energy_multiplier = 2.0
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var torus := TorusMesh.new()
	torus.inner_radius = 0.62; torus.outer_radius = 0.72; torus.rings = 20; torus.ring_segments = 5
	_ribbon_mesh = StyleFactory.add_mesh(_visual_root, torus, halo_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)


func _physics_process(delta: float) -> void:
	if is_stuck:
		_stuck_timer -= delta
		if _quiver_timer > 0.0:
			_quiver_timer = maxf(0.0, _quiver_timer - delta)
			var env := _quiver_timer / 0.28
			var wob := sin(_quiver_timer * 68.0) * env * 0.14
			_visual_root.rotation.x = wob
			_visual_root.rotation.z = wob * 0.6
		else:
			_visual_root.rotation = Vector3.ZERO

		if _stuck_timer <= 0.45:
			var shrink := clampf(_stuck_timer / 0.45, 0.02, 1.0)
			_visual_root.scale = Vector3.ONE * shrink
		if _stuck_timer <= 0.0:
			queue_free()
		return

	life -= delta
	_flight_age += delta
	if life <= 0.0:
		queue_free()
		return

	# Boomerang axe reversal & home-in steering
	if proj_kind == "boomerang_axe":
		_visual_root.rotation.y += delta * 22.0
		if not _returning and _flight_age >= 0.48:
			_returning = true
			_hit_ids.clear()
			damage *= 0.88
		if _returning and is_instance_valid(_return_target):
			var home := _return_target.position + Vector3(0.0, 0.9, 0.0)
			var to_home := Vector3(home.x - position.x, 0.0, home.z - position.z)
			if to_home.length() <= 1.15:
				queue_free()
				return
			direction = to_home.normalized()
			rotation.y = atan2(direction.x, direction.z)

	# Compute next swept position along rolling terrain + jump arc decay
	var next_pos := _prev_pos + direction * speed * delta
	_jump_offset = maxf(0.0, _jump_offset - delta * 0.85)
	next_pos.y = WorldMath.get_height(next_pos.x, next_pos.z) + 0.68 + _jump_offset

	# Emit trail particles while airborne
	_trail_timer -= delta
	if _trail_timer <= 0.0 and _vfx != null:
		_trail_timer = 0.03 if proj_kind == "arrow" else 0.04
		_vfx.spawn_burst(position - direction * 0.35, trail_color, 1, 0.55, 0.2, 0.62)

	# Raycast against solid world obstacles (skip return leg for boomerang axe so it always returns)
	var obs_hit: Dictionary = {}
	if not (proj_kind == "boomerang_axe" and _returning):
		var mask := ARROW_OBSTACLE_MASK if proj_kind == "arrow" else SOLID_MASK
		var space := get_world_3d().direct_space_state
		if space != null:
			var query := PhysicsRayQueryParameters3D.create(_prev_pos, next_pos, mask)
			query.hit_from_inside = true
			query.collide_with_bodies = true
			query.collide_with_areas = false
			obs_hit = space.intersect_ray(query)

	var seg_end: Vector3 = (obs_hit["position"] as Vector3) if not obs_hit.is_empty() else next_pos

	# Swept segment-vs-enemy hit detection (sorted by projection t along _prev_pos -> seg_end)
	# Ensures fast arrows never tunnel past enemies AND enemies behind walls are never hit!
	if _enemies_provider.is_valid():
		var enemies: Array = _enemies_provider.call()
		var a_xz := Vector2(_prev_pos.x, _prev_pos.z)
		var b_xz := Vector2(seg_end.x, seg_end.z)
		var ab := b_xz - a_xz
		var ab_len2 := ab.length_squared()
		var hits: Array[Dictionary] = []

		for e in enemies:
			if not is_instance_valid(e) or not e.alive:
				continue
			var eid: int = e.get_instance_id()
			if _hit_ids.has(eid):
				continue
			var extra_r := 0.95 if proj_kind == "sword_wave" else (0.72 if proj_kind == "boomerang_axe" else 0.45 * scale.x)
			var hit_r: float = float(e.hit_radius) + extra_r
			var e_xz := Vector2(e.position.x, e.position.z)
			var t := 0.0
			if ab_len2 > 0.00001:
				t = clampf((e_xz - a_xz).dot(ab) / ab_len2, 0.0, 1.0)
			var cp := a_xz + ab * t
			if cp.distance_to(e_xz) <= hit_r:
				hits.append({"enemy": e, "eid": eid, "t": t, "pt": _prev_pos.lerp(seg_end, t)})

		if hits.size() > 1:
			hits.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["t"]) < float(y["t"]))

		for h in hits:
			var enemy_obj: EnemyActor = h["enemy"]
			var eid: int = int(h["eid"])
			var h_pt: Vector3 = h["pt"]
			_hit_ids[eid] = true
			enemy_obj.take_hit(damage, direction * knockback, is_crit, slow_duration, attack_element)
			if _vfx != null:
				_vfx.spawn_burst(h_pt, trail_color, 7, 3.8, 7.0, 0.78)
			pierce_left -= 1
			if pierce_left <= 0:
				queue_free()
				return

	# Handle obstacle impact if segment intersected a world collider
	if not obs_hit.is_empty():
		var hit_pos: Vector3 = obs_hit["position"]
		var collider: Object = obs_hit.get("collider", null)
		var surface := "stone"
		if collider != null and collider.has_meta("surface"):
			surface = String(collider.get_meta("surface"))

		if proj_kind == "boomerang_axe":
			if _vfx != null:
				_vfx.spawn_burst(hit_pos, Color("#ffe394"), 6, 3.5, 8.0, 0.65)
			AudioSynth.play_arrow_thud("stone")
			_returning = true
			_hit_ids.clear()
			position = hit_pos - direction * 0.35
			_prev_pos = position
			return
		elif proj_kind == "sword_wave":
			if _vfx != null:
				_vfx.spawn_burst(hit_pos, trail_color, 9, 4.2, 6.0, 0.75)
			AudioSynth.play_arrow_thud(surface)
			queue_free()
			return
		else:
			if surface == "boundary":
				queue_free()
				return
			_embed_into_obstacle(hit_pos, surface)
			return

	position = next_pos
	_prev_pos = next_pos


func _embed_into_obstacle(hit_pos: Vector3, surface: String) -> void:
	is_stuck = true
	stuck_surface = surface
	_stuck_timer = 4.5
	_quiver_timer = 0.28
	position = hit_pos - direction * (0.52 * scale.x)
	if _tip_mesh != null:
		_tip_mesh.visible = false
	if _ribbon_mesh != null:
		_ribbon_mesh.visible = false
	if _shaft_mat != null:
		_shaft_mat.emission_energy_multiplier = 0.20

	var chip_col := Color("#ffe394")
	if surface == "wood":
		chip_col = Color("#c99c66")
	elif surface == "foliage":
		chip_col = Color("#d4e660")
	if _vfx != null:
		_vfx.spawn_burst(hit_pos, chip_col, 7, 3.4, 9.5, 0.62)
	AudioSynth.play_arrow_thud(surface)
