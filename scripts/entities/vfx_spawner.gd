class_name VfxSpawner
extends Node3D

## Lightweight 3D combat VFX: curved animated horizontal/vertical/diagonal blade crescent arcs,
## 360° layered whirlwind cyclone ribbons, stylized jagged ground cleavage fissures, wind bursts,
## dust, healing aura, and boss charge telegraphs.

const SLASH_SHADER := preload("res://shaders/slash_vfx.gdshader")

var _particles: Array[Dictionary] = []
var _slashes: Array[Dictionary] = []
var _shader_arcs: Array[Dictionary] = []
var _telegraphs: Array[Dictionary] = []
var _box_mesh: BoxMesh

var _horiz_crescent_mesh: ArrayMesh = null
var _vert_cleave_mesh: ArrayMesh = null
var _whirlwind_mesh: ArrayMesh = null
var _fissure_spike_mesh: ArrayMesh = null
var _petal_mesh: ArrayMesh = null
var _heart_mesh: ArrayMesh = null


func _ready() -> void:
	_box_mesh = BoxMesh.new()
	_box_mesh.size = Vector3(0.16, 0.16, 0.16)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)

	# 1. Gravity/burst & gentle upward drifting particles (petals, hearts, wind-bell sparkles)
	for i in range(_particles.size() - 1, -1, -1):
		var p := _particles[i]
		var age := float(p["age"]) + dt
		p["age"] = age
		var max_life: float = p["life"]
		var node: MeshInstance3D = p["node"]
		if age >= max_life or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_particles.remove_at(i)
			continue
		var f := age / max_life
		if bool(p.get("drift", false)):
			var sway_amp := float(p.get("sway_amp", 0.65))
			var sway_phase := float(p.get("sway_phase", 0.0))
			var rise_spd := float(p.get("rise_speed", 1.25))
			var base_vel: Vector3 = p["vel"]
			var sway_x := sin(age * 4.5 + sway_phase) * sway_amp
			var sway_z := cos(age * 3.7 + sway_phase) * sway_amp * 0.65
			node.position += Vector3(base_vel.x + sway_x, rise_spd, base_vel.z + sway_z) * dt
			var spin_v: Vector3 = p.get("spin", Vector3(1.8, 2.4, 1.2))
			node.rotation += spin_v * dt
			var s0 := float(p["s0"])
			var sc := s0
			if f < 0.15:
				sc = lerpf(s0 * 0.35, s0, f / 0.15)
			elif f > 0.60:
				sc = lerpf(s0, 0.04, (f - 0.60) / 0.40)
			node.scale = Vector3.ONE * sc
		else:
			var vel: Vector3 = p["vel"]
			vel.y -= float(p["gravity"]) * dt
			p["vel"] = vel
			node.position += vel * dt
			node.rotation += Vector3(dt * 5.0, dt * 6.0, 0.0)
			var sc := lerpf(float(p["s0"]), 0.04, f)
			node.scale = Vector3.ONE * sc

	# 2. Animated shader blade crescents (horizontal slashes, vertical/diagonal chops, whirlwind cyclones!)
	for i in range(_shader_arcs.size() - 1, -1, -1):
		var a := _shader_arcs[i]
		a["age"] = float(a["age"]) + dt
		var node: Node3D = a["node"]
		if float(a["age"]) >= float(a["life"]) or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_shader_arcs.remove_at(i)
			continue
		var f := clampf(float(a["age"]) / float(a["life"]), 0.0, 1.0)
		var prog := lerpf(float(a["p0"]), 1.0, f)
		var mat: ShaderMaterial = a["mat"]
		mat.set_shader_parameter("progress", prog)
		var s0 := float(a["s0"])
		var s1 := float(a["s1"])
		node.scale = Vector3.ONE * lerpf(s0, s1, f)
		var spin_y := float(a["spin_y"])
		if absf(spin_y) > 0.01:
			node.rotation.y += spin_y * dt

	# 3. StandardMaterial rings & multi-material ground fissure decals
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
		var a_fade := 1.0 - f
		if s.has("mats"):
			var mats: Array = s["mats"]
			var a0s: Array = s["a0s"]
			for m_i in mats.size():
				(mats[m_i] as StandardMaterial3D).albedo_color.a = a_fade * float(a0s[m_i])
		else:
			var mat: StandardMaterial3D = s["mat"]
			mat.albedo_color.a = a_fade * float(s.get("a0", 0.9))

	# 4. Boss ground charge telegraphs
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


