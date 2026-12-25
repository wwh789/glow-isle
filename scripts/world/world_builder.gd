class_name WorldBuilder
extends Node3D

## Builds the seamless 168m x 168m Ghibli open meadow, 18,000+ GPU MultiMesh wind-blown grass tufts,
## canopy-fading trees, jumpable flower hedges, gatherable nodes, 90m x 80m Pelican-Town Elvia Town
## with winding cobblestone lanes, NE->SW creek & 2 arch bridges, NavigationRegion3D, 6 scheduled NPCs,
## and full day/night lighting.

const TERRAIN_SHADER := preload("res://shaders/terrain_meadow.gdshader")
const GRASS_SHADER := preload("res://shaders/wind_grass.gdshader")
const CREEK_WATER_SHADER := preload("res://shaders/creek_water.gdshader")
const TownNpcAgentScript := preload("res://scripts/entities/town_npc_agent.gd")

var splat_texture: ImageTexture
var height_texture: ImageTexture
var terrain_mat: ShaderMaterial
var grass_mat: ShaderMaterial
var canopy_materials: Array[ShaderMaterial] = []

var sun_light: DirectionalLight3D
var world_env: WorldEnvironment
var env_res: Environment
var sky_mat: ProceduralSkyMaterial

var town_root: Node3D
var town_nav_region: NavigationRegion3D
var town_nav_baked: bool = false
var town_nav_poly_count: int = 0

var town_window_mats: Array[StandardMaterial3D] = []
var town_lantern_lights: Array[OmniLight3D] = []
var mill_windmill_hub: Node3D = null
var farm_garden_rig: Dictionary = {}
var well_fox_interactable: Dictionary = {}
var well_berry_interactable: Dictionary = {}
var grass_mmi: MultiMeshInstance3D = null
var wildflower_mmi: MultiMeshInstance3D = null
var _wildflower_total: int = 0
var _grass_density: String = "high"
var campfire_flame: MeshInstance3D
var campfire_light: OmniLight3D
var fireflies: GPUParticles3D
var sun_motes: GPUParticles3D

var interactables: Array[Dictionary] = []
var gather_nodes: Array[Dictionary] = []
var town_npc_rigs: Array[Dictionary] = []
var town_npcs: Array = [] # Array[TownNpcAgent]

var _elapsed: float = 0.0
var _green_canopy_mat: ShaderMaterial
var _deep_canopy_mat: ShaderMaterial
var _autumn_canopy_mat: ShaderMaterial
var _trunk_mat: ShaderMaterial


func build_world() -> void:
	splat_texture = WorldMath.generate_splat_texture(512)
	height_texture = WorldMath.generate_height_texture(512)
	_setup_atmosphere()
	_build_terrain_mesh()
	_build_wind_grass_sea()
	_build_world_boundaries()
	_populate_meadow_and_woodland()
	_populate_bee_glade_hedges()
	_build_elvia_town()
	_build_ambient_particles()
	update_day_night(GameState.time_hours)


func update_world(delta: float, player_pos: Vector3, camera_pos: Vector3, focus_pos: Vector3 = Vector3.INF, dialogue_open: bool = false) -> void:
	_elapsed += delta
	var cam_xz := Vector2(focus_pos.x, focus_pos.z) if focus_pos.is_finite() else Vector2(player_pos.x, player_pos.z)
	if grass_mat != null:
		grass_mat.set_shader_parameter("player_pos", player_pos)
		grass_mat.set_shader_parameter("cam_focus_xz", cam_xz)
	for cm in canopy_materials:
		cm.set_shader_parameter("player_pos", player_pos)
		cm.set_shader_parameter("camera_pos", camera_pos)

	# Spin Lilian's orange windmill gently once repaired (subtle creak wobble beforehand!)
	if mill_windmill_hub != null:
		if GameState.completed_quests.has("ch1_mill_reopen"):
			mill_windmill_hub.rotation.x += delta * 0.95
		else:
			mill_windmill_hub.rotation.x = sin(_elapsed * 1.4) * 0.03

	# Flicker town campfire smoothly
	if campfire_flame != null:
		var pulse := 1.0 + sin(_elapsed * 11.0) * 0.1 + cos(_elapsed * 17.0) * 0.06
		campfire_flame.scale = Vector3(1.0, pulse, 1.0)
		campfire_flame.rotation.y += delta * 1.4
	if campfire_light != null:
		campfire_light.light_energy = 1.45 + sin(_elapsed * 9.5) * 0.22

	# Update autonomous Pelican-Town scheduled NPCs & sync their live interactable positions!
	for npc in town_npcs:
		if is_instance_valid(npc):
			npc.step_npc(delta, player_pos, town_npcs, dialogue_open, GameState.time_hours)
	for entry in interactables:
		if entry.has("node") and is_instance_valid(entry["node"]):
			entry["pos"] = (entry["node"] as Node3D).global_position
	if not well_fox_interactable.is_empty():
		well_fox_interactable["enabled"] = not GameState.has_pet(GameState.PET_WIND_FOX_ID)
	if not well_berry_interactable.is_empty():
		well_berry_interactable["enabled"] = GameState.can_pick_well_berries()

	# Gentle breeze sway on sprouted & mature crops inside SunnyFarmGarden
	if not farm_garden_rig.is_empty():
		var plots_vis: Array = farm_garden_rig.get("plots", [])
		for idx in plots_vis.size():
			var pv: Dictionary = plots_vis[idx]
			var sway := sin(_elapsed * 2.4 + float(idx) * 1.1) * 0.045
			for gkey in ["sprout_berry", "sprout_melon", "mature_berry", "mature_melon"]:
				var gn: Node3D = pv[gkey]
				if gn.visible:
					gn.rotation.z = sway

	# Respawn depleted gather nodes after 28s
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


func snap_npcs_to_clock(hours: float = -1.0) -> void:
	var h := GameState.time_hours if hours < 0.0 else hours
	var slot: String = TownNpcAgentScript.get_time_slot(h)
	for npc in town_npcs:
		if is_instance_valid(npc):
			npc.snap_to_time_slot(slot)
	for entry in interactables:
		if entry.has("node") and is_instance_valid(entry["node"]):
			entry["pos"] = (entry["node"] as Node3D).global_position


func get_town_npc(canonical_id: String) -> Node3D:
	for npc in town_npcs:
		if is_instance_valid(npc) and String(npc.npc_id) == canonical_id:
			return npc
	return null


