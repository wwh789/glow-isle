class_name WorldBuilder
extends Node3D

## Builds the seamless 120m x 120m Ghibli open meadow, 18,000+ GPU MultiMesh wind-blown grass tufts,
## canopy-fading trees, jumpable flower hedges, gatherable nodes, Elvia Town hub, and day/night cycle.

const TERRAIN_SHADER := preload("res://shaders/terrain_meadow.gdshader")
const GRASS_SHADER := preload("res://shaders/wind_grass.gdshader")

var splat_texture: ImageTexture
var height_texture: ImageTexture
var terrain_mat: ShaderMaterial
var grass_mat: ShaderMaterial
var canopy_materials: Array[ShaderMaterial] = []

var sun_light: DirectionalLight3D
var world_env: WorldEnvironment
var env_res: Environment
var sky_mat: ProceduralSkyMaterial

var town_window_mats: Array[StandardMaterial3D] = []
var town_lantern_lights: Array[OmniLight3D] = []
var campfire_flame: MeshInstance3D
var campfire_light: OmniLight3D
var fireflies: GPUParticles3D
var sun_motes: GPUParticles3D

var interactables: Array[Dictionary] = []
var gather_nodes: Array[Dictionary] = []
var town_npc_rigs: Array[Dictionary] = []

var _elapsed: float = 0.0


func build_world() -> void:
	splat_texture = WorldMath.generate_splat_texture(256)
	height_texture = WorldMath.generate_height_texture(256)
	_setup_atmosphere()
	_build_terrain_mesh()
	_build_wind_grass_sea()
	_build_world_boundaries()
	_populate_meadow_and_woodland()
	_populate_bee_glade_hedges()
	_build_elvia_town()
	_build_ambient_particles()
	update_day_night(GameState.time_hours)


func update_world(delta: float, player_pos: Vector3, camera_pos: Vector3, focus_pos: Vector3 = Vector3.INF) -> void:
	_elapsed += delta
	var cam_xz := Vector2(focus_pos.x, focus_pos.z) if focus_pos.is_finite() else Vector2(player_pos.x, player_pos.z)
	if grass_mat != null:
		grass_mat.set_shader_parameter("player_pos", player_pos)
		grass_mat.set_shader_parameter("cam_focus_xz", cam_xz)
	for cm in canopy_materials:
		cm.set_shader_parameter("player_pos", player_pos)
		cm.set_shader_parameter("camera_pos", camera_pos)

	# Flicker town campfire smoothly
	if campfire_flame != null:
		var pulse := 1.0 + sin(_elapsed * 11.0) * 0.1 + cos(_elapsed * 17.0) * 0.06
		campfire_flame.scale = Vector3(1.0, pulse, 1.0)
		campfire_flame.rotation.y += delta * 1.4
	if campfire_light != null:
		campfire_light.light_energy = 1.45 + sin(_elapsed * 9.5) * 0.22

	# Lively personality idle animations & friendly turn-to-greet when hero approaches!
	for i in town_npc_rigs.size():
		var rig := town_npc_rigs[i]
		var root: Node3D = rig["root"]
		var torso: Node3D = rig["torso"]
		var head: Node3D = rig["head"]
		var l_arm: Node3D = rig["left_arm"]
		var r_arm: Node3D = rig["right_arm"]
		var role: String = rig["role"]
		var phase := _elapsed * 2.4 + float(i) * 1.9

		torso.position.y = 0.48 + sin(phase) * 0.016
		var to_hero := Vector2(player_pos.x - root.position.x, player_pos.z - root.position.z)
		var dist_h := to_hero.length()
		var target_yaw: float = float(rig["base_yaw"])
		if dist_h < 6.8 and dist_h > 0.15:
			target_yaw = atan2(to_hero.x, to_hero.y)
		root.rotation.y = lerp_angle(root.rotation.y, target_yaw, minf(1.0, delta * 5.0))

		if role == "smith":
			# Sturdy rhythmic hammer heft & proud nod
			r_arm.rotation.x = -0.45 + sin(_elapsed * 3.6) * 0.28
			l_arm.rotation.x = -0.15 + sin(phase) * 0.06
			head.rotation.x = sin(_elapsed * 1.8) * 0.06
		elif role == "mayor":
			# Warm welcoming wave when hero is nearby, gentle ledger pose otherwise
			if dist_h < 5.5:
				l_arm.rotation.z = 2.35 + sin(_elapsed * 6.5) * 0.25
				l_arm.rotation.x = -0.35
			else:
				l_arm.rotation.z = lerpf(l_arm.rotation.z, 0.12, minf(1.0, delta * 6.0))
				l_arm.rotation.x = sin(phase) * 0.07
			r_arm.rotation.x = -0.32 + sin(phase * 0.8) * 0.06
			head.rotation.y = sin(phase * 0.6) * 0.14
		else:
			# Innkeeper Mira: cheerful basket hold & welcoming right-hand wave
			l_arm.rotation.x = -0.42
			if dist_h < 5.5:
				r_arm.rotation.z = -2.25 + sin(_elapsed * 6.2) * 0.24
				r_arm.rotation.x = -0.30
			else:
				r_arm.rotation.z = lerpf(r_arm.rotation.z, -0.14, minf(1.0, delta * 6.0))
				r_arm.rotation.x = sin(phase) * 0.08
			head.rotation.z = sin(phase * 0.9) * 0.07

	# Respawn depleted gather nodes after 25s
	for g in gather_nodes:
		if not bool(g["alive"]):
			g["respawn"] = float(g["respawn"]) - delta
			if float(g["respawn"]) <= 0.0:
				g["alive"] = true
				g["hp"] = int(g["max_hp"])
				(g["node"] as Node3D).visible = true
				var col_node: CollisionShape3D = g.get("collider", null)
				if col_node != null:
					col_node.set_deferred("disabled", false)

	update_day_night(GameState.time_hours)