func _get_horiz_crescent_mesh() -> ArrayMesh:
	if _horiz_crescent_mesh != null:
		return _horiz_crescent_mesh
	# Smooth 156° tapered horizontal blade crescent in XZ plane (center at origin, forward = +Z)
	# UV.x = 0 at +X -> 1 at -X so arc_flip=1 sweeps right-to-left matching sword_a!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 22
	var half_arc := deg_to_rad(78.0)
	var r_outer := 1.0
	var max_width := 0.56
	for i in segs:
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := lerpf(half_arc, -half_arc, u0)
		var a1 := lerpf(half_arc, -half_arc, u1)
		var w0 := max_width * pow(maxf(0.0, sin(u0 * PI)), 0.55)
		var w1 := max_width * pow(maxf(0.0, sin(u1 * PI)), 0.55)
		var ri0 := maxf(0.24, r_outer - w0)
		var ri1 := maxf(0.24, r_outer - w1)

		var o0 := Vector3(sin(a0) * r_outer, 0.0, cos(a0) * r_outer)
		var i0 := Vector3(sin(a0) * ri0, 0.0, cos(a0) * ri0)
		var o1 := Vector3(sin(a1) * r_outer, 0.0, cos(a1) * r_outer)
		var i1 := Vector3(sin(a1) * ri1, 0.0, cos(a1) * ri1)

		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(i0)
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(o0)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(o1)

		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(i0)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(o1)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(i1)
	_horiz_crescent_mesh = st.commit()
	return _horiz_crescent_mesh


func _get_vert_cleave_mesh() -> ArrayMesh:
	if _vert_cleave_mesh != null:
		return _vert_cleave_mesh
	# Upright 3D beveled V-fin vertical overhead-to-ground crescent in the forward YZ plane!
	# Sweeps from HIGH OVERHEAD (+118°, behind/above head) -> FORWARD (+35°) -> DOWN INTO GROUND (-42°).
	# Subtle lateral V-flare (±0.17m inner ridge) makes vertical chops unmistakably readable
	# from ALL 360° aim angles under the 46° slanted camera (including straight North/South!).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 22
	var start_ang := deg_to_rad(118.0)
	var end_ang := deg_to_rad(-42.0)
	var r_outer := 1.0
	var max_width := 0.58

	for side_sign: float in [-1.0, 1.0]:
		for i in segs:
			var u0 := float(i) / float(segs)
			var u1 := float(i + 1) / float(segs)
			var a0 := lerpf(start_ang, end_ang, u0)
			var a1 := lerpf(start_ang, end_ang, u1)
			var t0 := pow(maxf(0.0, sin(u0 * PI)), 0.50)
			var t1 := pow(maxf(0.0, sin(u1 * PI)), 0.50)
			var ri0 := maxf(0.24, r_outer - max_width * t0)
			var ri1 := maxf(0.24, r_outer - max_width * t1)
			var x_in0 := side_sign * 0.17 * t0
			var x_in1 := side_sign * 0.17 * t1

			var o0 := Vector3(0.0, sin(a0) * r_outer, cos(a0) * r_outer)
			var i0 := Vector3(x_in0, sin(a0) * ri0, cos(a0) * ri0)
			var o1 := Vector3(0.0, sin(a1) * r_outer, cos(a1) * r_outer)
			var i1 := Vector3(x_in1, sin(a1) * ri1, cos(a1) * ri1)

			st.set_uv(Vector2(u0, 0.0)); st.add_vertex(i0)
			st.set_uv(Vector2(u0, 1.0)); st.add_vertex(o0)
			st.set_uv(Vector2(u1, 1.0)); st.add_vertex(o1)

			st.set_uv(Vector2(u0, 0.0)); st.add_vertex(i0)
			st.set_uv(Vector2(u1, 1.0)); st.add_vertex(o1)
			st.set_uv(Vector2(u1, 0.0)); st.add_vertex(i1)
	_vert_cleave_mesh = st.commit()
	return _vert_cleave_mesh


