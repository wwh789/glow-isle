class_name VfxSpawner
extends Node3D

## Lightweight 3D combat, wind-burst, dust, slash arc, healing aura, and boss telegraph effects.

var _particles: Array[Dictionary] = []
var _slashes: Array[Dictionary] = []
var _telegraphs: Array[Dictionary] = []
var _box_mesh: BoxMesh


func _ready() -> void:
	_box_mesh = BoxMesh.new()
	_box_mesh.size = Vector3(0.16, 0.16, 0.16)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	for i in range(_particles.size() - 1, -1, -1):
		var p := _particles[i]
		p["age"] = float(p["age"]) + dt
		var max_life: float = p["life"]
		var node: MeshInstance3D = p["node"]
		if float(p["age"]) >= max_life or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_particles.remove_at(i)
			continue
		var vel: Vector3 = p["vel"]
		vel.y -= float(p["gravity"]) * dt
		p["vel"] = vel
		node.position += vel * dt
		node.rotation += Vector3(dt * 5.0, dt * 6.0, 0.0)
		var f := float(p["age"]) / max_life
		var sc := lerpf(float(p["s0"]), 0.04, f)
		node.scale = Vector3.ONE * sc

	for i in range(_slashes.size() - 1, -1, -1):
		var s := _slashes[i]
		s["age"] = float(s["age"]) + dt
		var node: Node3D = s["node"]
		if float(s["age"]) >= float(s["life"]) or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_slashes.remove_at(i)
			continue
		var f := float(s["age"]) / float(s["life"])
		var s0 := float(s.get("s0", 0.75))
		var s1 := float(s.get("s1", 1.35))
		node.scale = Vector3.ONE * lerpf(s0, s1, f)
		var mat: StandardMaterial3D = s["mat"]
		mat.albedo_color.a = (1.0 - f) * float(s.get("a0", 0.9))

	for i in range(_telegraphs.size() - 1, -1, -1):
		var t := _telegraphs[i]
		t["age"] = float(t["age"]) + dt
		var node: MeshInstance3D = t["node"]
		if float(t["age"]) >= float(t["life"]) or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_telegraphs.remove_at(i)
			continue
		var f := float(t["age"]) / float(t["life"])
		var mat: StandardMaterial3D = t["mat"]
		mat.albedo_color.a = 0.22 + sin(f * PI * 6.0) * 0.14 + f * 0.25


func spawn_burst(pos: Vector3, color: Color, count: int = 8, speed: float = 4.2, gravity: float = 10.0, scale_init: float = 0.9) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.9
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	for i in count:
		var mi := MeshInstance3D.new()
		mi.mesh = _box_mesh
		mi.material_override = mat
		mi.position = pos
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		var a := float(i) * TAU / float(maxi(1, count)) + randf_range(-0.35, 0.35)
		var sp := speed * randf_range(0.55, 1.2)
		var vel := Vector3(cos(a) * sp, randf_range(1.4, 3.6), sin(a) * sp)
		_particles.append({
			"node": mi,
			"vel": vel,
			"gravity": gravity,
			"age": 0.0,
			"life": randf_range(0.24, 0.48),
			"s0": scale_init * randf_range(0.7, 1.25)
		})


func spawn_dust(pos: Vector3, count: int = 5) -> void:
	spawn_burst(pos + Vector3(0, 0.12, 0), Color("#ebe2c8"), count, 2.2, 4.5, 0.85)


func spawn_slash_arc(pos: Vector3, dir: Vector3, color: Color = Color("#f4fff2"), radius: float = 1.65, diagonal: bool = false) -> void:
	var pivot := Node3D.new()
	pivot.position = pos
	var flat_dir := Vector3(dir.x, 0.0, dir.z).normalized()
	if flat_dir.length_squared() > 0.001:
		pivot.rotation.y = atan2(flat_dir.x, flat_dir.z)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.7
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mesh := BoxMesh.new()
	mesh.size = Vector3(radius * 1.45, 0.09, 0.24)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = Vector3(0, 0, radius * 0.65)
	if diagonal:
		mi.rotation_degrees = Vector3(0, 0, 34)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	add_child(pivot)

	_slashes.append({"node": pivot, "mat": mat, "age": 0.0, "life": 0.18})


func spawn_heal_aura(pos: Vector3, radius: float = 2.6) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.14
	torus.outer_radius = radius
	torus.rings = 24
	torus.ring_segments = 6
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.58, 0.96, 0.65, 0.82)
	mat.emission_enabled = true
	mat.emission = Color("#8ef59c")
	mat.emission_energy_multiplier = 1.5
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = mat
	ring.position = pos + Vector3(0, 0.16, 0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	_slashes.append({"node": ring, "mat": mat, "age": 0.0, "life": 0.55})


func spawn_shockwave_ring(pos: Vector3, radius: float, color: Color = Color("#ffcf66"), duration: float = 0.36) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.15, radius - 0.22)
	torus.outer_radius = radius
	torus.rings = 28
	torus.ring_segments = 6
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.92)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = mat
	ring.position = pos + Vector3(0, 0.16, 0)
	ring.scale = Vector3.ONE * 0.35
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	_slashes.append({"node": ring, "mat": mat, "age": 0.0, "life": duration, "s0": 0.35, "s1": 1.35, "a0": 0.92})


func spawn_charge_telegraph(pos: Vector3, dir: Vector3, length: float = 11.0, width: float = 2.3, duration: float = 0.95) -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(width, length)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.24, 0.22, 0.35)
	mat.emission_enabled = true
	mat.emission = Color("#ff3b30")
	mat.emission_energy_multiplier = 1.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = mat
	var flat_dir := Vector3(dir.x, 0.0, dir.z).normalized()
	mi.position = pos + flat_dir * (length * 0.5)
	mi.position.y = WorldMath.get_height(mi.position.x, mi.position.z) + 0.12
	mi.rotation.y = atan2(flat_dir.x, flat_dir.z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_telegraphs.append({"node": mi, "mat": mat, "age": 0.0, "life": duration})