func update_day_night(hours: float) -> void:
	if sun_light == null or env_res == null or sky_mat == null:
		return

	# Keyframe blending across dawn(6), sunny afternoon(14..16), dusk(18.5), tranquil night(22..4)
	var night_factor := 0.0
	var dusk_factor := 0.0
	if hours >= 17.0 and hours < 20.0:
		dusk_factor = sin(((hours - 17.0) / 3.0) * PI)
		night_factor = smoothstep(18.2, 20.0, hours)
	elif hours >= 20.0 or hours < 5.0:
		night_factor = 1.0
	elif hours >= 5.0 and hours < 7.5:
		dusk_factor = sin(((hours - 5.0) / 2.5) * PI) * 0.75
		night_factor = 1.0 - smoothstep(5.0, 6.8, hours)

	var sun_col := Color("#fff5db").lerp(Color("#ff9b59"), dusk_factor).lerp(Color("#7fa2e0"), night_factor)
	var sun_energy := lerpf(0.84, 0.28, night_factor)
	sun_light.light_color = sun_col
	sun_light.light_energy = sun_energy

	# Warm top-left to bottom-right shadow angle casting long dramatic Ghibli bush/tree shadows
	var pitch := lerpf(-42.0, -30.0, dusk_factor)
	sun_light.rotation_degrees = Vector3(pitch, -42.0 + (hours - 15.5) * 4.0, 0.0)

	var sky_top := Color("#5aaee0").lerp(Color("#d97859"), dusk_factor).lerp(Color("#15203b"), night_factor)
	var sky_hor := Color("#c9ebef").lerp(Color("#f7b874"), dusk_factor).lerp(Color("#253759"), night_factor)
	sky_mat.sky_top_color = sky_top
	sky_mat.sky_horizon_color = sky_hor
	sky_mat.ground_horizon_color = sky_hor.darkened(0.25)

	env_res.ambient_light_color = Color("#7ca890").lerp(Color("#c98862"), dusk_factor).lerp(Color("#2f4670"), night_factor)
	env_res.ambient_light_energy = lerpf(0.24, 0.16, night_factor)
	env_res.ambient_light_sky_contribution = 0.0
	env_res.fog_light_color = sky_hor
	env_res.fog_density = lerpf(0.0012, 0.0038, night_factor)

	if terrain_mat != null:
		terrain_mat.set_shader_parameter("cloud_strength", lerpf(0.72, 0.10, night_factor))
	if grass_mat != null:
		grass_mat.set_shader_parameter("cloud_strength", lerpf(0.72, 0.10, night_factor))

	for wm in town_window_mats:
		wm.emission_energy_multiplier = 0.25 + (dusk_factor * 0.75 + night_factor * 1.6)
	for ll in town_lantern_lights:
		ll.light_energy = 0.10 + (dusk_factor * 0.65 + night_factor * 1.45)
	if fireflies != null:
		fireflies.emitting = night_factor > 0.25 or dusk_factor > 0.35


func get_nearest_interactable(pos: Vector3, max_dist: float = 3.6) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for entry in interactables:
		var ep: Vector3 = entry["pos"]
		var d := Vector2(ep.x - pos.x, ep.z - pos.z).length()
		if d < best_d:
			best_d = d
			best = entry
	return best


func hit_gather_node(pos: Vector3, radius: float, tool_slot: int, bonus_dmg: int = 0) -> Dictionary:
	for g in gather_nodes:
		if not bool(g["alive"]):
			continue
		var gp: Vector3 = g["pos"]
		if Vector2(gp.x - pos.x, gp.z - pos.z).length() <= radius:
			var preferred := int(g["preferred_slot"])
			var dmg := (2 if tool_slot == preferred else 1) + bonus_dmg
			if tool_slot == 3 and preferred == 3 and GameState.has_talent("lumberjack_vigor"):
				dmg += 2
			if tool_slot == 4 and preferred == 4 and GameState.has_talent("ore_prospector"):
				dmg += 2
			g["hp"] = int(g["hp"]) - dmg
			var n: Node3D = g["node"]
			var tw := create_tween()
			tw.tween_property(n, "scale", Vector3(1.14, 0.88, 1.14), 0.06)
			tw.tween_property(n, "scale", Vector3.ONE, 0.1)
			if int(g["hp"]) <= 0:
				g["alive"] = false
				g["respawn"] = 28.0
				n.visible = false
				var col_node: CollisionShape3D = g.get("collider", null)
				if col_node != null:
					col_node.set_deferred("disabled", true)
				var yield_count := 1
				var extra_item := ""
				if preferred == 3 and GameState.has_talent("lumberjack_vigor") and randf() < 0.5:
					yield_count = 2
				elif preferred == 4 and GameState.has_talent("ore_prospector"):
					yield_count = 2
					if randf() < 0.20:
						extra_item = "bee_crystal"
				return {"hit": true, "destroyed": true, "item": String(g["item"]), "count": yield_count, "extra_item": extra_item, "pos": gp}
			return {"hit": true, "destroyed": false, "item": String(g["item"]), "pos": gp}
	return {"hit": false}