func _get_whirlwind_mesh() -> ArrayMesh:
	if _whirlwind_mesh != null:
		return _whirlwind_mesh
	# Wide 300° slightly spiraled spinning cyclone ribbon in XZ plane for Sword Q Whirlwind Slash!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 32
	var total_arc := deg_to_rad(300.0)
	var r_outer := 1.0
	var max_width := 0.44
	for i in segs:
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := u0 * total_arc
		var a1 := u1 * total_arc
		var w0 := max_width * pow(maxf(0.0, sin(u0 * PI)), 0.45)
		var w1 := max_width * pow(maxf(0.0, sin(u1 * PI)), 0.45)
		var ri0 := maxf(0.36, r_outer - w0)
		var ri1 := maxf(0.36, r_outer - w1)
		var y0 := (u0 - 0.5) * 0.16
		var y1 := (u1 - 0.5) * 0.16

		var o0 := Vector3(sin(a0) * r_outer, y0, cos(a0) * r_outer)
		var i0 := Vector3(sin(a0) * ri0, y0 * 0.5, cos(a0) * ri0)
		var o1 := Vector3(sin(a1) * r_outer, y1, cos(a1) * r_outer)
		var i1 := Vector3(sin(a1) * ri1, y1 * 0.5, cos(a1) * ri1)

		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(i0)
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(o0)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(o1)

		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(i0)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(o1)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(i1)
	_whirlwind_mesh = st.commit()
	return _whirlwind_mesh


func _get_fissure_spike_mesh() -> ArrayMesh:
	if _fissure_spike_mesh != null:
		return _fissure_spike_mesh
	# Sharp tapered stylized jagged fissure crack lance lying flat in XZ (origin -> +1.0 Z, pointed tip!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = [
		Vector3(0.0, 0.0, -0.08),
		Vector3(-0.14, 0.0, 0.12),
		Vector3(0.14, 0.0, 0.12),
		Vector3(-0.07, 0.0, 0.48),
		Vector3(0.10, 0.0, 0.44),
		Vector3(-0.04, 0.0, 0.78),
		Vector3(0.03, 0.0, 0.74),
		Vector3(0.0, 0.0, 1.0)
	]
	var tris: Array[int] = [
		0, 2, 1,
		1, 2, 4,
		1, 4, 3,
		3, 4, 6,
		3, 6, 5,
		5, 6, 7
	]
	for idx in tris:
		st.add_vertex(pts[idx])
	_fissure_spike_mesh = st.commit()
	return _fissure_spike_mesh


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