func update_day_night(hours: float) -> void:
	if sun_light == null or env_res == null or sky_mat == null:
		return

	# Keyframe blending across dawn(6), sunny morning/afternoon(8..16.5), dusk(18.5..20), tranquil night(20..5)
	var night_factor := 0.0
	var dusk_factor := 0.0
	if hours >= 17.0 and hours < 20.5:
		dusk_factor = sin(((hours - 17.0) / 3.5) * PI)
		night_factor = smoothstep(18.8, 20.5, hours)
	elif hours >= 20.5 or hours < 5.0:
		night_factor = 1.0
	elif hours >= 5.0 and hours < 8.0:
		dusk_factor = sin(((hours - 5.0) / 3.0) * PI) * 0.65
		night_factor = 1.0 - smoothstep(5.0, 6.8, hours)

	var sun_col := Color("#fff5db").lerp(Color("#ff9b59"), dusk_factor).lerp(Color("#7fa2e0"), night_factor)
	var sun_energy := lerpf(0.84, 0.30, night_factor)
	sun_light.light_color = sun_col
	sun_light.light_energy = sun_energy

	var pitch := lerpf(-42.0, -29.0, dusk_factor)
	sun_light.rotation_degrees = Vector3(pitch, -42.0 + (hours - 15.5) * 4.0, 0.0)

	var sky_top := Color("#5aaee0").lerp(Color("#d97859"), dusk_factor).lerp(Color("#15203b"), night_factor)
	var sky_hor := Color("#c9ebef").lerp(Color("#f7b874"), dusk_factor).lerp(Color("#253759"), night_factor)
	sky_mat.sky_top_color = sky_top
	sky_mat.sky_horizon_color = sky_hor
	sky_mat.ground_horizon_color = sky_hor.darkened(0.25)

	env_res.ambient_light_color = Color("#7ca890").lerp(Color("#c98862"), dusk_factor).lerp(Color("#2f4670"), night_factor)
	env_res.ambient_light_energy = lerpf(0.24, 0.17, night_factor)
	env_res.ambient_light_sky_contribution = 0.0
	env_res.fog_light_color = sky_hor
	env_res.fog_density = lerpf(0.0010, 0.0034, night_factor)

	if terrain_mat != null:
		terrain_mat.set_shader_parameter("cloud_strength", lerpf(0.68, 0.10, night_factor))
	if grass_mat != null:
		grass_mat.set_shader_parameter("cloud_strength", lerpf(0.68, 0.10, night_factor))

	for wm in town_window_mats:
		wm.emission_energy_multiplier = 0.25 + (dusk_factor * 0.85 + night_factor * 1.65)
	for ll in town_lantern_lights:
		ll.light_energy = 0.10 + (dusk_factor * 0.78 + night_factor * 1.50)
	if fireflies != null:
		fireflies.emitting = night_factor > 0.25 or dusk_factor > 0.35


func sync_farm_visuals() -> void:
	if farm_garden_rig.is_empty():
		return
	StyleFactory.update_farm_garden_visuals(farm_garden_rig, GameState.farm_plots, GameState.get_unlocked_farm_plot_count())


func get_farm_plot_world_pos(plot_idx: int) -> Vector3:
	if not farm_garden_rig.is_empty():
		var plots_vis: Array = farm_garden_rig.get("plots", [])
		if plot_idx >= 0 and plot_idx < plots_vis.size():
			var pv: Dictionary = plots_vis[plot_idx]
			var rn: Node3D = pv.get("root", null)
			if rn != null and is_instance_valid(rn):
				return rn.global_position + Vector3(0.0, 0.65, 0.0)
	return Vector3(WorldMath.FARM_GARDEN_CENTER.x, WorldMath.TOWN_PLATEAU_Y + 0.65, WorldMath.FARM_GARDEN_CENTER.y)


func apply_graphics_settings(grass_density: String, shadows_enabled: bool) -> void:
	var norm_density := grass_density if (grass_density == "high" or grass_density == "medium" or grass_density == "low") else "high"
	_grass_density = norm_density
	if grass_mmi != null and is_instance_valid(grass_mmi):
		grass_mmi.multimesh = _create_grass_multimesh(norm_density)
	if wildflower_mmi != null and is_instance_valid(wildflower_mmi) and wildflower_mmi.multimesh != null:
		var ratio := 1.0 if norm_density == "high" else (0.65 if norm_density == "medium" else 0.35)
		wildflower_mmi.multimesh.visible_instance_count = maxi(0, roundi(float(_wildflower_total) * ratio))
	if sun_light != null and is_instance_valid(sun_light):
		sun_light.shadow_enabled = shadows_enabled


func register_well_fox_interactable(fox_node: Node3D) -> void:
	if not well_fox_interactable.is_empty():
		interactables.erase(well_fox_interactable)
	well_fox_interactable = {
		"id": "well_fox",
		"kind": "well_fox",
		"name": "古石井旁的幼年风铃狐",
		"prompt": "喂食林间甜莓收养",
		"pos": fox_node.global_position,
		"node": fox_node,
		"radius": 3.4,
		"enabled": not GameState.has_pet(GameState.PET_WIND_FOX_ID)
	}
	interactables.append(well_fox_interactable)


func get_nearest_interactable(pos: Vector3, max_dist: float = 3.6) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 9999.0
	for entry in interactables:
		if not bool(entry.get("enabled", true)):
			continue
		var ep: Vector3 = (entry["node"] as Node3D).global_position if (entry.has("node") and is_instance_valid(entry["node"])) else (entry["pos"] as Vector3)
		var limit := maxf(max_dist, float(entry.get("radius", max_dist)))
		var d := Vector2(ep.x - pos.x, ep.z - pos.z).length()
		if d < limit and d < best_d:
			best_d = d
			entry["pos"] = ep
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
	sun_light.directional_shadow_max_distance = 135.0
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
	env_res.fog_density = 0.0012
	env_res.fog_light_color = Color("#cdeae4")
	world_env.environment = env_res
	add_child(world_env)


func _build_terrain_mesh() -> void:
	var res := 150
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
		var wz := WorldMath.WORLD_MIN.y + float(iz) * step
		for ix in range(res + 1):
			var wx := WorldMath.WORLD_MIN.x + float(ix) * step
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

			st.set_normal(norms[i00]); st.set_uv(uvs[i00]); st.add_vertex(verts[i00])
			st.set_normal(norms[i10]); st.set_uv(uvs[i10]); st.add_vertex(verts[i10])
			st.set_normal(norms[i11]); st.set_uv(uvs[i11]); st.add_vertex(verts[i11])

			st.set_normal(norms[i00]); st.set_uv(uvs[i00]); st.add_vertex(verts[i00])
			st.set_normal(norms[i11]); st.set_uv(uvs[i11]); st.add_vertex(verts[i11])
			st.set_normal(norms[i01]); st.set_uv(uvs[i01]); st.add_vertex(verts[i01])

	var mesh := st.commit()
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = TERRAIN_SHADER
	terrain_mat.set_shader_parameter("splat_map", splat_texture)
	terrain_mat.set_shader_parameter("world_min", WorldMath.WORLD_MIN)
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


var _grass_tuft_mesh: ArrayMesh = null