func _setup_atmosphere() -> void:
	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.shadow_enabled = true
	sun_light.shadow_bias = 0.03
	sun_light.shadow_normal_bias = 1.2
	sun_light.directional_shadow_max_distance = 95.0
	sun_light.directional_shadow_blend_splits = true
	add_child(sun_light)

	world_env = WorldEnvironment.new()
	env_res = Environment.new()
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#5aaee0")
	sky_mat.sky_horizon_color = Color("#c9ebef")
	sky_mat.ground_bottom_color = Color("#4b7250")
	sky_mat.ground_horizon_color = Color("#8fb872")
	sky.sky_material = sky_mat
	env_res.background_mode = Environment.BG_SKY
	env_res.sky = sky
	env_res.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env_res.ambient_light_color = Color("#8cb898")
	env_res.ambient_light_energy = 0.18
	env_res.ambient_light_sky_contribution = 0.0
	env_res.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env_res.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env_res.tonemap_exposure = 0.92
	env_res.fog_enabled = true
	env_res.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env_res.fog_density = 0.0014
	env_res.fog_light_color = Color("#cdeae4")
	world_env.environment = env_res
	add_child(world_env)


func _build_terrain_mesh() -> void:
	var res := 100
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step := WorldMath.WORLD_SIZE / float(res)
	var verts: Array[Vector3] = []
	var norms: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	verts.resize((res + 1) * (res + 1))
	norms.resize((res + 1) * (res + 1))
	uvs.resize((res + 1) * (res + 1))

	for iz in range(res + 1):
		var wz := -WorldMath.HALF_SIZE + float(iz) * step
		for ix in range(res + 1):
			var wx := -WorldMath.HALF_SIZE + float(ix) * step
			var idx := iz * (res + 1) + ix
			verts[idx] = Vector3(wx, WorldMath.get_height(wx, wz), wz)
			norms[idx] = WorldMath.get_normal(wx, wz)
			uvs[idx] = Vector2(float(ix) / float(res), float(iz) / float(res))

	for iz in res:
		for ix in res:
			var i00 := iz * (res + 1) + ix
			var i10 := i00 + 1
			var i01 := i00 + (res + 1)
			var i11 := i01 + 1

			st.set_normal(norms[i00])
			st.set_uv(uvs[i00])
			st.add_vertex(verts[i00])
			st.set_normal(norms[i10])
			st.set_uv(uvs[i10])
			st.add_vertex(verts[i10])
			st.set_normal(norms[i11])
			st.set_uv(uvs[i11])
			st.add_vertex(verts[i11])

			st.set_normal(norms[i00])
			st.set_uv(uvs[i00])
			st.add_vertex(verts[i00])
			st.set_normal(norms[i11])
			st.set_uv(uvs[i11])
			st.add_vertex(verts[i11])
			st.set_normal(norms[i01])
			st.set_uv(uvs[i01])
			st.add_vertex(verts[i01])

	var mesh := st.commit()
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = TERRAIN_SHADER
	terrain_mat.set_shader_parameter("splat_map", splat_texture)
	terrain_mat.set_shader_parameter("world_size", WorldMath.WORLD_SIZE)

	var terrain_inst := MeshInstance3D.new()
	terrain_inst.name = "MeadowTerrain"
	terrain_inst.mesh = mesh
	terrain_inst.material_override = terrain_mat
	terrain_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(terrain_inst)

	# Exact trimesh collision on Layer 1 (Terrain) for raycast aiming & grounded motion
	var body := StaticBody3D.new()
	body.name = "TerrainCollider"
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()
	body.add_child(col)
	add_child(body)


func _make_grass_tuft_mesh() -> ArrayMesh:
	# Crossed 2-plane silky alpha-cutout grass tuft cards (UV.y=0 at top tip, UV.y=1 at grounded root)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := 0.56
	var h := 0.74
	var angles := [0.0, 62.0]
	for ang_deg in angles:
		var rad := deg_to_rad(float(ang_deg))
		var dx := cos(rad) * half_w
		var dz := sin(rad) * half_w
		var p0 := Vector3(-dx, 0.0, -dz)
		var p1 := Vector3(dx, 0.0, dz)
		var p2 := Vector3(dx, h, dz)
		var p3 := Vector3(-dx, h, -dz)

		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p0)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p1)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p2)

		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p0)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p2)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p3)

	return st.commit()