func spawn_slash_arc(
	pos: Vector3,
	dir: Vector3,
	color: Color = Color("#4ad8ff"),
	radius: float = 1.65,
	diagonal: bool = false,
	mode: String = ""
) -> void:
	## Spawns a genuine curved, motion-matched 3D blade crescent:
	## - "horiz_r2l" / "horiz_l2r": curved horizontal sword/wind sweep (forehand / backhand)
	## - "diag_chop": tall upright overhead-to-ground diagonal axe chop (canted -15° from vertical)
	## - "vert_chop": massive upright fiery vertical axe cleave
	## - "vert_slam": pure upright two-hand vertical pickaxe overhead smash
	var eff_mode := mode
	if eff_mode == "":
		eff_mode = "horiz_l2r" if diagonal else "horiz_r2l"

	var pivot := Node3D.new()
	pivot.position = pos
	var flat_dir := Vector3(dir.x, 0.0, dir.z).normalized()
	if flat_dir.length_squared() > 0.001:
		pivot.rotation.y = atan2(flat_dir.x, flat_dir.z)

	var mat := ShaderMaterial.new()
	mat.shader = SLASH_SHADER
	var core_col := color.lerp(Color.WHITE, 0.48)
	mat.set_shader_parameter("core_color", core_col)
	mat.set_shader_parameter("edge_color", color)
	mat.set_shader_parameter("progress", 0.24)
	mat.set_shader_parameter("glow_energy", 1.32 if eff_mode == "vert_chop" else 1.22)
	mat.set_shader_parameter("opacity", 0.94)

	var mi := MeshInstance3D.new()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var dur := 0.23
	var s0 := radius * 0.88
	var s1 := radius * 1.12
	var spin_y := 0.0

	match eff_mode:
		"diag_chop":
			# Steep right-shoulder overhead -> front-left ground vertical-diagonal woodchop!
			mi.mesh = _get_vert_cleave_mesh()
			mi.position = Vector3(0.0, 0.08, 0.28)
			mi.rotation_degrees = Vector3(0.0, 0.0, -15.0)
			mat.set_shader_parameter("arc_flip", 1.0)
			dur = 0.26
			s0 = radius * 0.85
			s1 = radius * 1.06
		"vert_chop":
			# Massive fiery upright overhead heavy axe cleave!
			mi.mesh = _get_vert_cleave_mesh()
			mi.position = Vector3(0.0, 0.14, 0.36)
			mi.rotation_degrees = Vector3(0.0, 0.0, -7.0)
			mat.set_shader_parameter("arc_flip", 1.0)
			dur = 0.30
			s0 = radius * 0.90
			s1 = radius * 1.14
		"vert_slam":
			# Pure straight top-to-bottom two-hand pickaxe vertical smash!
			mi.mesh = _get_vert_cleave_mesh()
			mi.position = Vector3(0.0, 0.12, 0.32)
			mi.rotation_degrees = Vector3.ZERO
			mat.set_shader_parameter("arc_flip", 1.0)
			dur = 0.28
			s0 = radius * 0.86
			s1 = radius * 1.08
		"horiz_l2r":
			# Backhand horizontal curved sword sweep (left-to-right)
			mi.mesh = _get_horiz_crescent_mesh()
			mi.position = Vector3(0.0, 0.0, 0.16)
			mi.rotation_degrees = Vector3(0.0, 0.0, -11.0 if not diagonal else -24.0)
			mat.set_shader_parameter("arc_flip", -1.0)
			spin_y = 2.6
		_:
			# Forehand horizontal curved sword sweep (right-to-left)
			mi.mesh = _get_horiz_crescent_mesh()
			mi.position = Vector3(0.0, 0.0, 0.16)
			mi.rotation_degrees = Vector3(0.0, 0.0, 11.0)
			mat.set_shader_parameter("arc_flip", 1.0)
			spin_y = -2.6

	pivot.scale = Vector3.ONE * s0
	pivot.add_child(mi)
	add_child(pivot)

	_shader_arcs.append({
		"node": pivot,
		"mat": mat,
		"age": 0.0,
		"life": dur,
		"p0": 0.24,
		"s0": s0,
		"s1": s1,
		"spin_y": spin_y
	})


func spawn_whirlwind_slash(pos: Vector3, radius: float = 3.2, color: Color = Color("#2ecbff"), duration: float = 0.42) -> void:
	## Spawns twin counter-tilted 300° spinning cyclone crescent ribbons + ground wind ring!
	spawn_shockwave_ring(pos, radius, color, duration * 0.85)
	for layer in 2:
		var pivot := Node3D.new()
		pivot.position = pos + Vector3(0.0, 0.82 + float(layer) * 0.28, 0.0)
		pivot.rotation.y = float(layer) * PI
		pivot.rotation_degrees.z = 8.0 if layer == 0 else -9.0

		var mat := ShaderMaterial.new()
		mat.shader = SLASH_SHADER
		mat.set_shader_parameter("core_color", Color("#e6fbff") if layer == 1 else color.lerp(Color.WHITE, 0.45))
		mat.set_shader_parameter("edge_color", color)
		mat.set_shader_parameter("progress", 0.28)
		mat.set_shader_parameter("arc_flip", 1.0)
		mat.set_shader_parameter("glow_energy", 1.20)
		mat.set_shader_parameter("opacity", 0.90)

		var mi := MeshInstance3D.new()
		mi.mesh = _get_whirlwind_mesh()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mi)

		var r_scl := radius * (0.94 if layer == 0 else 0.78)
		pivot.scale = Vector3.ONE * r_scl
		add_child(pivot)

		_shader_arcs.append({
			"node": pivot,
			"mat": mat,
			"age": 0.0,
			"life": duration,
			"p0": 0.28,
			"s0": r_scl * 0.86,
			"s1": r_scl * 1.12,
			"spin_y": 14.5 if layer == 0 else 17.0
		})