func _create_grass_multimesh(density: String) -> MultiMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261223
	var cols := 124
	var rows := 112
	var scl_mult := 1.0
	if density == "medium":
		cols = 88
		rows = 80
		scl_mult = 1.08
	elif density == "low":
		cols = 54
		rows = 48
		scl_mult = 1.16

	var patch_w := 34.0
	var patch_d := 28.0
	var total := cols * rows

	if _grass_tuft_mesh == null:
		_grass_tuft_mesh = _make_grass_tuft_mesh()

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _grass_tuft_mesh
	mm.instance_count = total

	var idx := 0
	for iz in rows:
		var base_z := (float(iz) + 0.5) / float(rows) * patch_d - patch_d * 0.5
		for ix in cols:
			var base_x := (float(ix) + 0.5) / float(cols) * patch_w - patch_w * 0.5
			var jx := base_x + rng.randf_range(-0.14, 0.14)
			var jz := base_z + rng.randf_range(-0.14, 0.14)
			var scl := rng.randf_range(0.84, 1.24) * scl_mult
			var yaw := rng.randf_range(0.0, TAU)
			mm.set_instance_transform(idx, Transform3D.IDENTITY)
			mm.set_instance_custom_data(idx, Color(jx, jz, scl, yaw))
			idx += 1
	return mm


func _build_wind_grass_sea() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261224
	var patch_w := 34.0
	var patch_d := 28.0
	var mm := _create_grass_multimesh(_grass_density)

	grass_mat = ShaderMaterial.new()
	grass_mat.shader = GRASS_SHADER
	grass_mat.set_shader_parameter("grass_tex", PainterlyTextures.get_grass_tuft_texture())
	grass_mat.set_shader_parameter("height_map", height_texture)
	grass_mat.set_shader_parameter("splat_map", splat_texture)
	grass_mat.set_shader_parameter("patch_size", Vector2(patch_w, patch_d))
	grass_mat.set_shader_parameter("world_min", WorldMath.WORLD_MIN)
	grass_mat.set_shader_parameter("world_max", WorldMath.WORLD_MAX)
	grass_mat.set_shader_parameter("world_size", WorldMath.WORLD_SIZE)
	grass_mat.set_shader_parameter("height_min", WorldMath.HEIGHT_MIN)
	grass_mat.set_shader_parameter("height_range", WorldMath.HEIGHT_RANGE)
	grass_mat.set_shader_parameter("cam_focus_xz", WorldMath.START_POS)

	grass_mmi = MultiMeshInstance3D.new()
	grass_mmi.name = "WindGrassSea"
	grass_mmi.multimesh = mm
	grass_mmi.material_override = grass_mat
	grass_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Wide custom AABB covers the full 168m x 168m NE-expanded world!
	grass_mmi.custom_aabb = AABB(Vector3(-80.0, -10.0, -130.0), Vector3(210.0, 30.0, 210.0))
	add_child(grass_mmi)

	# Delicate sunlit meadow wildflowers scattered lightly across wild meadow + town lawn margins
	var fl_xforms: Array[Transform3D] = []
	var fl_cols: Array[Color] = []
	var palette := [Color("#fff7c2"), Color("#f2ea68"), Color("#ffe0e8"), Color("#c8e8ff")]
	for _j in 520:
		var fx := rng.randf_range(WorldMath.WORLD_MIN.x + 8.0, WorldMath.WORLD_MAX.x - 8.0)
		var fz := rng.randf_range(WorldMath.WORLD_MIN.y + 8.0, WorldMath.WORLD_MAX.y - 8.0)
		if WorldMath.get_road_factor(fx, fz) > 0.16 or WorldMath.get_plaza_factor(fx, fz) > 0.10 or WorldMath.get_creek_factor(fx, fz) > 0.12:
			continue
		var fy := WorldMath.get_height(fx, fz) + (0.20 if WorldMath.is_in_town_rect(fx, fz) else 0.30)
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
	_wildflower_total = fl_xforms.size()
	for k in fl_xforms.size():
		fl_mm.set_instance_transform(k, fl_xforms[k])
		fl_mm.set_instance_color(k, fl_cols[k])
	wildflower_mmi = MultiMeshInstance3D.new()
	wildflower_mmi.name = "MeadowWildflowers"
	wildflower_mmi.multimesh = fl_mm
	var fl_mat := StandardMaterial3D.new()
	fl_mat.vertex_color_use_as_albedo = true
	fl_mat.roughness = 0.95
	wildflower_mmi.material_override = fl_mat
	wildflower_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wildflower_mmi)