func _build_wind_grass_sea() -> void:
	# Ultra-dense camera-anchored GPU sliding torus grass carpet (~14,000 tufts across 32m x 26m viewport!)
	# Each tuft has 2 crossed 17-blade painted cards -> ~500+ silky painted grass blades per square meter!
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261223

	var cols := 124
	var rows := 112
	var patch_w := 32.0
	var patch_d := 26.0
	var total := cols * rows

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _make_grass_tuft_mesh()
	mm.instance_count = total

	var idx := 0
	for iz in rows:
		var base_z := (float(iz) + 0.5) / float(rows) * patch_d - patch_d * 0.5
		for ix in cols:
			var base_x := (float(ix) + 0.5) / float(cols) * patch_w - patch_w * 0.5
			var jx := base_x + rng.randf_range(-0.14, 0.14)
			var jz := base_z + rng.randf_range(-0.14, 0.14)
			var scl := rng.randf_range(0.84, 1.24)
			var yaw := rng.randf_range(0.0, TAU)
			mm.set_instance_transform(idx, Transform3D.IDENTITY)
			mm.set_instance_custom_data(idx, Color(jx, jz, scl, yaw))
			idx += 1

	grass_mat = ShaderMaterial.new()
	grass_mat.shader = GRASS_SHADER
	grass_mat.set_shader_parameter("grass_tex", PainterlyTextures.get_grass_tuft_texture())
	grass_mat.set_shader_parameter("height_map", height_texture)
	grass_mat.set_shader_parameter("splat_map", splat_texture)
	grass_mat.set_shader_parameter("patch_size", Vector2(patch_w, patch_d))
	grass_mat.set_shader_parameter("world_size", WorldMath.WORLD_SIZE)
	grass_mat.set_shader_parameter("height_min", WorldMath.HEIGHT_MIN)
	grass_mat.set_shader_parameter("height_range", WorldMath.HEIGHT_RANGE)
	grass_mat.set_shader_parameter("cam_focus_xz", WorldMath.START_POS)

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "WindGrassSea"
	mmi.multimesh = mm
	mmi.material_override = grass_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Wide custom AABB prevents frustum culling as the GPU clipmap tracks the hero across the 120m world!
	mmi.custom_aabb = AABB(Vector3(-80.0, -10.0, -80.0), Vector3(160.0, 30.0, 160.0))
	add_child(mmi)

	# Delicate sunlit meadow wildflowers scattered lightly through the silky carpet
	var fl_xforms: Array[Transform3D] = []
	var fl_cols: Array[Color] = []
	var palette := [Color("#fff7c2"), Color("#f2ea68"), Color("#ffe0e8")]
	for _j in 420:
		var fx := rng.randf_range(-50.0, 50.0)
		var fz := rng.randf_range(-50.0, 50.0)
		if WorldMath.get_road_factor(fx, fz) > 0.2 or Vector2(fx, fz).distance_to(WorldMath.TOWN_CENTER) < 15.0:
			continue
		var fy := WorldMath.get_height(fx, fz) + 0.30
		var s := rng.randf_range(0.06, 0.11)
		fl_xforms.append(Transform3D(Basis().scaled(Vector3(s, s * 0.6, s)), Vector3(fx, fy, fz)))
		fl_cols.append(palette[rng.randi() % palette.size()])

	var fl_mm := MultiMesh.new()
	fl_mm.transform_format = MultiMesh.TRANSFORM_3D
	fl_mm.use_colors = true
	var fl_mesh := SphereMesh.new()
	fl_mesh.radius = 1.0; fl_mesh.height = 1.3; fl_mesh.radial_segments = 5; fl_mesh.rings = 3
	fl_mm.mesh = fl_mesh
	fl_mm.instance_count = fl_xforms.size()
	for k in fl_xforms.size():
		fl_mm.set_instance_transform(k, fl_xforms[k])
		fl_mm.set_instance_color(k, fl_cols[k])
	var fl_mmi := MultiMeshInstance3D.new()
	fl_mmi.name = "MeadowWildflowers"
	fl_mmi.multimesh = fl_mm
	var fl_mat := StandardMaterial3D.new()
	fl_mat.vertex_color_use_as_albedo = true
	fl_mat.roughness = 0.95
	fl_mmi.material_override = fl_mat
	fl_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fl_mmi)


func _build_world_boundaries() -> void:
	# Invisible soft boundary walls along outer rim (+/- 56m) framed with lush perimeter trees
	var bound := StaticBody3D.new()
	bound.name = "WorldBoundary"
	bound.collision_layer = 1 << 3
	bound.collision_mask = 0
	bound.set_meta("surface", "boundary")
	var sides := [
		[Vector3(0, 4, -56), Vector3(114, 10, 2)],
		[Vector3(0, 4, 56), Vector3(114, 10, 2)],
		[Vector3(-56, 4, 0), Vector3(2, 10, 114)],
		[Vector3(56, 4, 0), Vector3(2, 10, 114)]
	]
	for s in sides:
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = s[1] as Vector3
		c.shape = b
		c.position = s[0] as Vector3
		bound.add_child(c)
	add_child(bound)