func spawn_ground_impact(pos: Vector3, dir: Vector3, color: Color = Color("#ff9c1a"), radius: float = 1.45, heavy: bool = false) -> void:
	## Stylized 2-layer jagged ground cleavage: dark-earth outer crack + glowing tapered molten core!
	var pivot := Node3D.new()
	var gy := WorldMath.get_height(pos.x, pos.z)
	pivot.position = Vector3(pos.x, gy + 0.14, pos.z)
	var flat_dir := Vector3(dir.x, 0.0, dir.z).normalized()
	if flat_dir.length_squared() > 0.001:
		pivot.rotation.y = atan2(flat_dir.x, flat_dir.z)

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.18, 0.12, 0.07, 0.88)
	dark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	dark_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(color.r, color.g, color.b, 0.94)
	glow_mat.emission_enabled = true
	glow_mat.emission = color.lerp(Color.WHITE, 0.30)
	glow_mat.emission_energy_multiplier = 1.35 if heavy else 1.15
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var spike_mesh := _get_fissure_spike_mesh()

	# Primary forward + back cleavage gouge along the axe/pickaxe vertical blade plane (+Z / -Z)
	var rays: Array[Dictionary] = [
		{"ang": 0.0, "len": radius * (1.28 if heavy else 1.05), "w": 1.35 if heavy else 1.10},
		{"ang": PI, "len": radius * (0.72 if heavy else 0.56), "w": 1.05 if heavy else 0.85}
	]
	var side_angles: Array[float] = [0.85, -0.92, 2.18, -2.25]
	if heavy:
		side_angles = [0.68, -0.74, 1.55, -1.62, 2.38, -2.42]
	for idx in side_angles.size():
		rays.append({
			"ang": side_angles[idx],
			"len": radius * (0.84 if idx % 2 == 0 else 0.62),
			"w": 0.88 if heavy else 0.72
		})

	for r in rays:
		var ang := float(r["ang"])
		var r_len := float(r["len"])
		var r_w := float(r["w"])
		# Outer dark earth fracture outline (grounded & crisp on both sand and sunlit grass)
		var dm := MeshInstance3D.new()
		dm.mesh = spike_mesh
		dm.material_override = dark_mat
		dm.rotation.y = ang
		dm.scale = Vector3(r_w * 1.45, 1.0, r_len * 1.08)
		dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(dm)
		# Inner sharp glowing cleavage core
		var gm := MeshInstance3D.new()
		gm.mesh = spike_mesh
		gm.material_override = glow_mat
		gm.position.y = 0.02
		gm.rotation.y = ang
		gm.scale = Vector3(r_w * 0.74, 1.0, r_len * 0.90)
		gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(gm)

	add_child(pivot)
	_slashes.append({
		"node": pivot,
		"mats": [dark_mat, glow_mat],
		"a0s": [0.88, 0.94],
		"age": 0.0,
		"life": 0.50 if heavy else 0.34,
		"s0": 0.72,
		"s1": 1.12
	})
	spawn_burst(Vector3(pos.x, gy + 0.28, pos.z), color, 11 if heavy else 7, 4.4 if heavy else 3.2, 10.8, 0.85 if heavy else 0.62)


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
	mat.albedo_color = Color(color.r, color.g, color.b, 0.90)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.45
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = mat
	ring.position = pos + Vector3(0, 0.20, 0)
	ring.scale = Vector3.ONE * 0.35
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	_slashes.append({"node": ring, "mat": mat, "age": 0.0, "life": duration, "s0": 0.35, "s1": 1.35, "a0": 0.90})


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