func _build_world_boundaries() -> void:
	# Soft outer perimeter walls framing the 168m x 168m NE-expanded world (x: -56..+104, z: -104..+56)
	var bound := StaticBody3D.new()
	bound.name = "WorldBoundary"
	bound.collision_layer = 1 << 3
	bound.collision_mask = 0
	bound.set_meta("surface", "boundary")
	var sides := [
		[Vector3(24.0, 4.0, -104.5), Vector3(166.0, 10.0, 2.0)],
		[Vector3(24.0, 4.0, 56.0), Vector3(166.0, 10.0, 2.0)],
		[Vector3(-56.0, 4.0, -24.0), Vector3(2.0, 10.0, 166.0)],
		[Vector3(104.5, 4.0, -24.0), Vector3(2.0, 10.0, 166.0)]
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

	_green_canopy_mat = StyleFactory.make_foliage_mat(Color("#c5d669"), Color("#64a34d"), Color("#385c45"), true)
	_deep_canopy_mat = StyleFactory.make_foliage_mat(Color("#a9c45a"), Color("#4b8045"), Color("#2e4d3a"), true)
	_autumn_canopy_mat = StyleFactory.make_foliage_mat(Color("#f0b854"), Color("#d67b3c"), Color("#7d4029"), true)
	canopy_materials.append_array([_green_canopy_mat, _deep_canopy_mat, _autumn_canopy_mat])

	_trunk_mat = StyleFactory.make_cel_mat(Color("#7a5539"), 0.14)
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

	# 2. Sunny Meadow Framing Trees (preserved 100% verbatim!)
	var meadow_trees := [
		Vector2(-10.5, 22.0), Vector2(10.5, 20.5), Vector2(-12.5, 8.5),
		Vector2(13.0, -14.0), Vector2(-4.5, -10.5), Vector2(20.0, -2.5),
		Vector2(-24.0, 32.0), Vector2(-6.0, 34.0), Vector2(12.0, 38.0)
	]
	for tp in meadow_trees:
		var tree := StyleFactory.create_ghibli_tree(_green_canopy_mat, _trunk_mat, rng.randf_range(0.95, 1.22), rng)
		tree.position = Vector3(tp.x, WorldMath.get_height(tp.x, tp.y), tp.y)
		add_child(tree)

	# 3. Shady Emerald Woodland Grove (West / North-West zone — preserved 100%!)
	for _i in 30:
		var wx := rng.randf_range(-49.0, -13.0)
		var wz := rng.randf_range(-46.0, 14.0)
		if WorldMath.get_road_factor(wx, wz) > 0.25 or WorldMath.get_creek_factor(wx, wz) > 0.15:
			continue
		var mat := _autumn_canopy_mat if rng.randf() < 0.16 else (_deep_canopy_mat if rng.randf() < 0.6 else _green_canopy_mat)
		var tree := StyleFactory.create_ghibli_tree(mat, _trunk_mat, rng.randf_range(1.0, 1.4), rng)
		tree.position = Vector3(wx, WorldMath.get_height(wx, wz), wz)
		add_child(tree)

	# 4. Outer Scenic Rim Trees framing the 168m x 168m perimeter (kept clear of town, creek & roads)
	for _i in 44:
		var side := rng.randi() % 4
		var wx := 0.0
		var wz := 0.0
		match side:
			0: wx = rng.randf_range(-52.0, 100.0); wz = rng.randf_range(-102.5, -99.5)
			1: wx = rng.randf_range(-52.0, 100.0); wz = rng.randf_range(47.0, 53.5)
			2: wx = rng.randf_range(-53.5, -47.0); wz = rng.randf_range(-98.0, 52.0)
			3: wx = rng.randf_range(99.5, 103.0); wz = rng.randf_range(-98.0, 52.0)
		if WorldMath.get_road_factor(wx, wz) > 0.20 or WorldMath.get_creek_factor(wx, wz) > 0.12 or WorldMath.is_in_town_rect(wx, wz, 0.5):
			continue
		var mat := _autumn_canopy_mat if rng.randf() < 0.22 else _green_canopy_mat
		var tree := StyleFactory.create_ghibli_tree(mat, _trunk_mat, rng.randf_range(1.05, 1.45), rng)
		tree.position = Vector3(wx, WorldMath.get_height(wx, wz), wz)
		add_child(tree)

	# 5. Smooth roadside & meadow boulders (preserved verbatim!)
	var boulder_spots := [
		Vector2(-7.5, 16.5), Vector2(9.2, 8.2), Vector2(18.5, -13.0),
		Vector2(-18.0, 21.0), Vector2(2.5, 25.0), Vector2(-11.0, -2.0),
		Vector2(24.0, 5.0), Vector2(36.0, 12.0), Vector2(-34.0, 8.0)
	]
	for bp in boulder_spots:
		var b := StyleFactory.create_boulder(rng.randf_range(0.8, 1.25), stone_mat, true)
		b.position = Vector3(bp.x, WorldMath.get_height(bp.x, bp.y), bp.y)
		add_child(b)

	# 6. Gatherable Berry Bushes, Fallen Branches, and Iron Ore Rocks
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
			dot.radius = 0.09; dot.height = 0.16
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
		StyleFactory.add_mesh(pile, log_m, _trunk_mat, Vector3(0, 0.15, 0), Vector3(0, 18, 86))
		StyleFactory.add_mesh(pile, log_m, _trunk_mat, Vector3(0.1, 0.24, 0.1), Vector3(0, 74, 82))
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

	# 7. Signature fluffy sunlit yellow-green flower bushes in meadow
	var yellow_bush_mat := StyleFactory.make_foliage_mat(Color("#f4ef56"), Color("#a2b843"), Color("#3f6f51"), false)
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

	var shade_tree := StyleFactory.create_ghibli_tree(_deep_canopy_mat, _trunk_mat, 1.55, rng)
	shade_tree.position = Vector3(-12.2, WorldMath.get_height(-12.2, 17.8), 17.8)
	add_child(shade_tree)


func _populate_bee_glade_hedges() -> void:
	var hedge_mat := StyleFactory.make_foliage_mat(Color("#f2ee58"), Color("#9eb544"), Color("#3d6d4e"), false)
	var autumn_hedge_mat := StyleFactory.make_foliage_mat(Color("#f5b856"), Color("#d67c3c"), Color("#7d4029"), false)
	canopy_materials.append_array([hedge_mat, autumn_hedge_mat])

	var hedge_specs := [
		[Vector2(16.0, 11.5), 7.0, 0.0, false],
		[Vector2(27.0, 11.5), 7.5, 0.0, false],
		[Vector2(37.0, 14.5), 6.0, 28.0, true],
		[Vector2(12.5, 21.0), 8.0, 90.0, false],
		[Vector2(15.5, 31.5), 7.5, 22.0, true],
		[Vector2(24.5, 21.0), 5.8, -12.0, false],
		[Vector2(26.5, 35.0), 9.0, 0.0, false],
		[Vector2(39.0, 25.5), 9.0, 88.0, false],
		[Vector2(5.0, 16.5), 4.6, -15.0, false]
	]
	for h in hedge_specs:
		var pos2: Vector2 = h[0]
		var hedge := StyleFactory.create_jumpable_hedge(float(h[1]), autumn_hedge_mat if bool(h[3]) else hedge_mat, bool(h[3]))
		hedge.position = Vector3(pos2.x, WorldMath.get_height(pos2.x, pos2.y), pos2.y)
		hedge.rotation_degrees.y = float(h[2])
		add_child(hedge)


func _build_elvia_town() -> void:
	## 90m x 80m Pelican-Town style Elvia Town (x: 12..102, z: -100..-20):
	## Grass lawn base + winding cobblestone lanes + NE->SW creek + 2 wood-stone arch bridges
	## + 5 distinct districts + baked NavigationRegion3D + 6 scheduled TownNpcAgents!
	var rng := RandomNumberGenerator.new()
	rng.seed = 7890
	var town_y := WorldMath.TOWN_PLATEAU_Y

	town_root = Node3D.new()
	town_root.name = "ElviaTownRoot"
	add_child(town_root)

	town_nav_region = NavigationRegion3D.new()
	town_nav_region.name = "TownNavRegion"
	town_root.add_child(town_nav_region)

	var nav_src := Node3D.new()
	nav_src.name = "NavSourceGeometry"
	town_nav_region.add_child(nav_src)

	# 1. Town Walkable Floor sub-mesh (Layer 8 strictly for NavigationMesh baking; excludes sunken creek!)
	_build_town_nav_floor(nav_src)

	# 2. Flowing NE -> SW Creek Water Ribbon + Creek Bank Colliders (gaps cleanly left open at both bridges!)
	_build_town_creek_water(town_root)
	_build_creek_bank_barriers(nav_src)

	# 3. 2 Single-Source-of-Truth Wood-Stone Arch Bridges (North Bridge & South Bridge)
	var bridges_node := Node3D.new()
	bridges_node.name = "Bridges"
	nav_src.add_child(bridges_node)
	for br in WorldMath.BRIDGES:
		var bridge_root := StyleFactory.create_arch_bridge(br)
		bridge_root.name = String(br["id"])
		bridges_node.add_child(bridge_root)

	# 4. Five Pelican-Town Districts (Buildings)
	var bld_node := Node3D.new()
	bld_node.name = "Buildings"
	nav_src.add_child(bld_node)
	var houses := [
		# [pos2, roof_color, width, depth, wall_h, yaw_deg, variant, name]
		[Vector2(46.0, -84.0), Color("#c65e44"), 6.0, 4.6, 3.0, 12.0, "hall", "TownHall"],
		[Vector2(25.0, -65.5), Color("#d9843b"), 5.4, 4.2, 2.8, 68.0, "bakery", "OrangeWindmill"],
		[Vector2(87.5, -68.5), Color("#54789c"), 6.0, 4.6, 3.0, -52.0, "smith", "RiversideBlacksmith"],
		[Vector2(87.0, -45.0), Color("#668f54"), 5.6, 4.4, 2.9, -78.0, "inn", "CozyInn"],
		[Vector2(58.5, -24.0), Color("#7d618f"), 5.2, 4.2, 2.8, -160.0, "scholar", "ScholarCottage"]
	]
	for hs in houses:
		var p2: Vector2 = hs[0]
		var built := StyleFactory.create_town_house(hs[1] as Color, float(hs[2]), float(hs[3]), float(hs[4]), String(hs[6]))
		var hnode: Node3D = built["root"]
		hnode.name = String(hs[7])
		hnode.position = Vector3(p2.x, town_y, p2.y)
		hnode.rotation_degrees.y = float(hs[5])
		bld_node.add_child(hnode)
		town_window_mats.append(built["window_mat"] as StandardMaterial3D)
		if built.get("windmill_hub", null) != null:
			mill_windmill_hub = built["windmill_hub"] as Node3D

	var props_node := Node3D.new()
	props_node.name = "TownLandmarksAndDecor"
	nav_src.add_child(props_node)

	# SW Timber & Stone Welcome Archway straddling MAIN_ROAD entrance
	var arch_p := Vector2(35.5, -24.0)
	var arch_built := StyleFactory.create_town_archway()
	var arch_root: Node3D = arch_built["root"]
	arch_root.name = "WelcomeArchway"
	arch_root.position = Vector3(arch_p.x, WorldMath.get_height(arch_p.x, arch_p.y), arch_p.y)
	arch_root.rotation_degrees.y = -48.0
	props_node.add_child(arch_root)
	town_lantern_lights.append(arch_built["light"] as OmniLight3D)

	# District 1: Central Mossy Stone Well + 4-Corner Blooming Flowerbed Ring + Notice Board
	var well_pos := Vector3(50.0, town_y, -66.0)
	var well := StyleFactory.create_village_well()
	well.name = "CentralMossyWell"
	well.position = well_pos
	well.rotation_degrees.y = 18.0
	props_node.add_child(well)
	var well_ring := StyleFactory.create_well_flowerbed_ring(3.25)
	well_ring.position = well_pos
	props_node.add_child(well_ring)

	# Wellside sweet berry shrub & basket (lets players directly gather 2 sweet berries for adopting Wind-Bell Fox!)
	var wberry_pos := Vector3(52.4, town_y, -64.4)
	var wberry := StyleFactory.create_wellside_berry_bush()
	wberry.name = "WellsideBerryBush"
	wberry.position = wberry_pos
	props_node.add_child(wberry)
	well_berry_interactable = {
		"id": "well_berries",
		"kind": "well_berries",
		"name": "井畔甜莓丛",
		"prompt": "直接采摘 2 颗甜莓",
		"pos": wberry_pos,
		"node": wberry,
		"radius": 3.4,
		"enabled": GameState.can_pick_well_berries()
	}
	interactables.append(well_berry_interactable)

	var nb_pos := Vector3(57.5, town_y, -77.5)
	var nb := StyleFactory.create_notice_board()
	nb.name = "CommissionNoticeBoard"
	nb.position = nb_pos
	nb.rotation_degrees.y = -14.0
	props_node.add_child(nb)
	interactables.append({
		"id": "notice_board",
		"kind": "board",
		"name": "城镇委托公告板",
		"prompt": "查看/交付委托",
		"pos": nb_pos
	})

	# District 2: Interactive 6-Plot Sunny Farm Garden beside Lilian's Orange Windmill
	var garden_p := WorldMath.FARM_GARDEN_CENTER
	farm_garden_rig = StyleFactory.create_farm_garden_reserve()
	var garden: Node3D = farm_garden_rig["root"]
	garden.name = "SunnyFarmGarden"
	garden.position = Vector3(garden_p.x, town_y, garden_p.y)
	garden.rotation_degrees.y = 6.0
	props_node.add_child(garden)
	interactables.append({
		"id": "sunny_farm_garden",
		"kind": "farm",
		"name": "暖阳农园",
		"prompt": "播种 / 浇水 / 收获",
		"pos": Vector3(garden_p.x + 1.15, town_y, garden_p.y),
		"radius": 4.8
	})
	if not GameState.farm_changed.is_connected(sync_farm_visuals):
		GameState.farm_changed.connect(sync_farm_visuals)
	if not GameState.quests_changed.is_connected(sync_farm_visuals):
		GameState.quests_changed.connect(sync_farm_visuals)
	sync_farm_visuals()

	# District 4: Inn Striped Umbrella Tea Tables (×3) + Stone Campfire & Stew Cauldron Terrace
	var umbrella_specs := [
		[Vector2(78.8, -50.2), Color("#c95242"), 12.0],
		[Vector2(79.4, -41.0), Color("#4c82ad"), -22.0],
		[Vector2(72.2, -49.2), Color("#58965c"), 34.0]
	]
	for us in umbrella_specs:
		var up2: Vector2 = us[0]
		var tbl := StyleFactory.create_umbrella_tea_table(us[1] as Color)
		tbl.position = Vector3(up2.x, town_y, up2.y)
		tbl.rotation_degrees.y = float(us[2])
		props_node.add_child(tbl)

	var cf_pos := Vector3(68.5, town_y, -38.5)
	var cf := StyleFactory.create_campfire()
	var cf_root: Node3D = cf["root"]
	cf_root.name = "TownCampfireTerrace"
	cf_root.position = cf_pos
	props_node.add_child(cf_root)
	campfire_flame = cf["flame"] as MeshInstance3D
	campfire_light = cf["light"] as OmniLight3D
	interactables.append({
		"id": "campfire",
		"kind": "campfire",
		"name": "小镇篝火露台",
		"prompt": "休整过夜（回满状态）",
		"pos": cf_pos
	})

	# Blooming Flowerbeds framing all 5 districts
	var flowerbed_specs := [
		[Vector2(41.2, -80.4), 2.6, 0.9, 12.0, true],   # Town Hall left
		[Vector2(51.0, -82.0), 2.6, 0.9, 12.0, true],   # Town Hall right
		[Vector2(29.8, -69.8), 2.5, 0.9, 68.0, false],  # Mill north side
		[Vector2(83.2, -57.6), 2.4, 0.9, -12.0, true],  # Blacksmith south path
		[Vector2(83.2, -51.4), 2.5, 0.9, 12.0, false],  # Inn north corner
		[Vector2(83.8, -38.8), 2.5, 0.9, -12.0, false], # Inn south corner
		[Vector2(52.4, -25.8), 2.6, 0.9, 18.0, true],   # Scholar cottage west garden
		[Vector2(63.4, -27.2), 2.4, 0.9, -24.0, true]   # Scholar cottage east garden
	]
	for fb in flowerbed_specs:
		var fp2: Vector2 = fb[0]
		var flb := StyleFactory.create_flowerbed_planter(float(fb[1]), float(fb[2]), bool(fb[4]))
		flb.position = Vector3(fp2.x, town_y, fp2.y)
		flb.rotation_degrees.y = float(fb[3])
		props_node.add_child(flb)

	# Rustic Wooden Fences framing Mill/Farm, Blacksmith yard, Scholar garden & entrance
	var fence_specs := [
		[Vector2(18.0, -58.5), 5.6, 92.0],   # Farm-to-Mill west border
		[Vector2(23.5, -46.8), 5.8, 6.0],    # South edge of Farm Garden
		[Vector2(30.5, -46.5), 3.4, -18.0],  # Farm lane bend
		[Vector2(93.8, -68.0), 6.2, 86.0],   # Blacksmith east fence
		[Vector2(58.5, -19.2), 6.6, 4.0],    # Behind Scholar Cottage
		[Vector2(41.5, -23.0), 4.8, -14.0]   # East of Welcome Archway
	]
	for fn in fence_specs:
		var fnp: Vector2 = fn[0]
		var seg := StyleFactory.create_rustic_fence_segment(float(fn[1]), true)
		seg.position = Vector3(fnp.x, town_y, fnp.y)
		seg.rotation_degrees.y = float(fn[2])
		props_node.add_child(seg)

	# Oak Barrel & Crate Clusters tucked naturally around buildings
	var barrel_specs := [
		[Vector2(40.5, -85.0), 0, 15.0],   # Town Hall west
		[Vector2(27.5, -59.5), 1, 64.0],   # Mill flour sacks & barrels
		[Vector2(83.2, -73.2), 0, -40.0],  # Blacksmith ore & barrels
		[Vector2(91.5, -62.0), 1, -70.0],  # Blacksmith east corner
		[Vector2(89.0, -39.2), 0, -85.0],  # Inn pantry barrels
		[Vector2(63.2, -22.2), 1, 20.0]    # Scholar supplies
	]
	for bs in barrel_specs:
		var bp2: Vector2 = bs[0]
		var cl := StyleFactory.create_barrel_cluster(int(bs[1]))
		cl.position = Vector3(bp2.x, town_y, bp2.y)
		cl.rotation_degrees.y = float(bs[2])
		props_node.add_child(cl)

	# Cozy Plaza & Creekside Benches
	var bench_specs := [
		[Vector2(44.2, -70.8), 32.0],
		[Vector2(53.4, -71.8), -32.0],
		[Vector2(73.2, -34.2), -145.0],
		[Vector2(61.8, -42.6), 140.0],
		[Vector2(50.2, -32.2), -42.0],
		[Vector2(36.8, -60.2), 62.0]
	]
	for bs in bench_specs:
		var bp2: Vector2 = bs[0]
		var bench := StyleFactory.create_plaza_bench()
		bench.position = Vector3(bp2.x, town_y, bp2.y)
		bench.rotation_degrees.y = float(bs[1])
		props_node.add_child(bench)

	# 10 Curved Wrought-Iron Street Lanterns lighting lanes, bridges, campfire & cottages
	var lantern_specs := [
		[Vector2(40.2, -26.8), -132.0],
		[Vector2(45.5, -48.5), 35.0],
		[Vector2(55.6, -37.2), -145.0],
		[Vector2(34.5, -56.5), 75.0],
		[Vector2(44.8, -65.0), 90.0],
		[Vector2(55.4, -72.0), -135.0],
		[Vector2(63.2, -68.8), 66.0],
		[Vector2(74.8, -60.8), -114.0],
		[Vector2(76.2, -48.2), -85.0],
		[Vector2(65.0, -35.8), 155.0]
	]
	for ls in lantern_specs:
		var lp: Vector2 = ls[0]
		var built_l := StyleFactory.create_street_lantern()
		var lnode: Node3D = built_l["root"]
		lnode.position = Vector3(lp.x, town_y, lp.y)
		lnode.rotation_degrees.y = float(ls[1])
		props_node.add_child(lnode)
		town_lantern_lights.append(built_l["light"] as OmniLight3D)

	# 12 Handcrafted Town Trees (with canopy occlusion fade!) framing Pelican-Town lawns & creek banks
	var town_tree_specs := [
		[Vector2(36.0, -86.5), 1.05, 0],
		[Vector2(63.5, -86.0), 1.12, 1],
		[Vector2(18.5, -75.0), 1.10, 2],
		[Vector2(17.5, -41.5), 1.02, 0],
		[Vector2(38.5, -73.0), 0.92, 0],
		[Vector2(63.0, -74.0), 0.90, 2],
		[Vector2(74.2, -83.5), 1.14, 1],
		[Vector2(95.5, -56.5), 1.08, 0],
		[Vector2(94.5, -34.0), 1.12, 2],
		[Vector2(76.5, -26.5), 1.04, 1],
		[Vector2(48.0, -21.5), 0.96, 0],
		[Vector2(28.0, -25.0), 0.98, 2]
	]
	var canopy_pool := [_green_canopy_mat, _deep_canopy_mat, _autumn_canopy_mat]
	for ts in town_tree_specs:
		var tp2: Vector2 = ts[0]
		if WorldMath.get_creek_factor(tp2.x, tp2.y) > 0.05:
			continue
		var tnode := StyleFactory.create_ghibli_tree(canopy_pool[int(ts[2])], _trunk_mat, float(ts[1]), rng)
		tnode.position = Vector3(tp2.x, WorldMath.get_height(tp2.x, tp2.y), tp2.y)
		props_node.add_child(tnode)

	# Fluffy decorative meadow bushes dotting town garden corners & dry creek banks
	var town_bush_mat := StyleFactory.make_foliage_mat(Color("#f0ea56"), Color("#99b044"), Color("#3c6b4e"), false)
	canopy_materials.append(town_bush_mat)
	for bp in [
		Vector2(39.0, -82.0), Vector2(54.5, -84.0), Vector2(61.5, -79.5),
		Vector2(22.0, -72.0), Vector2(32.0, -43.5), Vector2(59.8, -59.5),
		Vector2(76.2, -74.5), Vector2(92.0, -51.5), Vector2(79.5, -33.5),
		Vector2(66.5, -24.5), Vector2(45.5, -24.0), Vector2(54.2, -52.5)
	]:
		if WorldMath.get_creek_factor(bp.x, bp.y) > 0.06:
			continue
		var tb := StyleFactory.create_meadow_bush(town_bush_mat, rng.randf_range(0.82, 1.05), bp.x * 19.0)
		tb.position = Vector3(bp.x, WorldMath.get_height(bp.x, bp.y), bp.y)
		props_node.add_child(tb)

	# 5. Tag EVERY static collider inside NavSourceGeometry & synchronously bake TownNavRegion!
	_tag_town_nav_colliders(nav_src)
	_bake_town_navmesh()

	# 6. Spawn all 6 Autonomous Scheduled TownNpcAgents!
	_spawn_scheduled_town_npcs()


func _build_town_nav_floor(parent: Node3D) -> void:
	## Dedicated high-res walkable ground sub-mesh strictly for TownNavRegion baking (Layer 8).
	## Omits submerged creek quads so the navmesh connects West & East banks exclusively via the 2 Arch Bridges!
	var min_x := WorldMath.TOWN_MIN.x - 1.5
	var max_x := WorldMath.TOWN_MAX.x + 1.5
	var min_z := WorldMath.TOWN_MIN.y - 1.5
	var max_z := WorldMath.TOWN_MAX.y + 1.5
	var cols := 62
	var rows := 54
	var dx := (max_x - min_x) / float(cols)
	var dz := (max_z - min_z) / float(rows)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in rows:
		var z0 := min_z + float(iz) * dz
		var z1 := z0 + dz
		for ix in cols:
			var x0 := min_x + float(ix) * dx
			var x1 := x0 + dx
			var cx := (x0 + x1) * 0.5
			var cz := (z0 + z1) * 0.5
			# Carve stream bed out of walkable navmesh (the 2 BridgeWalkDeck meshes bridge the gap!)
			if WorldMath.get_creek_factor(cx, cz) > 0.42:
				continue
			var p00 := Vector3(x0, WorldMath.get_height(x0, z0), z0)
			var p10 := Vector3(x1, WorldMath.get_height(x1, z0), z0)
			var p11 := Vector3(x1, WorldMath.get_height(x1, z1), z1)
			var p01 := Vector3(x0, WorldMath.get_height(x0, z1), z1)
			st.set_normal(Vector3.UP); st.add_vertex(p00)
			st.set_normal(Vector3.UP); st.add_vertex(p10)
			st.set_normal(Vector3.UP); st.add_vertex(p11)
			st.set_normal(Vector3.UP); st.add_vertex(p00)
			st.set_normal(Vector3.UP); st.add_vertex(p11)
			st.set_normal(Vector3.UP); st.add_vertex(p01)

	var floor_mesh := st.commit()
	var body := StaticBody3D.new()
	body.name = "TownWalkableFloor"
	body.collision_layer = 1 << 7 # Layer 8: invisible to Hero/Arrows, parsed by TownNavRegion!
	body.collision_mask = 0
	body.add_to_group("town_nav_source")
	var col := CollisionShape3D.new()
	col.shape = floor_mesh.create_trimesh_shape()
	body.add_child(col)
	parent.add_child(body)


func _build_town_creek_water(parent: Node3D) -> void:
	## Animated sparkling ribbon mesh flowing NE -> SW along WorldMath.CREEK_PATH at y = 0.04
	var pts := _sample_smooth_polyline(WorldMath.CREEK_PATH, 7)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := 2.75
	var water_y := 0.04
	var accum_len := 0.0

	var left_pts: Array[Vector3] = []
	var right_pts: Array[Vector3] = []
	var v_coords: Array[float] = []
	for i in pts.size():
		var p: Vector2 = pts[i]
		if i > 0:
			accum_len += p.distance_to(pts[i - 1])
		var p_prev: Vector2 = pts[maxi(0, i - 1)]
		var p_next: Vector2 = pts[mini(pts.size() - 1, i + 1)]
		var tang := (p_next - p_prev).normalized()
		var perp := Vector2(-tang.y, tang.x)
		var l2 := p - perp * half_w
		var r2 := p + perp * half_w
		left_pts.append(Vector3(l2.x, water_y, l2.y))
		right_pts.append(Vector3(r2.x, water_y, r2.y))
		v_coords.append(accum_len * 0.25)

	for i in range(pts.size() - 1):
		var p00 := left_pts[i]
		var p10 := right_pts[i]
		var p11 := right_pts[i + 1]
		var p01 := left_pts[i + 1]
		var v0 := v_coords[i]
		var v1 := v_coords[i + 1]
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, v0)); st.add_vertex(p00)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, v0)); st.add_vertex(p10)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, v1)); st.add_vertex(p11)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, v0)); st.add_vertex(p00)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, v1)); st.add_vertex(p11)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, v1)); st.add_vertex(p01)

	var water_mesh := st.commit()
	var wmat := ShaderMaterial.new()
	wmat.shader = CREEK_WATER_SHADER
	var mi := MeshInstance3D.new()
	mi.name = "TownCreekWater"
	mi.mesh = water_mesh
	mi.material_override = wmat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _build_creek_bank_barriers(parent: Node3D) -> void:
	## Invisible creek water barriers preventing Player & NPCs from wading or slipping diagonally into the stream
	## while leaving BOTH Wood-Stone Arch Bridge crossings 100% open!
	var pts := _sample_smooth_polyline(WorldMath.CREEK_PATH, 12)
	var body := StaticBody3D.new()
	body.name = "CreekBankBarriers"
	body.collision_layer = 1 << 3
	body.collision_mask = 0
	body.set_meta("surface", "water")
	body.add_to_group("town_nav_source")

	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var mid := (a + b) * 0.5
		if WorldMath.is_on_any_bridge(mid.x, mid.y, 0.55, 0.15):
			continue
		var seg_vec := b - a
		var seg_len := seg_vec.length()
		if seg_len < 0.15:
			continue
		var yaw := atan2(seg_vec.x, seg_vec.y)
		var col := CollisionShape3D.new()
		var bsh := BoxShape3D.new()
		bsh.size = Vector3(4.8, 3.0, seg_len + 0.45)
		col.shape = bsh
		col.position = Vector3(mid.x, 0.75, mid.y)
		col.rotation.y = yaw
		body.add_child(col)
	parent.add_child(body)