func _populate_meadow_and_woodland() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242

	var green_canopy := StyleFactory.make_foliage_mat(
		Color("#c5d669"),
		Color("#64a34d"),
		Color("#385c45"),
		true
	)
	var deep_canopy := StyleFactory.make_foliage_mat(
		Color("#a9c45a"),
		Color("#4b8045"),
		Color("#2e4d3a"),
		true
	)
	var autumn_canopy := StyleFactory.make_foliage_mat(
		Color("#f0b854"),
		Color("#d67b3c"),
		Color("#7d4029"),
		true
	)
	canopy_materials.append_array([green_canopy, deep_canopy, autumn_canopy])

	var trunk_mat := StyleFactory.make_cel_mat(Color("#7a5539"), 0.14)
	var stone_mat := StyleFactory.make_cel_mat(Color("#7e8885"), 0.14)

	# 1. Iconic Road Signpost near starting meadow pointing NE to Elvia Town
	var sign_pos := Vector3(5.2, WorldMath.get_height(5.2, 7.6), 7.6)
	var signpost := StyleFactory.create_signpost()
	signpost.position = sign_pos
	add_child(signpost)
	interactables.append({
		"id": "signpost",
		"kind": "sign",
		"name": "路标牌",
		"prompt": "查看路标",
		"pos": sign_pos
	})

	# 2. Sunny Meadow Framing Trees (keep center sightline wide & sunny!)
	var meadow_trees := [
		Vector2(-10.5, 22.0), Vector2(10.5, 20.5), Vector2(-12.5, 8.5),
		Vector2(13.0, -14.0), Vector2(-4.5, -10.5), Vector2(20.0, -2.5),
		Vector2(-24.0, 32.0), Vector2(-6.0, 34.0), Vector2(12.0, 38.0)
	]
	for tp in meadow_trees:
		var tree := StyleFactory.create_ghibli_tree(green_canopy, trunk_mat, rng.randf_range(0.95, 1.22), rng)
		tree.position = Vector3(tp.x, WorldMath.get_height(tp.x, tp.y), tp.y)
		add_child(tree)

	# 3. Shady Emerald Woodland Grove (West / North-West zone)
	for _i in 30:
		var wx := rng.randf_range(-49.0, -13.0)
		var wz := rng.randf_range(-46.0, 14.0)
		if WorldMath.get_road_factor(wx, wz) > 0.25:
			continue
		var mat := autumn_canopy if rng.randf() < 0.16 else (deep_canopy if rng.randf() < 0.6 else green_canopy)
		var tree := StyleFactory.create_ghibli_tree(mat, trunk_mat, rng.randf_range(1.0, 1.4), rng)
		tree.position = Vector3(wx, WorldMath.get_height(wx, wz), wz)
		add_child(tree)

	# 4. Outer Scenic Rim Trees around North/South/East borders
	for _i in 26:
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(47.0, 53.5)
		var wx := cos(ang) * rad
		var wz := sin(ang) * rad
		if WorldMath.get_road_factor(wx, wz) > 0.25:
			continue
		if Vector2(wx, wz).distance_to(WorldMath.TOWN_CENTER) < 17.0:
			continue
		var mat := autumn_canopy if rng.randf() < 0.2 else green_canopy
		var tree := StyleFactory.create_ghibli_tree(mat, trunk_mat, rng.randf_range(1.05, 1.45), rng)
		tree.position = Vector3(wx, WorldMath.get_height(wx, wz), wz)
		add_child(tree)

	# 5. Smooth roadside & meadow boulders
	var boulder_spots := [
		Vector2(-7.5, 16.5), Vector2(9.2, 8.2), Vector2(18.5, -13.0),
		Vector2(-18.0, 21.0), Vector2(2.5, 25.0), Vector2(-11.0, -2.0),
		Vector2(24.0, 5.0), Vector2(36.0, 12.0), Vector2(-34.0, 8.0)
	]
	for bp in boulder_spots:
		var b := StyleFactory.create_boulder(rng.randf_range(0.8, 1.25), stone_mat, true)
		b.position = Vector3(bp.x, WorldMath.get_height(bp.x, bp.y), bp.y)
		add_child(b)

	# 6. Gatherable Berry Bushes, Fallen Branches, and Iron Ore Rocks (for 3: Axe / 4: Pickaxe)
	var berry_mat := StyleFactory.make_foliage_mat(Color("#a8d158"), Color("#568f46"), Color("#365938"), false)
	var fruit_mat := StyleFactory.make_cel_mat(Color("#ea3f55"), 0.3)
	var ore_mat := StyleFactory.make_cel_mat(Color("#707a8a"), 0.22)

	var berry_spots := [Vector2(-15.5, 7.5), Vector2(-21.0, -4.5), Vector2(-26.5, -18.0), Vector2(-13.5, -14.0), Vector2(9.5, -2.5)]
	for bp in berry_spots:
		var bush := Node3D.new()
		bush.position = Vector3(bp.x, WorldMath.get_height(bp.x, bp.y), bp.y)
		bush.add_child(StyleFactory.make_drop_shadow(0.85, 0.72))
		StyleFactory.add_mesh(bush, StyleFactory.get_bush_leaf_mesh(), berry_mat, Vector3(0, 0.44, 0), Vector3(0, bp.x * 23.0, 0), Vector3(1.05, 0.82, 1.05))
		for k in 5:
			var fa := float(k) * TAU / 5.0
			var dot := SphereMesh.new()
			dot.radius = 0.09
			dot.height = 0.16
			StyleFactory.add_mesh(bush, dot, fruit_mat, Vector3(cos(fa) * 0.48, 0.56 + (k % 2) * 0.14, sin(fa) * 0.48), Vector3.ZERO, Vector3.ONE, false)
		add_child(bush)
		gather_nodes.append({
			"node": bush, "pos": bush.position, "item": "berry", "preferred_slot": 3,
			"hp": 2, "max_hp": 2, "alive": true, "respawn": 0.0, "collider": null
		})

	var branch_spots := [Vector2(-19.5, 2.0), Vector2(-28.0, -10.0), Vector2(-16.0, -24.0)]
	for bp in branch_spots:
		var pile := Node3D.new()
		pile.position = Vector3(bp.x, WorldMath.get_height(bp.x, bp.y), bp.y)
		pile.add_child(StyleFactory.make_drop_shadow(0.65, 0.5))
		var log_m := CylinderMesh.new()
		log_m.top_radius = 0.11; log_m.bottom_radius = 0.13; log_m.height = 1.25; log_m.radial_segments = 6
		StyleFactory.add_mesh(pile, log_m, trunk_mat, Vector3(0, 0.15, 0), Vector3(0, 18, 86))
		StyleFactory.add_mesh(pile, log_m, trunk_mat, Vector3(0.1, 0.24, 0.1), Vector3(0, 74, 82))
		add_child(pile)
		gather_nodes.append({
			"node": pile, "pos": pile.position, "item": "wood_branch", "preferred_slot": 3,
			"hp": 2, "max_hp": 2, "alive": true, "respawn": 0.0, "collider": null
		})

	var ore_spots := [Vector2(14.0, 2.5), Vector2(-13.0, 19.0), Vector2(34.0, 4.0), Vector2(-22.0, -25.0)]
	for op in ore_spots:
		var rock := StyleFactory.create_boulder(0.85, ore_mat, true)
		rock.position = Vector3(op.x, WorldMath.get_height(op.x, op.y), op.y)
		var glint_mat := StyleFactory.make_cel_mat(Color("#b9d1eb"), 0.45, 0.3)
		var shard := BoxMesh.new()
		shard.size = Vector3(0.24, 0.3, 0.22)
		StyleFactory.add_mesh(rock, shard, glint_mat, Vector3(0.22, 0.52, 0.18), Vector3(15, 25, -20))
		add_child(rock)
		gather_nodes.append({
			"node": rock, "pos": rock.position, "item": "ore_chunk", "preferred_slot": 4,
			"hp": 3, "max_hp": 3, "alive": true, "respawn": 0.0,
			"collider": rock.get_node_or_null("ObstacleBody/CollisionShape3D")
		})

	# 7. Signature fluffy sunlit yellow-green flower bushes (like Elvia opening meadow!)
	var yellow_bush_mat := StyleFactory.make_foliage_mat(
		Color("#f4ef56"),
		Color("#a2b843"),
		Color("#3f6f51"),
		false
	)
	canopy_materials.append(yellow_bush_mat)
	var meadow_bushes := [
		[Vector2(-6.2, 22.4), 1.02, 24.0],
		[Vector2(-4.7, 23.9), 1.18, 108.0],
		[Vector2(2.6, 13.8), 1.00, 18.0],
		[Vector2(-5.2, 11.4), 0.96, 42.0],
		[Vector2(8.8, 7.2), 1.08, 210.0],
		[Vector2(1.8, 24.0), 1.15, 65.0],
		[Vector2(12.2, 1.5), 1.02, 130.0],
		[Vector2(-10.5, 4.5), 1.1, 25.0],
		[Vector2(18.0, -5.5), 1.05, 84.0]
	]
	for mb in meadow_bushes:
		var mp: Vector2 = mb[0]
		var b := StyleFactory.create_meadow_bush(yellow_bush_mat, float(mb[1]), float(mb[2]))
		b.position = Vector3(mp.x, WorldMath.get_height(mp.x, mp.y), mp.y)
		add_child(b)

	# Large lush shade canopy off upper-left of the sunlit hillside casting dramatic cool sage shadow!
	var shade_tree := StyleFactory.create_ghibli_tree(deep_canopy, trunk_mat, 1.55, rng)
	shade_tree.position = Vector3(-12.2, WorldMath.get_height(-12.2, 17.8), 17.8)
	add_child(shade_tree)