func _get_petal_mesh() -> ArrayMesh:
	if _petal_mesh != null:
		return _petal_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = [
		Vector3(0.0, 0.14, 0.0),
		Vector3(-0.09, 0.02, 0.02),
		Vector3(0.09, 0.02, 0.02),
		Vector3(0.0, -0.13, -0.02)
	]
	st.add_vertex(pts[0]); st.add_vertex(pts[1]); st.add_vertex(pts[2])
	st.add_vertex(pts[1]); st.add_vertex(pts[3]); st.add_vertex(pts[2])
	# Back face so petals read crisply while tumbling from all camera angles
	st.add_vertex(pts[0]); st.add_vertex(pts[2]); st.add_vertex(pts[1])
	st.add_vertex(pts[2]); st.add_vertex(pts[3]); st.add_vertex(pts[1])
	_petal_mesh = st.commit()
	return _petal_mesh


func _get_heart_mesh() -> ArrayMesh:
	if _heart_mesh != null:
		return _heart_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Thickened double-sided heart silhouette readable under the 46° slanted camera
	var outline: Array[Vector2] = [
		Vector2(0.0, -0.22),
		Vector2(-0.18, -0.04),
		Vector2(-0.22, 0.10),
		Vector2(-0.14, 0.21),
		Vector2(-0.04, 0.20),
		Vector2(0.0, 0.11),
		Vector2(0.04, 0.20),
		Vector2(0.14, 0.21),
		Vector2(0.22, 0.10),
		Vector2(0.18, -0.04)
	]
	var center_f := Vector3(0.0, 0.03, 0.045)
	var center_b := Vector3(0.0, 0.03, -0.045)
	var n := outline.size()
	for i in n:
		var a := outline[i]
		var b := outline[(i + 1) % n]
		var pa := Vector3(a.x, a.y, 0.0)
		var pb := Vector3(b.x, b.y, 0.0)
		st.add_vertex(center_f); st.add_vertex(pa); st.add_vertex(pb)
		st.add_vertex(center_b); st.add_vertex(pb); st.add_vertex(pa)
	_heart_mesh = st.commit()
	return _heart_mesh


func _spawn_drift_particle(
	mesh: Mesh,
	pos: Vector3,
	color: Color,
	base_vel: Vector3,
	rise_speed: float,
	life: float,
	scale_init: float,
	sway_amp: float = 0.55,
	glow_energy: float = 0.95
) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = glow_energy
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = Vector3(randf_range(-0.3, 0.3), randf_range(0.0, TAU), randf_range(-0.3, 0.3))
	mi.scale = Vector3.ONE * (scale_init * 0.35)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_particles.append({
		"node": mi,
		"drift": true,
		"vel": base_vel,
		"rise_speed": rise_speed,
		"sway_amp": sway_amp,
		"sway_phase": randf_range(0.0, TAU),
		"spin": Vector3(randf_range(-1.8, 1.8), randf_range(-2.6, 2.6), randf_range(-1.5, 1.5)),
		"age": 0.0,
		"life": life,
		"s0": scale_init
	})