func _sample_smooth_polyline(raw_pts: Array[Vector2], subdivs: int = 5) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var n := raw_pts.size()
	if n < 2:
		return raw_pts.duplicate()
	for i in range(n - 1):
		var p0: Vector2 = raw_pts[maxi(0, i - 1)]
		var p1: Vector2 = raw_pts[i]
		var p2: Vector2 = raw_pts[i + 1]
		var p3: Vector2 = raw_pts[mini(n - 1, i + 2)]
		for s in subdivs:
			var t := float(s) / float(subdivs)
			out.append(_catmull_rom(p0, p1, p2, p3, t))
	out.append(raw_pts[n - 1])
	return out


func _catmull_rom(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1) +
		(-p0 + p2) * t +
		(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
		(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


func _tag_town_nav_colliders(node: Node) -> void:
	if node is StaticBody3D:
		node.add_to_group("town_nav_source")
	for child in node.get_children():
		_tag_town_nav_colliders(child)


func _bake_town_navmesh() -> void:
	var nav_mesh := NavigationMesh.new()
	nav_mesh.cell_size = 0.25
	nav_mesh.cell_height = 0.25
	nav_mesh.agent_radius = 0.50
	nav_mesh.agent_height = 1.50
	nav_mesh.agent_max_climb = 0.50
	nav_mesh.agent_max_slope = 40.0
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_EXPLICIT
	nav_mesh.geometry_source_group_name = &"town_nav_source"
	nav_mesh.geometry_collision_mask = (1 << 0) | (1 << 3) | (1 << 4) | (1 << 7)

	# Synchronous deterministic bake (works immediately on frame 0 in both GUI & headless smoke tests!)
	var src_data := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav_mesh, src_data, town_nav_region)
	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, src_data)
	town_nav_region.navigation_mesh = nav_mesh
	town_nav_poly_count = nav_mesh.get_polygon_count()
	town_nav_baked = town_nav_poly_count > 0