func _populate_bee_glade_hedges() -> void:
	# Signature GDD Bee Glade: rows of fluffy bright butter-lemon/emerald jumpable flower hedges
	# + warm autumn-orange landmark bushes!
	var hedge_mat := StyleFactory.make_foliage_mat(
		Color("#f2ee58"),
		Color("#9eb544"),
		Color("#3d6d4e"),
		false
	)
	var autumn_hedge_mat := StyleFactory.make_foliage_mat(
		Color("#f5b856"),
		Color("#d67c3c"),
		Color("#7d4029"),
		false
	)
	canopy_materials.append_array([hedge_mat, autumn_hedge_mat])

	# Rectangular-organic glade enclosures with gaps & jumpable walls around BEE_GLADE_CENTER (26, 22)
	var hedge_specs := [
		# Front hedge line along meadow edge (player can leap straight over!)
		[Vector2(16.0, 11.5), 7.0, 0.0, false],
		[Vector2(27.0, 11.5), 7.5, 0.0, false],
		[Vector2(37.0, 14.5), 6.0, 28.0, true],
		# West flank hedge
		[Vector2(12.5, 21.0), 8.0, 90.0, false],
		[Vector2(15.5, 31.5), 7.5, 22.0, true],
		# Inner dividing hedge for fun jump-kiting tactics!
		[Vector2(24.5, 21.0), 5.8, -12.0, false],
		# South & East glade rim
		[Vector2(26.5, 35.0), 9.0, 0.0, false],
		[Vector2(39.0, 25.5), 9.0, 88.0, false],
		# Starter meadow single practice hedge so player can try jumping over a hedge within 10s!
		[Vector2(5.0, 16.5), 4.6, -15.0, false]
	]

	for h in hedge_specs:
		var pos2: Vector2 = h[0]
		var length: float = h[1]
		var rot_y: float = h[2]
		var is_aut: bool = h[3]
		var hedge := StyleFactory.create_jumpable_hedge(length, autumn_hedge_mat if is_aut else hedge_mat, is_aut)
		hedge.position = Vector3(pos2.x, WorldMath.get_height(pos2.x, pos2.y), pos2.y)
		hedge.rotation_degrees.y = rot_y
		add_child(hedge)