func spawn_wind_bell_celebration(pos: Vector3) -> void:
	## Teal & gold wind-bell ring + rising sparkles + tiny warm pink hearts for adopting Wind-Bell Fox
	spawn_shockwave_ring(pos, 2.4, Color("#6ef2de"), 0.72)
	spawn_shockwave_ring(pos + Vector3(0.0, 0.25, 0.0), 1.6, Color("#ffe37d"), 0.56)
	var sparkles := [Color("#6ef2de"), Color("#ffe580"), Color("#b8fff2"), Color("#fff7cc")]
	for i in 14:
		var ang := float(i) * TAU / 14.0 + randf_range(-0.2, 0.2)
		var rad := randf_range(0.25, 1.1)
		var origin := pos + Vector3(cos(ang) * rad, randf_range(0.35, 0.9), sin(ang) * rad)
		var bvel := Vector3(cos(ang) * randf_range(0.25, 0.7), 0.0, sin(ang) * randf_range(0.25, 0.7))
		_spawn_drift_particle(_box_mesh, origin, sparkles[i % sparkles.size()], bvel, randf_range(1.15, 2.05), randf_range(0.95, 1.45), randf_range(0.75, 1.15), 0.50, 1.25)
	var hearts := [Color("#ff99b8"), Color("#ffb8ce")]
	for j in 4:
		var ang := float(j) * TAU / 4.0 + 0.4
		var origin := pos + Vector3(cos(ang) * 0.55, randf_range(0.85, 1.25), sin(ang) * 0.55)
		_spawn_drift_particle(_get_heart_mesh(), origin, hearts[j % hearts.size()], Vector3(cos(ang) * 0.2, 0.0, sin(ang) * 0.2), randf_range(1.1, 1.5), randf_range(1.15, 1.5), randf_range(0.95, 1.25), 0.35, 1.05)


func spawn_petal_harvest(pos: Vector3, is_melon: bool = false) -> void:
	## Warm glow ring + 12 fluttering petals/leaves when harvesting mature crops
	var ring_col := Color("#88eb9a") if is_melon else Color("#ffe28c")
	spawn_shockwave_ring(pos, 1.35, ring_col, 0.52)
	var palette := [Color("#7be69a"), Color("#d4f58a"), Color("#fff2b2")] if is_melon else [Color("#ff9cb6"), Color("#ffe082"), Color("#fff5dc"), Color("#a6e37a")]
	for i in 12:
		var ang := float(i) * TAU / 12.0 + randf_range(-0.25, 0.25)
		var origin := pos + Vector3(cos(ang) * randf_range(0.15, 0.72), randf_range(0.18, 0.55), sin(ang) * randf_range(0.15, 0.72))
		var bvel := Vector3(cos(ang) * randf_range(0.55, 1.25), 0.0, sin(ang) * randf_range(0.55, 1.25))
		_spawn_drift_particle(_get_petal_mesh(), origin, palette[i % palette.size()], bvel, randf_range(1.0, 1.85), randf_range(0.9, 1.35), randf_range(0.95, 1.45), 0.78, 0.82)


func spawn_heart_bloom(pos: Vector3) -> void:
	## Rising 3D coral-pink hearts + soft blush petals for loved NPC gifts
	spawn_shockwave_ring(pos + Vector3(0.0, 0.2, 0.0), 1.45, Color("#ff9cb8"), 0.58)
	var heart_cols := [Color("#ff6b93"), Color("#ff8fb0"), Color("#ff597b")]
	for i in 7:
		var ang := float(i) * TAU / 7.0 + randf_range(-0.2, 0.2)
		var origin := pos + Vector3(cos(ang) * randf_range(0.22, 0.72), randf_range(1.15, 1.75), sin(ang) * randf_range(0.22, 0.72))
		var bvel := Vector3(cos(ang) * randf_range(0.12, 0.35), 0.0, sin(ang) * randf_range(0.12, 0.35))
		_spawn_drift_particle(_get_heart_mesh(), origin, heart_cols[i % heart_cols.size()], bvel, randf_range(1.05, 1.65), randf_range(1.15, 1.6), randf_range(0.92, 1.35), 0.38, 1.15)
	var petal_cols := [Color("#ffd1df"), Color("#fff0f5"), Color("#ffadc6")]
	for j in 8:
		var ang := float(j) * TAU / 8.0 + 0.3
		var origin := pos + Vector3(cos(ang) * randf_range(0.3, 0.9), randf_range(0.85, 1.45), sin(ang) * randf_range(0.3, 0.9))
		var bvel := Vector3(cos(ang) * randf_range(0.35, 0.8), 0.0, sin(ang) * randf_range(0.35, 0.8))
		_spawn_drift_particle(_get_petal_mesh(), origin, petal_cols[j % petal_cols.size()], bvel, randf_range(0.85, 1.45), randf_range(1.0, 1.45), randf_range(0.9, 1.35), 0.72, 0.85)