func _spawn_scheduled_town_npcs() -> void:
	var npc_container := Node3D.new()
	npc_container.name = "TownNpcs"
	town_root.add_child(npc_container)

	var specs := [
		{
			"npc_id": "erin", "kind": "mayor", "role": "mayor",
			"name": "镇长 艾琳", "prompt": "交谈 / 主线", "badge": "艾", "map_color": Color("#e06c58"),
			"schedule": {
				"morning": {"pos": Vector2(46.8, -79.2), "yaw_deg": 12.0, "idle": "mayor_scroll"},
				"afternoon": {"pos": Vector2(55.2, -74.6), "yaw_deg": -18.0, "idle": "mayor_inspect"},
				"evening": {"pos": Vector2(64.6, -39.2), "yaw_deg": 76.0, "idle": "warm_fire"}
			}
		},
		{
			"npc_id": "barton", "kind": "shop", "role": "smith",
			"name": "铁匠巴顿 & 杂货铺", "prompt": "锻造 / 附魔 / 交易", "badge": "巴", "map_color": Color("#5b8cc4"),
			"schedule": {
				"morning": {"pos": Vector2(81.8, -65.2), "yaw_deg": 48.0, "idle": "smith_hammer"},
				"afternoon": {"pos": Vector2(82.8, -62.2), "yaw_deg": -56.0, "idle": "smith_greet"},
				"evening": {"pos": Vector2(74.8, -51.5), "yaw_deg": 152.0, "idle": "tea_relax"}
			}
		},
		{
			"npc_id": "mira", "kind": "inn", "role": "inn",
			"name": "旅馆老板 米拉", "prompt": "打听消息 / 休整", "badge": "米", "map_color": Color("#d96a7e"),
			"schedule": {
				"morning": {"pos": Vector2(80.6, -45.5), "yaw_deg": -84.0, "idle": "inn_welcome"},
				"afternoon": {"pos": Vector2(75.8, -44.2), "yaw_deg": -112.0, "idle": "inn_serve"},
				"evening": {"pos": Vector2(72.0, -38.4), "yaw_deg": -84.0, "idle": "warm_fire"}
			}
		},
		{
			"npc_id": "lilian", "kind": "lilian", "role": "lilian",
			"name": "磨坊主 莉莉安", "prompt": "交谈（磨坊与农园）", "badge": "莉", "map_color": Color("#f09b43"),
			"schedule": {
				"morning": {"pos": Vector2(28.2, -51.6), "yaw_deg": -84.0, "idle": "farm_tend"},
				"afternoon": {"pos": Vector2(30.8, -63.4), "yaw_deg": 72.0, "idle": "mill_pie"},
				"evening": {"pos": Vector2(73.2, -46.2), "yaw_deg": 48.0, "idle": "tea_relax"}
			}
		},
		{
			"npc_id": "selena", "kind": "selena", "role": "selena",
			"name": "灵脉学者 赛琳娜", "prompt": "研究元素结晶", "badge": "赛", "map_color": Color("#63d9cf"),
			"schedule": {
				"morning": {"pos": Vector2(55.2, -28.8), "yaw_deg": 165.0, "idle": "study_crystal"},
				"afternoon": {"pos": Vector2(53.6, -65.5), "yaw_deg": -98.0, "idle": "study_well"},
				"evening": {"pos": Vector2(54.4, -29.8), "yaw_deg": -24.0, "idle": "study_crystal"}
			}
		},
		{
			"npc_id": "freya", "kind": "freya", "role": "freya",
			"name": "驯兽游侠 芙蕾雅", "prompt": "交谈（伙伴与林地）", "badge": "芙", "map_color": Color("#75cf63"),
			"schedule": {
				"morning": {"pos": Vector2(38.8, -25.4), "yaw_deg": -142.0, "idle": "ranger_watch"},
				"afternoon": {"pos": Vector2(45.2, -46.2), "yaw_deg": 128.0, "idle": "ranger_watch"},
				"evening": {"pos": Vector2(68.2, -35.2), "yaw_deg": 175.0, "idle": "warm_fire"}
			}
		}
	]

	for i in specs.size():
		var spec: Dictionary = specs[i]
		var agent := TownNpcAgentScript.new()
		npc_container.add_child(agent)
		agent.setup(spec, i)
		town_npcs.append(agent)
		town_npc_rigs.append(agent.rig)
		interactables.append({
			"id": "npc_" + String(spec["npc_id"]),
			"kind": String(spec["kind"]),
			"name": String(spec["name"]),
			"prompt": String(spec["prompt"]),
			"pos": agent.global_position,
			"node": agent
		})