func _build_elvia_town() -> void:
	var tc := WorldMath.TOWN_CENTER
	var town_y := WorldMath.get_height(tc.x, tc.y)

	# 4 Detailed Ghibli Half-Timbered Cottages with unique exteriors framing Elvia Town square
	var houses := [
		[tc + Vector2(-9.2, -7.8), Color("#c65e44"), 5.6, 4.4, 2.9, 24.0, "hall"],    # Town Hall / Mayor
		[tc + Vector2(8.8, -7.6), Color("#54789c"), 5.8, 4.6, 3.0, -24.0, "smith"],   # Blacksmith & General Shop
		[tc + Vector2(10.5, 4.2), Color("#668f54"), 5.2, 4.2, 2.8, -68.0, "inn"],     # Cozy Inn
		[tc + Vector2(-10.8, 3.2), Color("#c98340"), 4.8, 4.0, 2.7, 72.0, "bakery"]   # Baker/Miller Cottage
	]
	for hs in houses:
		var p2: Vector2 = hs[0]
		var built := StyleFactory.create_town_house(hs[1] as Color, float(hs[2]), float(hs[3]), float(hs[4]), String(hs[6]))
		var hnode: Node3D = built["root"]
		hnode.position = Vector3(p2.x, WorldMath.get_height(p2.x, p2.y), p2.y)
		hnode.rotation_degrees.y = float(hs[5])
		add_child(hnode)
		town_window_mats.append(built["window_mat"] as StandardMaterial3D)

	# Mossy stone Village Well framing the west side of the cobblestone plaza
	var well_pos := Vector3(tc.x - 5.2, town_y, tc.y + 1.8)
	var well := StyleFactory.create_village_well()
	well.position = well_pos
	well.rotation_degrees.y = 28.0
	add_child(well)

	# Commission Notice Board right on the north side of the plaza
	var nb_pos := Vector3(tc.x - 0.6, town_y, tc.y - 6.6)
	var nb := StyleFactory.create_notice_board()
	nb.position = nb_pos
	add_child(nb)
	interactables.append({
		"id": "notice_board",
		"kind": "board",
		"name": "城镇委托公告板",
		"prompt": "查看/交付委托",
		"pos": nb_pos
	})

	# Warm Campfire with cauldron & sitting logs in plaza center-east
	var cf_pos := Vector3(tc.x + 2.8, town_y, tc.y + 1.8)
	var cf := StyleFactory.create_campfire()
	var cf_root: Node3D = cf["root"]
	cf_root.position = cf_pos
	add_child(cf_root)
	campfire_flame = cf["flame"] as MeshInstance3D
	campfire_light = cf["light"] as OmniLight3D
	interactables.append({
		"id": "campfire",
		"kind": "campfire",
		"name": "小镇篝火",
		"prompt": "休整过夜（回满状态）",
		"pos": cf_pos
	})

	# 3 Detailed Articulated 3D Villager NPCs
	var npc_specs := [
		["npc_mayor", "mayor", "镇长 艾琳", "交谈", tc + Vector2(-5.4, -3.8), 35.0],
		["npc_smith", "shop", "铁匠巴顿 & 杂货铺", "交易 / 强化武器", tc + Vector2(4.8, -3.6), -36.0],
		["npc_inn", "inn", "旅馆老板 米拉", "打听消息 / 补给", tc + Vector2(5.4, 1.1), -64.0]
	]
	for ns in npc_specs:
		var p2: Vector2 = ns[4]
		var npc_pos := Vector3(p2.x, WorldMath.get_height(p2.x, p2.y), p2.y)
		var role_key := "smith" if String(ns[1]) == "shop" else String(ns[1])
		var rig := StyleFactory.create_npc_rig(role_key)
		var nroot: Node3D = rig["root"]
		nroot.position = npc_pos
		var yaw_rad := deg_to_rad(float(ns[5]))
		nroot.rotation.y = yaw_rad
		rig["base_yaw"] = yaw_rad
		add_child(nroot)
		town_npc_rigs.append(rig)
		interactables.append({
			"id": String(ns[0]),
			"kind": String(ns[1]),
			"name": String(ns[2]),
			"prompt": String(ns[3]),
			"pos": npc_pos
		})

	# Curved wrought-iron Ghibli street lanterns framing the plaza
	var lantern_specs := [
		[tc + Vector2(-5.8, 5.4), 35.0],
		[tc + Vector2(3.6, -6.4), -155.0],
		[tc + Vector2(-7.8, -1.5), 85.0],
		[tc + Vector2(7.6, -0.5), -95.0]
	]
	for ls in lantern_specs:
		var lp: Vector2 = ls[0]
		var built_l := StyleFactory.create_street_lantern()
		var lnode: Node3D = built_l["root"]
		lnode.position = Vector3(lp.x, WorldMath.get_height(lp.x, lp.y), lp.y)
		lnode.rotation_degrees.y = float(ls[1])
		add_child(lnode)
		town_lantern_lights.append(built_l["light"] as OmniLight3D)

	# Fluffy town perimeter flower bushes softening the plaza borders
	var town_bush_mat := StyleFactory.make_foliage_mat(Color("#f0ea56"), Color("#99b044"), Color("#3c6b4e"), false)
	canopy_materials.append(town_bush_mat)
	for bp in [tc + Vector2(-3.8, -7.8), tc + Vector2(2.6, -7.8), tc + Vector2(-8.6, 5.8), tc + Vector2(8.2, 6.2)]:
		var tb := StyleFactory.create_meadow_bush(town_bush_mat, 0.92, bp.x * 19.0)
		tb.position = Vector3(bp.x, WorldMath.get_height(bp.x, bp.y), bp.y)
		add_child(tb)


func _build_ambient_particles() -> void:
	# Floating golden sun-motes / pollen drifting lazily across the meadow
	sun_motes = GPUParticles3D.new()
	sun_motes.name = "GoldenPollen"
	sun_motes.amount = 140
	sun_motes.lifetime = 8.0
	sun_motes.position = Vector3(0.0, 2.8, 0.0)
	sun_motes.visibility_aabb = AABB(Vector3(-60, -4, -60), Vector3(120, 14, 120))
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(52.0, 2.2, 52.0)
	pmat.direction = Vector3(1.0, 0.15, 0.5)
	pmat.spread = 35.0
	pmat.gravity = Vector3(0.0, 0.05, 0.0)
	pmat.initial_velocity_min = 0.35
	pmat.initial_velocity_max = 0.85
	pmat.scale_min = 0.06
	pmat.scale_max = 0.13
	sun_motes.process_material = pmat

	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 4
	m.rings = 2
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color("#fff6b0")
	smat.emission_enabled = true
	smat.emission = Color("#ffe985")
	smat.emission_energy_multiplier = 1.8
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material = smat
	sun_motes.draw_pass_1 = m
	add_child(sun_motes)

	# Evening/night meadow fireflies
	fireflies = GPUParticles3D.new()
	fireflies.name = "NightFireflies"
	fireflies.amount = 90
	fireflies.lifetime = 6.5
	fireflies.emitting = false
	fireflies.position = Vector3(0.0, 2.0, 0.0)
	fireflies.visibility_aabb = AABB(Vector3(-60, -4, -60), Vector3(120, 14, 120))
	var fmat := ParticleProcessMaterial.new()
	fmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fmat.emission_box_extents = Vector3(50.0, 1.8, 50.0)
	fmat.gravity = Vector3.ZERO
	fmat.initial_velocity_min = 0.25
	fmat.initial_velocity_max = 0.65
	fmat.spread = 180.0
	fmat.scale_min = 0.09
	fmat.scale_max = 0.16
	fireflies.process_material = fmat

	var fm := SphereMesh.new()
	fm.radius = 0.5
	fm.height = 1.0
	fm.radial_segments = 4
	fm.rings = 2
	var f_draw := StandardMaterial3D.new()
	f_draw.albedo_color = Color("#d8ff82")
	f_draw.emission_enabled = true
	f_draw.emission = Color("#c8ff66")
	f_draw.emission_energy_multiplier = 2.8
	f_draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.material = f_draw
	fireflies.draw_pass_1 = fm
	add_child(fireflies)