func _build_ambient_particles() -> void:
	# Floating golden sun-motes / pollen drifting lazily across the expanded 168m world
	sun_motes = GPUParticles3D.new()
	sun_motes.name = "GoldenPollen"
	sun_motes.amount = 180
	sun_motes.lifetime = 8.0
	sun_motes.position = Vector3(24.0, 2.8, -24.0)
	sun_motes.visibility_aabb = AABB(Vector3(-88, -4, -88), Vector3(176, 14, 176))
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(76.0, 2.2, 76.0)
	pmat.direction = Vector3(1.0, 0.15, 0.5)
	pmat.spread = 35.0
	pmat.gravity = Vector3(0.0, 0.05, 0.0)
	pmat.initial_velocity_min = 0.35
	pmat.initial_velocity_max = 0.85
	pmat.scale_min = 0.06
	pmat.scale_max = 0.13
	sun_motes.process_material = pmat

	var m := SphereMesh.new()
	m.radius = 0.5; m.height = 1.0; m.radial_segments = 4; m.rings = 2
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color("#fff6b0")
	smat.emission_enabled = true
	smat.emission = Color("#ffe985")
	smat.emission_energy_multiplier = 1.8
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material = smat
	sun_motes.draw_pass_1 = m
	add_child(sun_motes)

	# Evening/night meadow & creekside fireflies
	fireflies = GPUParticles3D.new()
	fireflies.name = "NightFireflies"
	fireflies.amount = 130
	fireflies.lifetime = 6.5
	fireflies.emitting = false
	fireflies.position = Vector3(24.0, 2.0, -24.0)
	fireflies.visibility_aabb = AABB(Vector3(-88, -4, -88), Vector3(176, 14, 176))
	var fmat := ParticleProcessMaterial.new()
	fmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fmat.emission_box_extents = Vector3(74.0, 1.8, 74.0)
	fmat.gravity = Vector3.ZERO
	fmat.initial_velocity_min = 0.25
	fmat.initial_velocity_max = 0.65
	fmat.spread = 180.0
	fmat.scale_min = 0.09
	fmat.scale_max = 0.16
	fireflies.process_material = fmat

	var fm := SphereMesh.new()
	fm.radius = 0.5; fm.height = 1.0; fm.radial_segments = 4; fm.rings = 2
	var f_draw := StandardMaterial3D.new()
	f_draw.albedo_color = Color("#d8ff82")
	f_draw.emission_enabled = true
	f_draw.emission = Color("#c8ff66")
	f_draw.emission_energy_multiplier = 2.8
	f_draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.material = f_draw
	fireflies.draw_pass_1 = fm
	add_child(fireflies)
