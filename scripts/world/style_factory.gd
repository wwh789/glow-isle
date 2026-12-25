class_name StyleFactory
extends RefCounted

## Shared Ghibli cel-shaded material & procedural 3D model builders (trees, jumpable hedges,
## rocks, Elvia Town cottages, campfire, notice board, NPCs, drop shadows, and crisp face textures).

const CEL_CHAR_SHADER := preload("res://shaders/cel_character.gdshader")
const CEL_TRANSLUCENT_SHADER := preload("res://shaders/cel_translucent.gdshader")
const CEL_FOLIAGE_SHADER := preload("res://shaders/cel_foliage.gdshader")

static var _shadow_tex: ImageTexture = null
static var _hero_face_tex: ImageTexture = null
static var _bush_leaf_mesh: ArrayMesh = null
static var _tree_leaf_mesh: ArrayMesh = null


static func make_cel_mat(col: Color, rim: float = 0.22, rough: float = 0.78) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEL_CHAR_SHADER
	mat.set_shader_parameter("albedo_color", col)
	mat.set_shader_parameter("rim_strength", rim)
	mat.set_shader_parameter("roughness_val", rough)
	return mat


static func make_textured_cel_mat(tex: Texture2D, tint: Color = Color.WHITE) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEL_CHAR_SHADER
	mat.set_shader_parameter("albedo_color", tint)
	mat.set_shader_parameter("albedo_tex", tex)
	mat.set_shader_parameter("use_texture", true)
	mat.set_shader_parameter("rim_strength", 0.14)
	return mat


static func make_arch_mat(tex: Texture2D, tint: Color = Color.WHITE, uv_scale: Vector2 = Vector2.ONE, rim: float = 0.10) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEL_CHAR_SHADER
	mat.set_shader_parameter("albedo_color", tint)
	mat.set_shader_parameter("smooth_albedo_tex", tex)
	mat.set_shader_parameter("use_smooth_tex", true)
	mat.set_shader_parameter("uv_scale", uv_scale)
	mat.set_shader_parameter("rim_strength", rim)
	return mat


static func make_translucent_mat(col: Color, alpha: float = 0.78) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEL_TRANSLUCENT_SHADER
	mat.set_shader_parameter("albedo_color", col)
	mat.set_shader_parameter("alpha_val", alpha)
	return mat


static func make_foliage_mat(
	top_col: Color,
	mid_col: Color,
	deep_col: Color,
	enable_fade: bool = true
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEL_FOLIAGE_SHADER
	mat.set_shader_parameter("foliage_tex", PainterlyTextures.get_foliage_cluster_texture())
	mat.set_shader_parameter("use_leaf_cards", true)
	mat.set_shader_parameter("top_color", top_col)
	mat.set_shader_parameter("mid_color", mid_col)
	mat.set_shader_parameter("deep_color", deep_col)
	mat.set_shader_parameter("enable_occlusion_fade", enable_fade)
	return mat


static func _build_leaf_clump_mesh(card_count: int, seed_val: int, card_scale: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	# Distribute painterly alpha-cutout leaf cards across a fluffy dome with smooth radial normals!
	for i in card_count:
		var t := (float(i) + 0.5) / float(card_count)
		var phi := acos(1.0 - 1.55 * t) # cover top & sides down past equator
		var theta := float(i) * 2.399963 + rng.randf_range(-0.25, 0.25) # golden angle spiral
		var rad := rng.randf_range(0.28, 0.78)
		var center := Vector3(
			sin(phi) * cos(theta) * rad * 1.12,
			cos(phi) * rad * 0.85 + 0.08,
			sin(phi) * sin(theta) * rad * 1.12
		)
		var yaw := rng.randf_range(0.0, TAU)
		var pitch := rng.randf_range(-0.75, 0.75)
		var roll := rng.randf_range(-0.55, 0.55)
		var basis := Basis.from_euler(Vector3(pitch, yaw, roll))
		var half := card_scale * rng.randf_range(0.76, 1.16) * 0.5

		var p0 := center + basis * Vector3(-half, -half, 0.0)
		var p1 := center + basis * Vector3(half, -half, 0.0)
		var p2 := center + basis * Vector3(half, half, 0.0)
		var p3 := center + basis * Vector3(-half, half, 0.0)

		# Smooth radial dome normal (BOTW / Ghibli foliage trick!) so light wraps cohesively
		var dome_origin := Vector3(0.0, -0.28, 0.0)
		var n0 := (p0 - dome_origin).normalized()
		var n1 := (p1 - dome_origin).normalized()
		var n2 := (p2 - dome_origin).normalized()
		var n3 := (p3 - dome_origin).normalized()

		st.set_normal(n0); st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
		st.set_normal(n1); st.set_uv(Vector2(1, 1)); st.add_vertex(p1)
		st.set_normal(n2); st.set_uv(Vector2(1, 0)); st.add_vertex(p2)

		st.set_normal(n0); st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
		st.set_normal(n2); st.set_uv(Vector2(1, 0)); st.add_vertex(p2)
		st.set_normal(n3); st.set_uv(Vector2(0, 0)); st.add_vertex(p3)

	return st.commit()


static func get_bush_leaf_mesh() -> ArrayMesh:
	if _bush_leaf_mesh == null:
		_bush_leaf_mesh = _build_leaf_clump_mesh(24, 1337, 0.92)
	return _bush_leaf_mesh


static func get_tree_leaf_mesh() -> ArrayMesh:
	if _tree_leaf_mesh == null:
		_tree_leaf_mesh = _build_leaf_clump_mesh(28, 7331, 1.05)
	return _tree_leaf_mesh


static func get_drop_shadow_texture() -> ImageTexture:
	if _shadow_tex != null:
		return _shadow_tex
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var center := Vector2(s * 0.5, s * 0.5)
	for y in s:
		for x in s:
			var d := Vector2(x, y).distance_to(center) / (s * 0.46)
			var a := clampf(1.0 - smoothstep(0.15, 1.0, d), 0.0, 1.0) * 0.48
			img.set_pixel(x, y, Color(0.10, 0.19, 0.14, a))
	_shadow_tex = ImageTexture.create_from_image(img)
	return _shadow_tex


static func make_drop_shadow(radius_x: float, radius_z: float) -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(radius_x * 2.0, radius_z * 2.0)
	mesh_inst.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = get_drop_shadow_texture()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.no_depth_test = false
	mesh_inst.material_override = mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_inst.position.y = 0.05
	return mesh_inst


static func get_hero_face_texture() -> ImageTexture:
	if _hero_face_tex != null:
		return _hero_face_tex
	var s := 32
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var skin := Color("#f5d2b0")
	var shade := Color("#e5bc96")
	var hair := Color("#5d3e28")
	var lash := Color("#231914")
	var iris := Color("#2f685a")
	var blush := Color("#f29d8d")
	var mouth := Color("#9c4d3e")
	img.fill(skin)
	for y in s:
		for x in 2:
			img.set_pixel(x, y, shade)
			img.set_pixel(s - 1 - x, y, shade)
	for y in range(s - 3, s):
		for x in s:
			img.set_pixel(x, y, shade)
	# Soft hair bangs
	for y in 7:
		for x in s:
			img.set_pixel(x, y, hair)
	for x in range(0, 5):
		for y in range(7, 12):
			img.set_pixel(x, y, hair)
			img.set_pixel(s - 1 - x, y, hair)
	for x in range(11, 15):
		for y in range(7, 10):
			img.set_pixel(x, y, hair)
	# Expressive Ghibli eyes
	for ex in [6, 20]:
		for x in range(ex, ex + 6):
			img.set_pixel(x, 12, hair)
			img.set_pixel(x, 14, lash)
			img.set_pixel(x, 15, lash)
		for y in range(16, 21):
			for x in range(ex, ex + 6):
				img.set_pixel(x, y, Color("#fffdf8"))
		for y in range(15, 21):
			for x in range(ex + 1, ex + 5):
				img.set_pixel(x, y, iris)
		for y in range(16, 20):
			for x in range(ex + 2, ex + 4):
				img.set_pixel(x, y, Color("#152026"))
		img.set_pixel(ex + 1, 16, Color.WHITE)
		img.set_pixel(ex + 2, 16, Color.WHITE)
		img.set_pixel(ex + 1, 17, Color.WHITE)
		img.set_pixel(ex + 4, 19, Color("#bdf7e4"))
	# Warm blush + smile
	for y in range(21, 23):
		for x in range(4, 8):
			img.set_pixel(x, y, blush)
		for x in range(24, 28):
			img.set_pixel(x, y, blush)
	for x in range(13, 19):
		img.set_pixel(x, 25, mouth)
	img.set_pixel(12, 24, mouth)
	img.set_pixel(19, 24, mouth)

	_hero_face_tex = ImageTexture.create_from_image(img)
	return _hero_face_tex


static func add_mesh(
	parent: Node3D,
	mesh: Mesh,
	mat: Material,
	pos: Vector3,
	rot_deg: Vector3 = Vector3.ZERO,
	scl: Vector3 = Vector3.ONE,
	cast_sh: bool = true
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	mi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_sh
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	parent.add_child(mi)
	return mi


static func create_ghibli_tree(
	canopy_mat: ShaderMaterial,
	trunk_mat: Material,
	scale_mult: float = 1.0,
	rng: RandomNumberGenerator = null
) -> Node3D:
	var root := Node3D.new()
	var s := scale_mult
	var r := rng if rng != null else RandomNumberGenerator.new()

	# Drop shadow at trunk base
	root.add_child(make_drop_shadow(2.4 * s, 2.0 * s))

	# Tapered trunk + roots
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.24 * s
	trunk.bottom_radius = 0.44 * s
	trunk.height = 2.6 * s
	trunk.radial_segments = 7
	add_mesh(root, trunk, trunk_mat, Vector3(0, 1.25 * s, 0))

	for i in 3:
		var ang := float(i) * TAU / 3.0 + r.randf_range(-0.3, 0.3)
		var root_cone := CylinderMesh.new()
		root_cone.top_radius = 0.08 * s
		root_cone.bottom_radius = 0.22 * s
		root_cone.height = 0.7 * s
		root_cone.radial_segments = 5
		add_mesh(
			root,
			root_cone,
			trunk_mat,
			Vector3(cos(ang) * 0.36 * s, 0.22 * s, sin(ang) * 0.36 * s),
			Vector3(-sin(ang) * 32.0, 0.0, cos(ang) * 32.0)
		)

	# Hand-painted fluffy multi-clump Ghibli leaf-card canopy (zero smooth spheres!)
	var leaf_mesh := get_tree_leaf_mesh()
	var clumps := [
		[Vector3(0.0, 3.35, 0.0), 1.75, Vector3(1.15, 0.92, 1.12)],
		[Vector3(-1.12, 2.85, 0.58), 1.25, Vector3(1.10, 0.88, 1.05)],
		[Vector3(1.12, 2.95, -0.48), 1.32, Vector3(1.08, 0.90, 1.08)],
		[Vector3(0.18, 2.85, -1.05), 1.20, Vector3(1.12, 0.88, 1.04)],
		[Vector3(-0.22, 4.18, 0.16), 1.15, Vector3(1.10, 0.85, 1.08)]
	]
	for c in clumps:
		var rad := float(c[1]) * s
		add_mesh(root, leaf_mesh, canopy_mat, (c[0] as Vector3) * s, Vector3(0, r.randf_range(0, 360), 0), (c[2] as Vector3) * rad)

	# Solid trunk collider (Layer 4 = SolidObstacle)
	var body := StaticBody3D.new()
	body.collision_layer = 1 << 3
	body.collision_mask = 0
	body.set_meta("surface", "wood")
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.52 * s
	cyl.height = 3.2 * s
	col.shape = cyl
	col.position.y = 1.6 * s
	body.add_child(col)
	root.add_child(body)

	return root


static func create_meadow_bush(bush_mat: ShaderMaterial, scale_mult: float = 1.0, yaw_deg: float = 0.0) -> Node3D:
	# Signature fluffy sunlit yellow-green flower bush (hero can wade right beside/through!)
	var root := Node3D.new()
	root.add_child(make_drop_shadow(0.95 * scale_mult, 0.78 * scale_mult))
	var leaf_mesh := get_bush_leaf_mesh()
	add_mesh(root, leaf_mesh, bush_mat, Vector3(0.0, 0.42 * scale_mult, 0.0), Vector3(0, yaw_deg, 0), Vector3(1.12, 0.82, 1.06) * scale_mult)
	add_mesh(root, leaf_mesh, bush_mat, Vector3(0.32 * scale_mult, 0.32 * scale_mult, 0.18 * scale_mult), Vector3(0, yaw_deg + 115.0, 0), Vector3(0.76, 0.62, 0.76) * scale_mult)
	add_mesh(root, leaf_mesh, bush_mat, Vector3(-0.28 * scale_mult, 0.28 * scale_mult, -0.16 * scale_mult), Vector3(0, yaw_deg + 230.0, 0), Vector3(0.72, 0.58, 0.74) * scale_mult)
	return root


static func create_jumpable_hedge(
	length: float,
	hedge_mat: ShaderMaterial,
	is_autumn: bool = false
) -> Node3D:
	var root := Node3D.new()
	var count := maxi(2, int(round(length / 1.15)))
	var step := length / float(count)

	# Base shadow strip
	root.add_child(make_drop_shadow(length * 0.55, 0.88))

	var leaf_mesh := get_bush_leaf_mesh()
	for i in count:
		var lx := -length * 0.5 + step * (float(i) + 0.5)
		var scl := Vector3(1.16, 0.84, 1.02) * (0.92 + float(i % 3) * 0.08)
		add_mesh(root, leaf_mesh, hedge_mat, Vector3(lx, 0.44, 0.0), Vector3(0, float(i) * 73.0 + (22.0 if is_autumn else 0.0), 0), scl)

	# JumpableHedge collider on Layer 5 (bit 4) so walking bumps it, jumping clears it,
	# and grounded arrows at y=0.86m catch cleanly while jump-shots fly over!
	var body := StaticBody3D.new()
	body.collision_layer = 1 << 4
	body.collision_mask = 0
	body.set_meta("surface", "foliage")
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(length + 0.2, 0.98, 1.05)
	col.shape = box
	col.position.y = 0.49
	body.add_child(col)
	root.add_child(body)

	return root


static func create_boulder(scale_mult: float, stone_mat: Material, solid: bool = true) -> Node3D:
	var root := Node3D.new()
	root.add_child(make_drop_shadow(0.85 * scale_mult, 0.72 * scale_mult))
	var sph := SphereMesh.new()
	sph.radius = 0.72 * scale_mult
	sph.height = 1.26 * scale_mult
	sph.radial_segments = 8
	sph.rings = 5
	add_mesh(root, sph, stone_mat, Vector3(0, 0.44 * scale_mult, 0), Vector3(6, 25, -4), Vector3(1.16, 1.02, 1.02))

	if solid:
		var body := StaticBody3D.new()
		body.name = "ObstacleBody"
		body.collision_layer = 1 << 3
		body.collision_mask = 0
		body.set_meta("surface", "stone")
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var shape := SphereShape3D.new()
		shape.radius = 0.68 * scale_mult
		col.shape = shape
		col.position.y = 0.44 * scale_mult
		body.add_child(col)
		root.add_child(body)
	return root


static func create_town_house(
	roof_color: Color,
	width: float = 5.4,
	depth: float = 4.4,
	wall_h: float = 2.9,
	variant: String = "hall"
) -> Dictionary:
	var root := Node3D.new()
	var stone_mat := make_arch_mat(PainterlyTextures.get_stone_masonry_texture(), Color("#b4b2a8"), Vector2(2.4, 1.0), 0.10)
	var chim_stone_mat := make_arch_mat(PainterlyTextures.get_stone_masonry_texture(), Color("#a2a098"), Vector2(1.0, 2.0), 0.12)
	var wall_mat := make_arch_mat(PainterlyTextures.get_plaster_wall_texture(), Color("#f4ead4"), Vector2(2.0, 1.4), 0.10)
	var timber_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#6a462c"), Vector2(1.5, 1.5), 0.10)
	var dark_wood := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#4c3220"), Vector2(1.2, 1.2), 0.08)
	var roof_mat := make_arch_mat(PainterlyTextures.get_roof_shingle_texture(), roof_color, Vector2(2.6, 2.2), 0.14)
	var door_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#7d4d2c"), Vector2(1.0, 1.8), 0.12)
	var shutter_col := roof_color.darkened(0.18)
	var shutter_mat := make_cel_mat(shutter_col, 0.12)
	var iron_mat := make_cel_mat(Color("#3b414a"), 0.25, 0.4)
	var flower_leaf := make_cel_mat(Color("#548f48"), 0.18)
	var flower_red := make_cel_mat(Color("#e85d56"), 0.22)
	var flower_yel := make_cel_mat(Color("#f2df5c"), 0.25)

	# Cozy glowing lattice casement window material
	var win_mat := StandardMaterial3D.new()
	win_mat.albedo_texture = PainterlyTextures.get_lattice_window_texture()
	win_mat.albedo_color = Color("#fff3cf")
	win_mat.emission_enabled = true
	win_mat.emission_texture = PainterlyTextures.get_lattice_window_texture()
	win_mat.emission = Color("#ffbd59")
	win_mat.emission_energy_multiplier = 0.45
	win_mat.roughness = 0.55

	# 1. Fieldstone foundation plinth + front stone porch steps
	var f_box := BoxMesh.new()
	f_box.size = Vector3(width + 0.42, 0.68, depth + 0.42)
	add_mesh(root, f_box, stone_mat, Vector3(0, 0.34, 0))
	var step1 := BoxMesh.new(); step1.size = Vector3(1.8, 0.26, 0.72)
	add_mesh(root, step1, stone_mat, Vector3(0, 0.13, depth * 0.5 + 0.54))
	var step2 := BoxMesh.new(); step2.size = Vector3(1.5, 0.48, 0.44)
	add_mesh(root, step2, stone_mat, Vector3(0, 0.24, depth * 0.5 + 0.32))

	# 2. Warm stucco plaster walls
	var w_box := BoxMesh.new()
	w_box.size = Vector3(width, wall_h, depth)
	add_mesh(root, w_box, wall_mat, Vector3(0, 0.68 + wall_h * 0.5, 0))

	# 3. Tudor / Ghibli half-timber framing (corners, mid-belts, vertical mullions & diagonal braces)
	var pillar := BoxMesh.new()
	pillar.size = Vector3(0.26, wall_h + 0.12, 0.26)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_mesh(root, pillar, timber_mat, Vector3(sx * width * 0.5, 0.68 + wall_h * 0.5, sz * depth * 0.5))

	var belt_fb := BoxMesh.new(); belt_fb.size = Vector3(width + 0.16, 0.20, 0.18)
	var belt_lr := BoxMesh.new(); belt_lr.size = Vector3(0.18, 0.20, depth + 0.16)
	for by in [0.74, 0.68 + wall_h * 0.54, 0.68 + wall_h - 0.06]:
		for sz in [-1.0, 1.0]:
			add_mesh(root, belt_fb, timber_mat, Vector3(0, by, sz * depth * 0.5))
		for sx in [-1.0, 1.0]:
			add_mesh(root, belt_lr, timber_mat, Vector3(sx * width * 0.5, by, 0))

	# Diagonal timber braces on front corners
	var brace := BoxMesh.new(); brace.size = Vector3(0.14, 1.15, 0.12)
	for sx in [-1.0, 1.0]:
		add_mesh(root, brace, timber_mat, Vector3(sx * (width * 0.5 - 0.38), 0.68 + wall_h * 0.78, depth * 0.5 + 0.04), Vector3(0, 0, sx * 36.0))
		add_mesh(root, brace, timber_mat, Vector3(sx * (width * 0.5 - 0.38), 0.68 + wall_h * 0.28, depth * 0.5 + 0.04), Vector3(0, 0, -sx * 36.0))

	# 4. Recessed paneled oak door + timber frame + wrought-iron ring handle + sloped wooden porch awning
	var d_frame := BoxMesh.new(); d_frame.size = Vector3(1.36, 2.12, 0.20)
	add_mesh(root, d_frame, dark_wood, Vector3(0, 0.68 + 1.04, depth * 0.5 + 0.03))
	var door := BoxMesh.new(); door.size = Vector3(1.12, 1.94, 0.12)
	add_mesh(root, door, door_mat, Vector3(0, 0.68 + 0.97, depth * 0.5 + 0.09))
	var knob := SphereMesh.new(); knob.radius = 0.065; knob.height = 0.13
	add_mesh(root, knob, iron_mat, Vector3(0.36, 0.68 + 0.94, depth * 0.5 + 0.17), Vector3.ZERO, Vector3.ONE, false)
	# Porch awning roof + twin wooden support brackets
	var porch_roof := BoxMesh.new(); porch_roof.size = Vector3(1.95, 0.14, 1.05)
	add_mesh(root, porch_roof, roof_mat, Vector3(0, 0.68 + 2.28, depth * 0.5 + 0.44), Vector3(20, 0, 0))
	var bracket := BoxMesh.new(); bracket.size = Vector3(0.12, 0.72, 0.12)
	for sx in [-0.76, 0.76]:
		add_mesh(root, bracket, timber_mat, Vector3(sx, 0.68 + 1.96, depth * 0.5 + 0.34), Vector3(-42, 0, 0))

	# 5. Multi-pane lattice windows with timber sills, open painted shutters, and blooming flower boxes!
	var win_mesh := BoxMesh.new(); win_mesh.size = Vector3(0.92, 0.94, 0.10)
	var sill_mesh := BoxMesh.new(); sill_mesh.size = Vector3(1.14, 0.12, 0.24)
	var shut_mesh := BoxMesh.new(); shut_mesh.size = Vector3(0.42, 0.92, 0.07)
	var fbox_mesh := BoxMesh.new(); fbox_mesh.size = Vector3(0.96, 0.24, 0.28)
	var tuft_m := SphereMesh.new(); tuft_m.radius = 0.15; tuft_m.height = 0.22; tuft_m.radial_segments = 6; tuft_m.rings = 4
	var fl_dot := SphereMesh.new(); fl_dot.radius = 0.075; fl_dot.height = 0.12

	for wx in [-width * 0.31, width * 0.31]:
		var wy := 0.68 + 1.56
		var wz := depth * 0.5 + 0.05
		add_mesh(root, win_mesh, win_mat, Vector3(wx, wy, wz), Vector3.ZERO, Vector3.ONE, false)
		add_mesh(root, sill_mesh, dark_wood, Vector3(wx, wy - 0.50, wz + 0.05))
		add_mesh(root, sill_mesh, dark_wood, Vector3(wx, wy + 0.50, wz + 0.03))
		# Open hinged wooden shutters flanking each window
		add_mesh(root, shut_mesh, shutter_mat, Vector3(wx - 0.64, wy, wz + 0.08), Vector3(0, 26, 0))
		add_mesh(root, shut_mesh, shutter_mat, Vector3(wx + 0.64, wy, wz + 0.08), Vector3(0, -26, 0))
		# Overflowing wooden flower box below sill
		add_mesh(root, fbox_mesh, timber_mat, Vector3(wx, wy - 0.66, wz + 0.16))
		for fi in [-0.30, 0.0, 0.30]:
			add_mesh(root, tuft_m, flower_leaf, Vector3(wx + fi, wy - 0.48, wz + 0.20), Vector3.ZERO, Vector3.ONE, false)
		add_mesh(root, fl_dot, flower_red, Vector3(wx - 0.22, wy - 0.40, wz + 0.26), Vector3.ZERO, Vector3.ONE, false)
		add_mesh(root, fl_dot, flower_yel, Vector3(wx + 0.06, wy - 0.38, wz + 0.28), Vector3.ZERO, Vector3.ONE, false)
		add_mesh(root, fl_dot, flower_red, Vector3(wx + 0.28, wy - 0.42, wz + 0.25), Vector3.ZERO, Vector3.ONE, false)

	# Side-wall windows for 360° visual richness
	for sx: float in [-1.0, 1.0]:
		var wy := 0.68 + 1.56
		var swx: float = sx * (width * 0.5 + 0.05)
		add_mesh(root, win_mesh, win_mat, Vector3(swx, wy, 0.0), Vector3(0, 90, 0), Vector3.ONE, false)
		add_mesh(root, sill_mesh, dark_wood, Vector3(swx + sx * 0.05, wy - 0.50, 0.0), Vector3(0, 90, 0))

	# 6. Overhanging scalloped-shingle pitched roof + bargeboards + ridge beam + dormer + smoking chimney
	var ridge_h := 2.35
	var eave_over := 0.72
	var slope_len := sqrt(pow(depth * 0.5 + eave_over, 2.0) + pow(ridge_h, 2.0))
	var slope_ang := rad_to_deg(atan2(ridge_h, depth * 0.5 + eave_over))
	var roof_base_y := 0.68 + wall_h

	var panel := BoxMesh.new()
	panel.size = Vector3(width + 1.15, 0.22, slope_len)
	for dir in [-1.0, 1.0]:
		add_mesh(
			root,
			panel,
			roof_mat,
			Vector3(0, roof_base_y + ridge_h * 0.48, dir * (depth * 0.25 + eave_over * 0.42)),
			Vector3(dir * slope_ang, 0, 0)
		)
	# Gable infill triangles + decorative bargeboards
	var gable := PrismMesh.new()
	gable.size = Vector3(depth + 0.04, ridge_h, width - 0.04)
	add_mesh(root, gable, wall_mat, Vector3(0, roof_base_y + ridge_h * 0.5, 0), Vector3(0, 90, 0))

	var barge := BoxMesh.new(); barge.size = Vector3(0.18, 0.28, slope_len + 0.14)
	for sx in [-1.0, 1.0]:
		for dir in [-1.0, 1.0]:
			add_mesh(
				root, barge, dark_wood,
				Vector3(sx * (width * 0.5 + 0.52), roof_base_y + ridge_h * 0.48, dir * (depth * 0.25 + eave_over * 0.42)),
				Vector3(dir * slope_ang, 0, 0)
			)

	var ridge := BoxMesh.new(); ridge.size = Vector3(width + 1.38, 0.28, 0.34)
	add_mesh(root, ridge, dark_wood, Vector3(0, roof_base_y + ridge_h + 0.08, 0))

	# Cute front dormer roof window
	var dorm_box := BoxMesh.new(); dorm_box.size = Vector3(1.15, 0.92, 1.0)
	add_mesh(root, dorm_box, wall_mat, Vector3(0, roof_base_y + 1.12, depth * 0.26))
	var dorm_win := BoxMesh.new(); dorm_win.size = Vector3(0.68, 0.62, 0.08)
	add_mesh(root, dorm_win, win_mat, Vector3(0, roof_base_y + 1.12, depth * 0.26 + 0.50), Vector3.ZERO, Vector3.ONE, false)
	var dorm_roof := PrismMesh.new(); dorm_roof.size = Vector3(1.42, 0.52, 1.25)
	add_mesh(root, dorm_roof, roof_mat, Vector3(0, roof_base_y + 1.80, depth * 0.26 + 0.08))

	# Stone masonry chimney + stepped crown + gentle curling woodsmoke puffs
	var chim_x := width * 0.34
	var chim_z := -depth * 0.18
	var chim := BoxMesh.new(); chim.size = Vector3(0.86, 2.55, 0.86)
	add_mesh(root, chim, chim_stone_mat, Vector3(chim_x, roof_base_y + 1.50, chim_z))
	var chim_cap := BoxMesh.new(); chim_cap.size = Vector3(1.06, 0.22, 1.06)
	add_mesh(root, chim_cap, stone_mat, Vector3(chim_x, roof_base_y + 2.82, chim_z))
	var smoke := _make_chimney_smoke()
	smoke.position = Vector3(chim_x, roof_base_y + 3.05, chim_z)
	root.add_child(smoke)

	var windmill_hub: Node3D = null
	if variant == "smith":
		# Outdoor stone forge hearth, iron anvil on stump, wooden barrels & weapon rack!
		var forge := BoxMesh.new(); forge.size = Vector3(1.35, 1.05, 1.05)
		add_mesh(root, forge, chim_stone_mat, Vector3(-width * 0.5 - 0.85, 0.52, 0.85))
		var coal_mat := StandardMaterial3D.new()
		coal_mat.albedo_color = Color("#ff7324")
		coal_mat.emission_enabled = true
		coal_mat.emission = Color("#ff5514")
		coal_mat.emission_energy_multiplier = 2.0
		var coals := BoxMesh.new(); coals.size = Vector3(0.86, 0.14, 0.68)
		add_mesh(root, coals, coal_mat, Vector3(-width * 0.5 - 0.85, 1.08, 0.85), Vector3.ZERO, Vector3.ONE, false)
		# Stump + sculpted iron anvil
		var stump := CylinderMesh.new(); stump.top_radius = 0.28; stump.bottom_radius = 0.32; stump.height = 0.62; stump.radial_segments = 8
		add_mesh(root, stump, timber_mat, Vector3(-width * 0.5 - 0.85, 0.31, 2.15))
		var anvil_base := BoxMesh.new(); anvil_base.size = Vector3(0.32, 0.16, 0.24)
		add_mesh(root, anvil_base, iron_mat, Vector3(-width * 0.5 - 0.85, 0.70, 2.15))
		var anvil_top := BoxMesh.new(); anvil_top.size = Vector3(0.64, 0.18, 0.28)
		add_mesh(root, anvil_top, iron_mat, Vector3(-width * 0.5 - 0.85, 0.86, 2.15))
		# Oak barrels by right corner
		_add_oak_barrel(root, Vector3(width * 0.5 + 0.55, 0.0, depth * 0.35), timber_mat, iron_mat)
		_add_oak_barrel(root, Vector3(width * 0.5 + 0.62, 0.0, depth * 0.35 - 0.86), timber_mat, iron_mat)
	elif variant == "inn":
		# Warm striped cloth awning + outdoor wooden table & stools + barrel
		var stripe_red := make_cel_mat(Color("#c44a3f"), 0.18)
		var stripe_crm := make_cel_mat(Color("#f4ebd0"), 0.18)
		for si in 6:
			var sl := BoxMesh.new(); sl.size = Vector3(0.46, 0.08, 1.25)
			add_mesh(root, sl, stripe_red if si % 2 == 0 else stripe_crm, Vector3(-1.15 + float(si) * 0.46, 0.68 + 2.25, depth * 0.5 + 0.62), Vector3(24, 0, 0))
		# Outdoor tavern wooden table & twin stools
		var tbl_top := CylinderMesh.new(); tbl_top.top_radius = 0.65; tbl_top.bottom_radius = 0.65; tbl_top.height = 0.10; tbl_top.radial_segments = 10
		var tbl_leg := CylinderMesh.new(); tbl_leg.top_radius = 0.12; tbl_leg.bottom_radius = 0.22; tbl_leg.height = 0.72; tbl_leg.radial_segments = 8
		add_mesh(root, tbl_top, timber_mat, Vector3(-width * 0.32, 0.76, depth * 0.5 + 1.55))
		add_mesh(root, tbl_leg, dark_wood, Vector3(-width * 0.32, 0.36, depth * 0.5 + 1.55))
		var stool := CylinderMesh.new(); stool.top_radius = 0.22; stool.bottom_radius = 0.24; stool.height = 0.44; stool.radial_segments = 8
		add_mesh(root, stool, dark_wood, Vector3(-width * 0.32 - 0.82, 0.22, depth * 0.5 + 1.55))
		add_mesh(root, stool, dark_wood, Vector3(-width * 0.32 + 0.82, 0.22, depth * 0.5 + 1.55))
	elif variant == "hall":
		# Town Hall crest banners flanking outer timber pillars + wooden garden bench
		var ban_pole := CylinderMesh.new(); ban_pole.top_radius = 0.04; ban_pole.bottom_radius = 0.04; ban_pole.height = 0.72
		var ban_mat := make_cel_mat(Color("#b83c35"), 0.2)
		var gold_m := make_cel_mat(Color("#ecc752"), 0.3)
		for sx: float in [-width * 0.44, width * 0.44]:
			add_mesh(root, ban_pole, dark_wood, Vector3(sx, 0.68 + 2.52, depth * 0.5 + 0.24), Vector3(0, 0, 90))
			var cloth := BoxMesh.new(); cloth.size = Vector3(0.48, 1.15, 0.05)
			add_mesh(root, cloth, ban_mat, Vector3(sx, 0.68 + 1.92, depth * 0.5 + 0.26))
			var emblem := SphereMesh.new(); emblem.radius = 0.11; emblem.height = 0.15
			add_mesh(root, emblem, gold_m, Vector3(sx, 0.68 + 2.02, depth * 0.5 + 0.30), Vector3.ZERO, Vector3.ONE, false)
		_add_wood_bench(root, Vector3(width * 0.32, 0.0, depth * 0.5 + 0.95), 0.0, timber_mat, dark_wood)
	elif variant == "bakery":
		# Warm Orange Mill & Bakery Cottage: 4-blade Ghibli wooden windmill sail + flour sacks + barrel!
		_add_oak_barrel(root, Vector3(width * 0.5 + 0.52, 0.0, 0.55), timber_mat, iron_mat)
		var sack_mat := make_cel_mat(Color("#e8d9b5"), 0.14)
		var sack := SphereMesh.new(); sack.radius = 0.34; sack.height = 0.64; sack.radial_segments = 8; sack.rings = 5
		add_mesh(root, sack, sack_mat, Vector3(width * 0.5 + 0.48, 0.32, -0.35), Vector3(0, 0, 8))
		add_mesh(root, sack, sack_mat, Vector3(width * 0.5 + 0.56, 0.28, -0.95), Vector3(12, 0, -6))

		# Iconic 4-blade windmill mounted on the south-facing (-X) gable wall, clearing the overhanging roof eaves
		windmill_hub = Node3D.new()
		windmill_hub.position = Vector3(-width * 0.5 - 0.88, roof_base_y + 1.16, 0.0)
		var axle := CylinderMesh.new(); axle.top_radius = 0.16; axle.bottom_radius = 0.18; axle.height = 1.12; axle.radial_segments = 8
		add_mesh(windmill_hub, axle, dark_wood, Vector3(0.46, 0.0, 0.0), Vector3(0, 0, 90))
		var hub_cap := SphereMesh.new(); hub_cap.radius = 0.22; hub_cap.height = 0.34; hub_cap.radial_segments = 8; hub_cap.rings = 5
		add_mesh(windmill_hub, hub_cap, timber_mat, Vector3(-0.14, 0.0, 0.0))
		var sail_mat := make_cel_mat(Color("#faf2dc"), 0.18)
		for bi in 4:
			var arm_pivot := Node3D.new()
			arm_pivot.rotation_degrees.x = float(bi) * 90.0 + 18.0
			var spar := BoxMesh.new(); spar.size = Vector3(0.10, 2.25, 0.11)
			add_mesh(arm_pivot, spar, timber_mat, Vector3(-0.14, 1.14, 0.0))
			var sail := BoxMesh.new(); sail.size = Vector3(0.05, 1.68, 0.58)
			add_mesh(arm_pivot, sail, sail_mat, Vector3(-0.17, 1.32, 0.32))
			windmill_hub.add_child(arm_pivot)
		root.add_child(windmill_hub)
	elif variant == "scholar":
		# Purple-Roof Scholar Cottage: outdoor timber research desk/bookshelf + glowing wind crystal specimen + herb pots!
		var shelf := BoxMesh.new(); shelf.size = Vector3(1.25, 1.35, 0.42)
		add_mesh(root, shelf, timber_mat, Vector3(-width * 0.5 - 0.52, 0.68, 0.45))
		var book_r := make_cel_mat(Color("#b54848"), 0.20)
		var book_b := make_cel_mat(Color("#46679c"), 0.20)
		var book_g := make_cel_mat(Color("#548c58"), 0.20)
		var bm := BoxMesh.new(); bm.size = Vector3(0.24, 0.26, 0.28)
		add_mesh(root, bm, book_r, Vector3(-width * 0.5 - 0.80, 1.05, 0.48))
		add_mesh(root, bm, book_b, Vector3(-width * 0.5 - 0.52, 1.05, 0.48))
		add_mesh(root, bm, book_g, Vector3(-width * 0.5 - 0.24, 1.05, 0.48))
		var cry_m := StandardMaterial3D.new()
		cry_m.albedo_color = Color("#5eead4"); cry_m.emission_enabled = true
		cry_m.emission = Color("#5eead4"); cry_m.emission_energy_multiplier = 1.6
		cry_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var cry := CylinderMesh.new(); cry.top_radius = 0.02; cry.bottom_radius = 0.14; cry.height = 0.44; cry.radial_segments = 6
		add_mesh(root, cry, cry_m, Vector3(-width * 0.5 - 0.52, 1.56, 0.45), Vector3(6, 0, -8), Vector3.ONE, false)
		_add_wood_bench(root, Vector3(width * 0.25, 0.0, depth * 0.5 + 1.05), 0.0, timber_mat, dark_wood)
	else:
		# Cozy Villager Flower Cottage: timber bench + oak barrel
		_add_oak_barrel(root, Vector3(-width * 0.5 - 0.52, 0.0, 0.5), timber_mat, iron_mat)
		_add_wood_bench(root, Vector3(0.0, 0.0, depth * 0.5 + 1.15), 0.0, timber_mat, dark_wood)

	# Solid building collider (Layer 4)
	var body := StaticBody3D.new()
	body.collision_layer = 1 << 3
	body.collision_mask = 0
	body.set_meta("surface", "wood")
	var col := CollisionShape3D.new()
	var box_sh := BoxShape3D.new()
	box_sh.size = Vector3(width + 0.5, 4.8, depth + 0.6)
	col.shape = box_sh
	col.position.y = 2.4
	body.add_child(col)
	if variant == "smith":
		var forge_col := CollisionShape3D.new()
		var forge_sh := BoxShape3D.new()
		forge_sh.size = Vector3(1.4, 1.15, 1.1)
		forge_col.shape = forge_sh
		forge_col.position = Vector3(-width * 0.5 - 0.85, 0.55, 0.85)
		body.add_child(forge_col)
		var anvil_col := CollisionShape3D.new()
		var anvil_sh := BoxShape3D.new()
		anvil_sh.size = Vector3(0.75, 1.05, 0.65)
		anvil_col.shape = anvil_sh
		anvil_col.position = Vector3(-width * 0.5 - 0.85, 0.52, 2.15)
		body.add_child(anvil_col)
	root.add_child(body)

	return {"root": root, "window_mat": win_mat, "windmill_hub": windmill_hub}


static func _make_chimney_smoke() -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.amount = 14
	gp.lifetime = 3.8
	gp.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 10, 8))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.35, 1.0, 0.2)
	pm.spread = 16.0
	pm.gravity = Vector3(0.15, 0.25, 0.08)
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.15
	pm.scale_min = 0.28
	pm.scale_max = 0.72
	gp.process_material = pm
	var sph := SphereMesh.new(); sph.radius = 0.42; sph.height = 0.76; sph.radial_segments = 6; sph.rings = 4
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.95, 0.94, 0.90, 0.42)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sph.material = smat
	gp.draw_pass_1 = sph
	return gp


static func _add_oak_barrel(parent: Node3D, pos: Vector3, wood_mat: Material, iron_mat: Material) -> void:
	var b := CylinderMesh.new(); b.top_radius = 0.30; b.bottom_radius = 0.30; b.height = 0.78; b.radial_segments = 10
	add_mesh(parent, b, wood_mat, pos + Vector3(0, 0.39, 0))
	var hoop := CylinderMesh.new(); hoop.top_radius = 0.315; hoop.bottom_radius = 0.315; hoop.height = 0.06; hoop.radial_segments = 10
	add_mesh(parent, hoop, iron_mat, pos + Vector3(0, 0.20, 0))
	add_mesh(parent, hoop, iron_mat, pos + Vector3(0, 0.58, 0))


static func _add_wood_bench(parent: Node3D, pos: Vector3, yaw_deg: float, plank_mat: Material, leg_mat: Material) -> void:
	var bn := Node3D.new()
	bn.position = pos
	bn.rotation_degrees.y = yaw_deg
	var seat := BoxMesh.new(); seat.size = Vector3(1.65, 0.10, 0.48)
	add_mesh(bn, seat, plank_mat, Vector3(0, 0.44, 0))
	var leg := BoxMesh.new(); leg.size = Vector3(0.14, 0.42, 0.42)
	add_mesh(bn, leg, leg_mat, Vector3(-0.62, 0.21, 0))
	add_mesh(bn, leg, leg_mat, Vector3(0.62, 0.21, 0))
	parent.add_child(bn)


static func create_village_well() -> Node3D:
	var root := Node3D.new()
	var stone_mat := make_arch_mat(PainterlyTextures.get_stone_masonry_texture(), Color("#aba89e"), Vector2(3.0, 1.2), 0.12)
	var timber_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#6a462c"), Vector2(1.2, 1.2), 0.10)
	var roof_mat := make_arch_mat(PainterlyTextures.get_roof_shingle_texture(), Color("#54789c"), Vector2(2.0, 1.6), 0.14)
	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = Color("#58cde0")
	water_mat.emission_enabled = true
	water_mat.emission = Color("#2f9db5")
	water_mat.emission_energy_multiplier = 0.45
	water_mat.roughness = 0.25
	var iron_mat := make_cel_mat(Color("#3b414a"), 0.25)

	root.add_child(make_drop_shadow(1.55, 1.35))
	# Circular fieldstone well wall + rim cap + sparkling spring water inside
	var wall := CylinderMesh.new(); wall.top_radius = 1.05; wall.bottom_radius = 1.15; wall.height = 0.92; wall.radial_segments = 14
	add_mesh(root, wall, stone_mat, Vector3(0, 0.46, 0))
	var rim := TorusMesh.new(); rim.inner_radius = 0.86; rim.outer_radius = 1.14; rim.rings = 16; rim.ring_segments = 6
	add_mesh(root, rim, stone_mat, Vector3(0, 0.94, 0))
	var water := CylinderMesh.new(); water.top_radius = 0.87; water.bottom_radius = 0.87; water.height = 0.10; water.radial_segments = 14
	add_mesh(root, water, water_mat, Vector3(0, 0.84, 0), Vector3.ZERO, Vector3.ONE, false)

	# Timber posts + wooden crank roller + taut rope + hanging wooden bucket + pitched shingle roof
	var post := BoxMesh.new(); post.size = Vector3(0.16, 1.75, 0.16)
	add_mesh(root, post, timber_mat, Vector3(-0.92, 1.68, 0))
	add_mesh(root, post, timber_mat, Vector3(0.92, 1.68, 0))
	var roller := CylinderMesh.new(); roller.top_radius = 0.09; roller.bottom_radius = 0.09; roller.height = 1.85; roller.radial_segments = 8
	add_mesh(root, roller, timber_mat, Vector3(0, 1.76, 0), Vector3(0, 0, 90))
	var rope := CylinderMesh.new(); rope.top_radius = 0.018; rope.bottom_radius = 0.018; rope.height = 0.65; rope.radial_segments = 6
	add_mesh(root, rope, make_cel_mat(Color("#d4bc88"), 0.12), Vector3(0, 1.44, 0.02), Vector3.ZERO, Vector3.ONE, false)
	var bucket := CylinderMesh.new(); bucket.top_radius = 0.22; bucket.bottom_radius = 0.17; bucket.height = 0.28; bucket.radial_segments = 10
	add_mesh(root, bucket, timber_mat, Vector3(0, 1.16, 0.02))
	var b_hoop := CylinderMesh.new(); b_hoop.top_radius = 0.225; b_hoop.bottom_radius = 0.225; b_hoop.height = 0.04; b_hoop.radial_segments = 10
	add_mesh(root, b_hoop, iron_mat, Vector3(0, 1.24, 0.02))
	var crank := BoxMesh.new(); crank.size = Vector3(0.14, 0.34, 0.08)
	add_mesh(root, crank, iron_mat, Vector3(1.06, 1.66, 0))
	var roof := PrismMesh.new(); roof.size = Vector3(1.65, 0.78, 2.45)
	add_mesh(root, roof, roof_mat, Vector3(0, 2.86, 0), Vector3(0, 90, 0))

	# Solid collider (Layer 4)
	var body := StaticBody3D.new()
	body.collision_layer = 1 << 3
	body.collision_mask = 0
	body.set_meta("surface", "stone")
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new(); cyl.radius = 1.15; cyl.height = 2.4
	col.shape = cyl; col.position.y = 1.2
	body.add_child(col)
	root.add_child(body)
	return root


static func create_street_lantern() -> Dictionary:
	var root := Node3D.new()
	var iron_mat := make_cel_mat(Color("#363d44"), 0.26, 0.42)
	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.albedo_color = Color("#fff2b8")
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color("#ffba4d")
	bulb_mat.emission_energy_multiplier = 1.6

	root.add_child(make_drop_shadow(0.45, 0.38))
	var base := CylinderMesh.new(); base.top_radius = 0.14; base.bottom_radius = 0.22; base.height = 0.42; base.radial_segments = 8
	add_mesh(root, base, iron_mat, Vector3(0, 0.21, 0))
	var post := CylinderMesh.new(); post.top_radius = 0.06; post.bottom_radius = 0.085; post.height = 2.65; post.radial_segments = 8
	add_mesh(root, post, iron_mat, Vector3(0, 1.55, 0))
	# Curved top bracket arm + wrought-iron hanging lantern cage
	var arm := BoxMesh.new(); arm.size = Vector3(0.08, 0.08, 0.62)
	add_mesh(root, arm, iron_mat, Vector3(0, 2.86, 0.28))
	var brace := BoxMesh.new(); brace.size = Vector3(0.06, 0.48, 0.06)
	add_mesh(root, brace, iron_mat, Vector3(0, 2.66, 0.16), Vector3(-42, 0, 0))
	var cap := CylinderMesh.new(); cap.top_radius = 0.04; cap.bottom_radius = 0.24; cap.height = 0.18; cap.radial_segments = 6
	add_mesh(root, cap, iron_mat, Vector3(0, 2.70, 0.52))
	var bulb := CylinderMesh.new(); bulb.top_radius = 0.16; bulb.bottom_radius = 0.12; bulb.height = 0.30; bulb.radial_segments = 6
	add_mesh(root, bulb, bulb_mat, Vector3(0, 2.48, 0.52), Vector3.ZERO, Vector3.ONE, false)
	var foot := CylinderMesh.new(); foot.top_radius = 0.14; foot.bottom_radius = 0.06; foot.height = 0.10; foot.radial_segments = 6
	add_mesh(root, foot, iron_mat, Vector3(0, 2.30, 0.52))

	var light := OmniLight3D.new()
	light.light_color = Color("#ffbc66")
	light.light_energy = 0.6
	light.omni_range = 10.0
	light.position = Vector3(0, 2.45, 0.52)
	root.add_child(light)

	var body := StaticBody3D.new()
	body.collision_layer = 1 << 3
	body.collision_mask = 0
	body.set_meta("surface", "stone")
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new(); cyl.radius = 0.16; cyl.height = 2.9
	col.shape = cyl; col.position.y = 1.45
	body.add_child(col)
	root.add_child(body)

	return {"root": root, "light": light}


static func create_campfire() -> Dictionary:
	var root := Node3D.new()
	var stone_mat := make_arch_mat(PainterlyTextures.get_stone_masonry_texture(), Color("#8d918b"), Vector2(1.0, 1.0), 0.12)
	var log_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#5c3d24"), Vector2(1.0, 1.0), 0.10)
	var iron_mat := make_cel_mat(Color("#2f353d"), 0.25, 0.45)

	# Ring of rounded hearth boulders + glowing ember bed
	for i in 10:
		var a := float(i) * TAU / 10.0
		var st := SphereMesh.new()
		st.radius = 0.22 + float(i % 2) * 0.05
		st.height = 0.34
		st.radial_segments = 7
		st.rings = 4
		add_mesh(root, st, stone_mat, Vector3(cos(a) * 0.82, 0.12, sin(a) * 0.82))

	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color("#ff5b1c")
	ember_mat.emission_enabled = true
	ember_mat.emission = Color("#ff4714")
	ember_mat.emission_energy_multiplier = 1.8
	var bed := CylinderMesh.new(); bed.top_radius = 0.62; bed.bottom_radius = 0.68; bed.height = 0.08; bed.radial_segments = 10
	add_mesh(root, bed, ember_mat, Vector3(0, 0.05, 0), Vector3.ZERO, Vector3.ONE, false)

	var log_m := CylinderMesh.new()
	log_m.top_radius = 0.095; log_m.bottom_radius = 0.11; log_m.height = 1.15; log_m.radial_segments = 7
	add_mesh(root, log_m, log_mat, Vector3(0, 0.16, 0), Vector3(0, 20, 82))
	add_mesh(root, log_m, log_mat, Vector3(0, 0.18, 0), Vector3(0, 110, 82))
	add_mesh(root, log_m, log_mat, Vector3(0, 0.20, 0), Vector3(0, 65, 76))

	# Wrought-iron tripod & hanging camp stew cauldron!
	var pole := CylinderMesh.new(); pole.top_radius = 0.03; pole.bottom_radius = 0.035; pole.height = 2.05; pole.radial_segments = 6
	for ti in 3:
		var ta := float(ti) * TAU / 3.0 + 0.4
		add_mesh(root, pole, iron_mat, Vector3(cos(ta) * 0.56, 0.90, sin(ta) * 0.56), Vector3(-sin(ta) * 24.0, 0.0, cos(ta) * 24.0))
	var pot := SphereMesh.new(); pot.radius = 0.34; pot.height = 0.56; pot.radial_segments = 10; pot.rings = 6
	add_mesh(root, pot, iron_mat, Vector3(0, 0.92, 0))
	var stew_mat := make_cel_mat(Color("#e89a48"), 0.22)
	var stew := CylinderMesh.new(); stew.top_radius = 0.26; stew.bottom_radius = 0.26; stew.height = 0.06; stew.radial_segments = 10
	add_mesh(root, stew, stew_mat, Vector3(0, 1.16, 0), Vector3.ZERO, Vector3.ONE, false)

	# Curved wooden sitting logs flanking the campfire
	var seat_log := CylinderMesh.new(); seat_log.top_radius = 0.22; seat_log.bottom_radius = 0.24; seat_log.height = 1.65; seat_log.radial_segments = 8
	add_mesh(root, seat_log, log_mat, Vector3(-1.85, 0.22, 0.45), Vector3(90, 22, 0))
	add_mesh(root, seat_log, log_mat, Vector3(0.45, 0.22, 1.95), Vector3(90, -76, 0))

	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color("#ffba47")
	flame_mat.emission_enabled = true
	flame_mat.emission = Color("#ff7c24")
	flame_mat.emission_energy_multiplier = 2.2
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02; cone.bottom_radius = 0.36; cone.height = 0.78; cone.radial_segments = 7
	var flame := add_mesh(root, cone, flame_mat, Vector3(0, 0.44, 0), Vector3.ZERO, Vector3.ONE, false)

	var light := OmniLight3D.new()
	light.light_color = Color("#ffae52")
	light.light_energy = 1.5
	light.omni_range = 11.5
	light.position = Vector3(0, 1.25, 0)
	root.add_child(light)

	var body := StaticBody3D.new()
	body.collision_layer = 1 << 3
	body.collision_mask = 0
	body.set_meta("surface", "stone")
	body.add_to_group("town_nav_source")
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new(); cyl.radius = 1.15; cyl.height = 1.6
	col.shape = cyl; col.position.y = 0.8
	body.add_child(col)
	root.add_child(body)

	return {"root": root, "flame": flame, "light": light}


static func create_notice_board() -> Node3D:
	var root := Node3D.new()
	var wood_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#634128"), Vector2(1.2, 1.5), 0.12)
	var plank_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#9e7147"), Vector2(1.6, 1.2), 0.12)
	var paper_a := make_cel_mat(Color("#f6ebcd"), 0.10)
	var paper_b := make_cel_mat(Color("#f0d8b4"), 0.10)
	var seal_mat := make_cel_mat(Color("#cf4138"), 0.22)
	var roof_mat := make_arch_mat(PainterlyTextures.get_roof_shingle_texture(), Color("#b8533b"), Vector2(2.2, 1.2), 0.14)
	var iron_mat := make_cel_mat(Color("#363d44"), 0.25)

	root.add_child(make_drop_shadow(1.55, 0.85))
	# Stone footings + sturdy timber posts with angled base struts
	var foot := BoxMesh.new(); foot.size = Vector3(0.36, 0.28, 0.36)
	var post := BoxMesh.new(); post.size = Vector3(0.20, 2.45, 0.20)
	var strut := BoxMesh.new(); strut.size = Vector3(0.12, 0.65, 0.12)
	for sx in [-1.15, 1.15]:
		add_mesh(root, foot, make_cel_mat(Color("#8c8c84"), 0.1), Vector3(sx, 0.14, 0))
		add_mesh(root, post, wood_mat, Vector3(sx, 1.32, 0))
		add_mesh(root, strut, wood_mat, Vector3(sx, 0.42, 0.24), Vector3(-36, 0, 0))
		add_mesh(root, strut, wood_mat, Vector3(sx, 0.42, -0.24), Vector3(36, 0, 0))

	# Framed plank board
	var frame_tb := BoxMesh.new(); frame_tb.size = Vector3(2.38, 0.16, 0.22)
	add_mesh(root, frame_tb, wood_mat, Vector3(0, 2.24, 0))
	add_mesh(root, frame_tb, wood_mat, Vector3(0, 0.84, 0))
	var board := BoxMesh.new(); board.size = Vector3(2.18, 1.32, 0.12)
	add_mesh(root, board, plank_mat, Vector3(0, 1.54, 0))

	# 4 Varied pinned parchment commission notices with red wax seals
	var specs := [
		[Vector3(-0.68, 1.66, 0.08), Vector3(0.46, 0.56, 0.03), 5.0, paper_a],
		[Vector3(-0.10, 1.48, 0.08), Vector3(0.50, 0.60, 0.03), -4.0, paper_b],
		[Vector3(0.46, 1.70, 0.08), Vector3(0.44, 0.50, 0.03), 3.0, paper_a],
		[Vector3(0.76, 1.24, 0.08), Vector3(0.38, 0.44, 0.03), -6.0, paper_b]
	]
	var seal := SphereMesh.new(); seal.radius = 0.045; seal.height = 0.09
	for sp in specs:
		var nm := BoxMesh.new(); nm.size = sp[1] as Vector3
		var np := sp[0] as Vector3
		add_mesh(root, nm, sp[3] as Material, np, Vector3(0, 0, float(sp[2])), Vector3.ONE, false)
		add_mesh(root, seal, seal_mat, np + Vector3(0, (sp[1] as Vector3).y * 0.36, 0.025), Vector3.ZERO, Vector3.ONE, false)

	# Shingled overhanging pitched roof + side hanging lantern
	var cap := PrismMesh.new(); cap.size = Vector3(1.18, 0.56, 2.82)
	add_mesh(root, cap, roof_mat, Vector3(0, 2.66, 0), Vector3(0, 90, 0))
	var ridge := BoxMesh.new(); ridge.size = Vector3(2.92, 0.12, 0.16)
	add_mesh(root, ridge, wood_mat, Vector3(0, 2.95, 0))
	var hook := BoxMesh.new(); hook.size = Vector3(0.38, 0.07, 0.07)
	add_mesh(root, hook, iron_mat, Vector3(1.36, 2.34, 0.0))
	var l_bulb := StandardMaterial3D.new()
	l_bulb.albedo_color = Color("#ffebb0"); l_bulb.emission_enabled = true; l_bulb.emission = Color("#ffb647"); l_bulb.emission_energy_multiplier = 1.8
	var lan := CylinderMesh.new(); lan.top_radius = 0.11; lan.bottom_radius = 0.09; lan.height = 0.24; lan.radial_segments = 6
	add_mesh(root, lan, l_bulb, Vector3(1.50, 2.16, 0.0), Vector3.ZERO, Vector3.ONE, false)

	var body := StaticBody3D.new()
	body.collision_layer = 1 << 3
	body.collision_mask = 0
	body.set_meta("surface", "wood")
	var col := CollisionShape3D.new()
	var bsh := BoxShape3D.new(); bsh.size = Vector3(2.45, 2.9, 0.52)
	col.shape = bsh; col.position.y = 1.45
	body.add_child(col)
	root.add_child(body)

	return root


static func create_signpost() -> Node3D:
	var root := Node3D.new()
	var wood_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#734f30"), Vector2(1.0, 1.5), 0.12)
	var board_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#c89e6c"), Vector2(1.4, 0.8), 0.14)
	root.add_child(make_drop_shadow(0.55, 0.45))

	var post := CylinderMesh.new()
	post.top_radius = 0.085; post.bottom_radius = 0.115; post.height = 1.92; post.radial_segments = 8
	add_mesh(root, post, wood_mat, Vector3(0, 0.96, 0))

	var sign_b := BoxMesh.new()
	sign_b.size = Vector3(1.25, 0.34, 0.09)
	add_mesh(root, sign_b, board_mat, Vector3(0.28, 1.56, 0), Vector3(0, 38, 0))
	var sign_tip := PrismMesh.new()
	sign_tip.size = Vector3(0.34, 0.24, 0.09)
	add_mesh(root, sign_tip, board_mat, Vector3(0.84, 1.56, -0.44), Vector3(0, 38, -90))

	var body := StaticBody3D.new()
	body.collision_layer = 1 << 3
	body.collision_mask = 0
	body.set_meta("surface", "wood")
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new(); cyl.radius = 0.18; cyl.height = 2.0
	col.shape = cyl; col.position.y = 1.0
	body.add_child(col)
	root.add_child(body)

	return root


static func create_npc_rig(role: String) -> Dictionary:
	## Sculpted, articulated 3D Ghibli villager rig with unique costume, hairstyle,
	## face expression, handheld prop, and animatable head/torso/arm joints!
	var root := Node3D.new()
	root.add_child(make_drop_shadow(0.56, 0.46))

	var skin_col := Color("#eab990") if role == "smith" else Color("#f4cfb0")
	var skin_mat := make_cel_mat(skin_col, 0.16)
	var face_mat := make_textured_cel_mat(PainterlyTextures.get_npc_face_texture(role))
	var cream_mat := make_cel_mat(Color("#f4ebd4"), 0.18)
	var boot_mat := make_cel_mat(Color("#543622"), 0.14)
	var leather_mat := make_cel_mat(Color("#5c3a22"), 0.15)
	var gold_mat := make_cel_mat(Color("#ebc452"), 0.35, 0.35)
	var iron_mat := make_cel_mat(Color("#565e6b"), 0.32, 0.35)

	var body_scale := Vector3(1.12, 1.04, 1.12) if role == "smith" else Vector3.ONE
	var visual := Node3D.new()
	visual.scale = body_scale
	root.add_child(visual)

	# Articulated hip-pivoted legs & boots for lively walking animation!
	var leg_mat := make_cel_mat(Color("#43423c"), 0.12)
	var left_leg := Node3D.new()
	left_leg.position = Vector3(-0.14, 0.48, 0.0)
	var right_leg := Node3D.new()
	right_leg.position = Vector3(0.14, 0.48, 0.0)
	for leg_n in [left_leg, right_leg]:
		var thigh := CapsuleMesh.new(); thigh.radius = 0.088; thigh.height = 0.32; thigh.radial_segments = 10; thigh.rings = 4
		add_mesh(leg_n, thigh, leg_mat, Vector3(0.0, -0.18, 0.0))
		var boot := CapsuleMesh.new(); boot.radius = 0.095; boot.height = 0.24; boot.radial_segments = 10; boot.rings = 4
		add_mesh(leg_n, boot, boot_mat, Vector3(0.0, -0.37, 0.03), Vector3(82, 0, 0))
		visual.add_child(leg_n)

	# Articulated Torso
	var torso := Node3D.new()
	torso.position.y = 0.48
	visual.add_child(torso)

	var tunic_mat: ShaderMaterial
	var accent_mat: ShaderMaterial
	var hair_mat: ShaderMaterial
	var hat_mat: ShaderMaterial
	if role == "mayor":
		tunic_mat = make_cel_mat(Color("#3e7c6d"), 0.22)
		accent_mat = make_cel_mat(Color("#a8433b"), 0.22)
		hair_mat = make_cel_mat(Color("#6a4228"), 0.18)
		hat_mat = make_cel_mat(Color("#e8c36c"), 0.22)
	elif role == "smith":
		tunic_mat = make_cel_mat(Color("#e8dec6"), 0.16)
		accent_mat = make_cel_mat(Color("#6e4328"), 0.16)
		hair_mat = make_cel_mat(Color("#3b2d27"), 0.16)
		hat_mat = make_cel_mat(Color("#546070"), 0.20)
	elif role == "lilian":
		# Warm apricot-orange baker/miller dress + snowy flour apron + honey hair + straw sunhat
		tunic_mat = make_cel_mat(Color("#df843e"), 0.24)
		accent_mat = make_cel_mat(Color("#fbf5e6"), 0.18)
		hair_mat = make_cel_mat(Color("#d99c42"), 0.20)
		hat_mat = make_cel_mat(Color("#edd07b"), 0.22)
	elif role == "selena":
		# Royal indigo scholar cloak + ivory tunic + midnight hair + teal crystal accent
		tunic_mat = make_cel_mat(Color("#f0e8d4"), 0.18)
		accent_mat = make_cel_mat(Color("#334c7d"), 0.24)
		hair_mat = make_cel_mat(Color("#2e3c5c"), 0.18)
		hat_mat = make_cel_mat(Color("#476ca8"), 0.22)
	elif role == "freya":
		# Forest-sage ranger tunic + warm crimson scarf + olive-green wild hair
		tunic_mat = make_cel_mat(Color("#4d7c46"), 0.22)
		accent_mat = make_cel_mat(Color("#c44d3c"), 0.22)
		hair_mat = make_cel_mat(Color("#4a6e3e"), 0.20)
		hat_mat = make_cel_mat(Color("#6b4a2e"), 0.18)
	else:
		# Innkeeper Mira: rose-terracotta cottage dress + crisp white apron
		tunic_mat = make_cel_mat(Color("#c45c6c"), 0.22)
		accent_mat = make_cel_mat(Color("#f7f1e3"), 0.18)
		hair_mat = make_cel_mat(Color("#8c4828"), 0.20)
		hat_mat = make_cel_mat(Color("#f0d8a8"), 0.20)

	# Skirt / coat lower flare + smooth capsule upper torso
	var is_dress := (role == "inn" or role == "lilian")
	var skirt := CylinderMesh.new()
	skirt.top_radius = 0.23
	skirt.bottom_radius = 0.38 if is_dress else 0.31
	skirt.height = 0.36 if is_dress else 0.24
	skirt.radial_segments = 14
	add_mesh(torso, skirt, tunic_mat, Vector3(0, 0.02 if is_dress else 0.08, 0))

	var chest := CapsuleMesh.new(); chest.radius = 0.23; chest.height = 0.56; chest.radial_segments = 14; chest.rings = 6
	add_mesh(torso, chest, tunic_mat, Vector3(0, 0.38, 0), Vector3.ZERO, Vector3(1.06, 1.0, 0.90))

	# Distinct costume layers per NPC!
	if role == "mayor":
		var cape := CylinderMesh.new(); cape.top_radius = 0.20; cape.bottom_radius = 0.34; cape.height = 0.26; cape.radial_segments = 14
		add_mesh(torso, cape, accent_mat, Vector3(0, 0.52, -0.02))
		var jabot := CapsuleMesh.new(); jabot.radius = 0.075; jabot.height = 0.22; jabot.radial_segments = 8
		add_mesh(torso, jabot, cream_mat, Vector3(0, 0.48, 0.21))
		var belt := CylinderMesh.new(); belt.top_radius = 0.255; belt.bottom_radius = 0.265; belt.height = 0.08; belt.radial_segments = 12
		add_mesh(torso, belt, leather_mat, Vector3(0, 0.20, 0))
		var buckle := SphereMesh.new(); buckle.radius = 0.06; buckle.height = 0.10
		add_mesh(torso, buckle, gold_mat, Vector3(0, 0.20, 0.25))
	elif role == "smith":
		var apron := BoxMesh.new(); apron.size = Vector3(0.36, 0.62, 0.12)
		add_mesh(torso, apron, accent_mat, Vector3(0, 0.24, 0.18))
		var strap := BoxMesh.new(); strap.size = Vector3(0.08, 0.26, 0.42)
		add_mesh(torso, strap, leather_mat, Vector3(-0.14, 0.54, 0.0))
		add_mesh(torso, strap, leather_mat, Vector3(0.14, 0.54, 0.0))
		var belt := CylinderMesh.new(); belt.top_radius = 0.265; belt.bottom_radius = 0.275; belt.height = 0.10; belt.radial_segments = 12
		add_mesh(torso, belt, leather_mat, Vector3(0, 0.22, 0))
		var buckle := BoxMesh.new(); buckle.size = Vector3(0.12, 0.11, 0.06)
		add_mesh(torso, buckle, gold_mat, Vector3(0, 0.22, 0.27))
	elif role == "selena":
		# Scholarly indigo mantle cape + leather field satchel + gold brooch!
		var cape := CylinderMesh.new(); cape.top_radius = 0.21; cape.bottom_radius = 0.36; cape.height = 0.32; cape.radial_segments = 14
		add_mesh(torso, cape, accent_mat, Vector3(0, 0.50, -0.02))
		var brooch := SphereMesh.new(); brooch.radius = 0.06; brooch.height = 0.10
		add_mesh(torso, brooch, make_cel_mat(Color("#5eead4"), 0.4, 0.3), Vector3(0, 0.54, 0.24))
		var satchel := BoxMesh.new(); satchel.size = Vector3(0.14, 0.26, 0.22)
		add_mesh(torso, satchel, leather_mat, Vector3(-0.28, 0.22, -0.04))
	elif role == "freya":
		# Ranger shoulder mantle + crimson scout scarf + leather belt & quiver on back!
		var shawl := SphereMesh.new(); shawl.radius = 0.28; shawl.height = 0.24; shawl.radial_segments = 12; shawl.rings = 6
		add_mesh(torso, shawl, hat_mat, Vector3(0, 0.52, 0), Vector3.ZERO, Vector3(1.12, 0.72, 0.94))
		var scarf := TorusMesh.new(); scarf.inner_radius = 0.17; scarf.outer_radius = 0.25; scarf.rings = 14; scarf.ring_segments = 6
		add_mesh(torso, scarf, accent_mat, Vector3(0, 0.62, 0.0))
		var quiv := CylinderMesh.new(); quiv.top_radius = 0.08; quiv.bottom_radius = 0.065; quiv.height = 0.50; quiv.radial_segments = 8
		add_mesh(torso, quiv, leather_mat, Vector3(-0.14, 0.42, -0.24), Vector3(12, 0, 24))
		var belt := CylinderMesh.new(); belt.top_radius = 0.255; belt.bottom_radius = 0.265; belt.height = 0.08; belt.radial_segments = 12
		add_mesh(torso, belt, leather_mat, Vector3(0, 0.20, 0))
	else:
		# Mira & Lilian: cozy shawl/collar + crisp white ruffled front apron + ribbon bow on back
		var shawl := SphereMesh.new(); shawl.radius = 0.28; shawl.height = 0.24; shawl.radial_segments = 12; shawl.rings = 6
		add_mesh(torso, shawl, hat_mat, Vector3(0, 0.54, 0), Vector3.ZERO, Vector3(1.12, 0.72, 0.96))
		var apron := CylinderMesh.new(); apron.top_radius = 0.22; apron.bottom_radius = 0.34; apron.height = 0.38; apron.radial_segments = 12
		add_mesh(torso, apron, accent_mat, Vector3(0, 0.06, 0.06), Vector3.ZERO, Vector3(0.82, 1.0, 0.86))
		var bow := SphereMesh.new(); bow.radius = 0.11; bow.height = 0.16; bow.radial_segments = 8
		add_mesh(torso, bow, accent_mat, Vector3(0, 0.20, -0.25), Vector3.ZERO, Vector3(1.3, 0.85, 0.6))

	# Articulated Arms (shoulders -> hands)
	var sleeve_mat := skin_mat if role == "smith" else tunic_mat
	var left_arm := Node3D.new(); left_arm.position = Vector3(-0.30, 0.52, 0)
	var right_arm := Node3D.new(); right_arm.position = Vector3(0.30, 0.52, 0)
	for arm_n in [left_arm, right_arm]:
		var upper := CapsuleMesh.new(); upper.radius = 0.082; upper.height = 0.36; upper.radial_segments = 10; upper.rings = 4
		add_mesh(arm_n, upper, sleeve_mat, Vector3(0, -0.17, 0))
		if role == "smith":
			var cuff := CylinderMesh.new(); cuff.top_radius = 0.095; cuff.bottom_radius = 0.095; cuff.height = 0.14; cuff.radial_segments = 10
			add_mesh(arm_n, cuff, tunic_mat, Vector3(0, -0.05, 0))
		var hand := SphereMesh.new(); hand.radius = 0.078; hand.height = 0.15; hand.radial_segments = 10; hand.rings = 5
		add_mesh(arm_n, hand, skin_mat, Vector3(0, -0.36, 0.02))
	torso.add_child(left_arm)
	torso.add_child(right_arm)

	# Handheld Signature Props!
	if role == "mayor":
		var scroll := CylinderMesh.new(); scroll.top_radius = 0.048; scroll.bottom_radius = 0.048; scroll.height = 0.42; scroll.radial_segments = 8
		add_mesh(right_arm, scroll, cream_mat, Vector3(0, -0.36, 0.16), Vector3(72, 10, 0))
		var rib := CylinderMesh.new(); rib.top_radius = 0.054; rib.bottom_radius = 0.054; rib.height = 0.06; rib.radial_segments = 8
		add_mesh(right_arm, rib, accent_mat, Vector3(0, -0.36, 0.16), Vector3(72, 10, 0))
	elif role == "smith":
		var ham := Node3D.new(); ham.position = Vector3(0.04, -0.35, 0.08); ham.rotation_degrees = Vector3(132, 0, -14)
		var h_grip := CylinderMesh.new(); h_grip.top_radius = 0.034; h_grip.bottom_radius = 0.038; h_grip.height = 0.72; h_grip.radial_segments = 8
		add_mesh(ham, h_grip, leather_mat, Vector3(0, 0.28, 0))
		var h_head := BoxMesh.new(); h_head.size = Vector3(0.20, 0.20, 0.40)
		add_mesh(ham, h_head, iron_mat, Vector3(0, 0.64, 0))
		right_arm.add_child(ham)
	elif role == "lilian":
		# Fresh berry pie on a wooden baking tray in right arm!
		var tray := CylinderMesh.new(); tray.top_radius = 0.22; tray.bottom_radius = 0.20; tray.height = 0.05; tray.radial_segments = 12
		add_mesh(right_arm, tray, make_cel_mat(Color("#b58044"), 0.16), Vector3(-0.04, -0.34, 0.22))
		var pie := CylinderMesh.new(); pie.top_radius = 0.16; pie.bottom_radius = 0.18; pie.height = 0.08; pie.radial_segments = 10
		add_mesh(right_arm, pie, make_cel_mat(Color("#e8ad52"), 0.22), Vector3(-0.04, -0.28, 0.22))
		var jam := SphereMesh.new(); jam.radius = 0.08; jam.height = 0.06
		add_mesh(right_arm, jam, make_cel_mat(Color("#d94356"), 0.26), Vector3(-0.04, -0.23, 0.22), Vector3.ZERO, Vector3.ONE, false)
	elif role == "selena":
		# Leather-bound Elemental Research Journal + glowing wind-teal crystal prism!
		var book := BoxMesh.new(); book.size = Vector3(0.24, 0.06, 0.30)
		add_mesh(left_arm, book, accent_mat, Vector3(0.06, -0.34, 0.20), Vector3(16, 12, 0))
		var pages := BoxMesh.new(); pages.size = Vector3(0.21, 0.05, 0.27)
		add_mesh(left_arm, pages, cream_mat, Vector3(0.06, -0.32, 0.20), Vector3(16, 12, 0))
		var cry_m := StandardMaterial3D.new()
		cry_m.albedo_color = Color("#5eead4"); cry_m.emission_enabled = true; cry_m.emission = Color("#5eead4")
		cry_m.emission_energy_multiplier = 1.6; cry_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var cry := CylinderMesh.new(); cry.top_radius = 0.01; cry.bottom_radius = 0.07; cry.height = 0.22; cry.radial_segments = 5
		add_mesh(right_arm, cry, cry_m, Vector3(0.0, -0.34, 0.16), Vector3(20, 0, -14), Vector3.ONE, false)
	elif role == "freya":
		# Ranger hunting bow held relaxed in left hand
		var bow_m := make_cel_mat(Color("#8c582e"), 0.2)
		var arc := TorusMesh.new(); arc.inner_radius = 0.36; arc.outer_radius = 0.41; arc.rings = 16; arc.ring_segments = 5
		add_mesh(left_arm, arc, bow_m, Vector3(0.02, -0.34, 0.14), Vector3(0, 90, 0), Vector3(0.42, 1.0, 1.0))
	else:
		# Woven wooden basket with fresh golden bread loaves in left arm!
		var bask := CylinderMesh.new(); bask.top_radius = 0.20; bask.bottom_radius = 0.15; bask.height = 0.22; bask.radial_segments = 10
		add_mesh(left_arm, bask, make_cel_mat(Color("#c49658"), 0.16), Vector3(0.08, -0.34, 0.18))
		var loaf := SphereMesh.new(); loaf.radius = 0.11; loaf.height = 0.14
		add_mesh(left_arm, loaf, make_cel_mat(Color("#e8b664"), 0.2), Vector3(0.08, -0.22, 0.18), Vector3.ZERO, Vector3(1.2, 0.8, 0.9))

	# Articulated Head + Distinct Hair + Distinct Hat!
	var head := Node3D.new()
	head.position = Vector3(0, 0.72, 0)
	torso.add_child(head)

	var skull := SphereMesh.new(); skull.radius = 0.27; skull.height = 0.52; skull.radial_segments = 14; skull.rings = 8
	add_mesh(head, skull, skin_mat, Vector3(0, 0.18, 0))
	var face_q := QuadMesh.new(); face_q.size = Vector2(0.32, 0.32)
	add_mesh(head, face_q, face_mat, Vector3(0, 0.17, 0.258), Vector3.ZERO, Vector3.ONE, false)

	var hair_back := SphereMesh.new(); hair_back.radius = 0.30; hair_back.height = 0.50; hair_back.radial_segments = 14; hair_back.rings = 8
	add_mesh(head, hair_back, hair_mat, Vector3(0, 0.23, -0.05))

	if role == "mayor":
		var lock := CapsuleMesh.new(); lock.radius = 0.085; lock.height = 0.36; lock.radial_segments = 8
		add_mesh(head, lock, hair_mat, Vector3(-0.24, 0.08, 0.02), Vector3(0, 0, 14))
		add_mesh(head, lock, hair_mat, Vector3(0.24, 0.08, 0.02), Vector3(0, 0, -14))
		var hat := Node3D.new(); hat.position = Vector3(0, 0.42, -0.06); hat.rotation_degrees.x = -22.0
		var brim := CylinderMesh.new(); brim.top_radius = 0.28; brim.bottom_radius = 0.52; brim.height = 0.07; brim.radial_segments = 14
		add_mesh(hat, brim, hat_mat, Vector3.ZERO)
		var crown := CylinderMesh.new(); crown.top_radius = 0.19; crown.bottom_radius = 0.29; crown.height = 0.24; crown.radial_segments = 14
		add_mesh(hat, crown, hat_mat, Vector3(0, 0.14, 0))
		var band := CylinderMesh.new(); band.top_radius = 0.295; band.bottom_radius = 0.305; band.height = 0.06; band.radial_segments = 14
		add_mesh(hat, band, accent_mat, Vector3(0, 0.05, 0))
		var feather := CapsuleMesh.new(); feather.radius = 0.04; feather.height = 0.32; feather.radial_segments = 6
		add_mesh(hat, feather, accent_mat, Vector3(0.26, 0.22, -0.04), Vector3(-16, 0, -34))
		head.add_child(hat)
	elif role == "smith":
		var beard := SphereMesh.new(); beard.radius = 0.20; beard.height = 0.24; beard.radial_segments = 10; beard.rings = 5
		add_mesh(head, beard, hair_mat, Vector3(0, 0.01, 0.14), Vector3.ZERO, Vector3(1.1, 0.9, 0.85))
		var cap := SphereMesh.new(); cap.radius = 0.31; cap.height = 0.30; cap.radial_segments = 12; cap.rings = 6
		add_mesh(head, cap, hat_mat, Vector3(0, 0.36, -0.06), Vector3(-14, 0, 0), Vector3(1.06, 0.82, 1.08))
		var visor := BoxMesh.new(); visor.size = Vector3(0.32, 0.045, 0.16)
		add_mesh(head, visor, hat_mat, Vector3(0, 0.33, 0.21), Vector3(-6, 0, 0))
	elif role == "lilian":
		# Warm golden-honey twin side braids + pastoral straw sunhat with orange ribbon!
		var braid := CapsuleMesh.new(); braid.radius = 0.08; braid.height = 0.42; braid.radial_segments = 8
		add_mesh(head, braid, hair_mat, Vector3(-0.23, 0.02, 0.04), Vector3(0, 0, 10))
		add_mesh(head, braid, hair_mat, Vector3(0.23, 0.02, 0.04), Vector3(0, 0, -10))
		var hat := Node3D.new(); hat.position = Vector3(0, 0.41, -0.05); hat.rotation_degrees.x = -18.0
		var brim := CylinderMesh.new(); brim.top_radius = 0.30; brim.bottom_radius = 0.54; brim.height = 0.06; brim.radial_segments = 14
		add_mesh(hat, brim, hat_mat, Vector3.ZERO)
		var crown := SphereMesh.new(); crown.radius = 0.26; crown.height = 0.26; crown.radial_segments = 12; crown.rings = 5
		add_mesh(hat, crown, hat_mat, Vector3(0, 0.10, 0))
		var band := CylinderMesh.new(); band.top_radius = 0.27; band.bottom_radius = 0.28; band.height = 0.06; band.radial_segments = 12
		add_mesh(hat, band, tunic_mat, Vector3(0, 0.04, 0))
		head.add_child(hat)
	elif role == "selena":
		# Neat indigo scholar bob + slanted royal beret with gold tassel!
		var lock := CapsuleMesh.new(); lock.radius = 0.082; lock.height = 0.34; lock.radial_segments = 8
		add_mesh(head, lock, hair_mat, Vector3(-0.24, 0.09, 0.03), Vector3(0, 0, 8))
		add_mesh(head, lock, hair_mat, Vector3(0.24, 0.09, 0.03), Vector3(0, 0, -8))
		var beret := SphereMesh.new(); beret.radius = 0.32; beret.height = 0.24; beret.radial_segments = 14; beret.rings = 6
		add_mesh(head, beret, accent_mat, Vector3(0.05, 0.41, -0.05), Vector3(-16, 0, -16), Vector3(1.12, 0.72, 1.08))
		var pin := SphereMesh.new(); pin.radius = 0.055; pin.height = 0.09
		add_mesh(head, pin, gold_mat, Vector3(0.22, 0.40, 0.10), Vector3.ZERO, Vector3.ONE, false)
	elif role == "freya":
		# Lively ranger high ponytail + leafy headband
		var pony := CapsuleMesh.new(); pony.radius = 0.11; pony.height = 0.42; pony.radial_segments = 8
		add_mesh(head, pony, hair_mat, Vector3(0.0, 0.34, -0.32), Vector3(44, 0, 0))
		var band := TorusMesh.new(); band.inner_radius = 0.25; band.outer_radius = 0.30; band.rings = 14; band.ring_segments = 5
		add_mesh(head, band, accent_mat, Vector3(0, 0.34, -0.02), Vector3(14, 0, 0))
		var leaf := SphereMesh.new(); leaf.radius = 0.07; leaf.height = 0.18
		add_mesh(head, leaf, make_cel_mat(Color("#7ed957"), 0.22), Vector3(0.26, 0.36, 0.04), Vector3(0, 0, -35), Vector3(0.7, 1.0, 0.4), false)
	else:
		# Innkeeper Mira: braided auburn bun + cream linen kerchief hairband!
		var bun := SphereMesh.new(); bun.radius = 0.17; bun.height = 0.28; bun.radial_segments = 10; bun.rings = 6
		add_mesh(head, bun, hair_mat, Vector3(0, 0.28, -0.28))
		var kerchief := TorusMesh.new(); kerchief.inner_radius = 0.24; kerchief.outer_radius = 0.31; kerchief.rings = 14; kerchief.ring_segments = 6
		add_mesh(head, kerchief, accent_mat, Vector3(0, 0.32, -0.03), Vector3(18, 0, 0))
		var cap_puff := SphereMesh.new(); cap_puff.radius = 0.25; cap_puff.height = 0.22; cap_puff.radial_segments = 10; cap_puff.rings = 5
		add_mesh(head, cap_puff, accent_mat, Vector3(0, 0.39, -0.10))

	return {
		"root": root,
		"visual": visual,
		"torso": torso,
		"head": head,
		"left_arm": left_arm,
		"right_arm": right_arm,
		"left_leg": left_leg,
		"right_leg": right_leg,
		"role": role,
		"base_yaw": 0.0
	}


static func create_town_archway() -> Dictionary:
	## Rustic Ghibli timber & stone entrance gate framing the road into expanded Elvia Town!
	var root := Node3D.new()
	var stone_mat := make_arch_mat(PainterlyTextures.get_stone_masonry_texture(), Color("#b4b2a8"), Vector2(1.4, 1.0), 0.10)
	var timber_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#6a462c"), Vector2(1.0, 2.0), 0.12)
	var roof_mat := make_arch_mat(PainterlyTextures.get_roof_shingle_texture(), Color("#c45c40"), Vector2(2.4, 1.0), 0.14)
	var banner_mat := make_cel_mat(Color("#f4e8c4"), 0.18)
	var accent_mat := make_cel_mat(Color("#548c4f"), 0.20)

	var span := 4.8
	for sx: float in [-span * 0.5, span * 0.5]:
		var plinth := BoxMesh.new(); plinth.size = Vector3(0.76, 0.85, 0.76)
		add_mesh(root, plinth, stone_mat, Vector3(sx, 0.42, 0.0))
		var post := CylinderMesh.new(); post.top_radius = 0.20; post.bottom_radius = 0.24; post.height = 3.85; post.radial_segments = 8
		add_mesh(root, post, timber_mat, Vector3(sx, 2.35, 0.0))
		# Post collider (wide open road passage in center!)
		var body := StaticBody3D.new()
		body.collision_layer = 1 << 3
		body.collision_mask = 0
		body.set_meta("surface", "wood")
		body.add_to_group("town_nav_source")
		var col := CollisionShape3D.new()
		var bsh := BoxShape3D.new(); bsh.size = Vector3(0.8, 3.8, 0.8)
		col.shape = bsh
		col.position = Vector3(sx, 1.9, 0.0)
		body.add_child(col)
		root.add_child(body)

	var lintel := BoxMesh.new(); lintel.size = Vector3(span + 1.4, 0.34, 0.44)
	add_mesh(root, lintel, timber_mat, Vector3(0.0, 4.10, 0.0))
	var cap_roof := PrismMesh.new(); cap_roof.size = Vector3(1.15, 0.65, span + 1.75)
	add_mesh(root, cap_roof, roof_mat, Vector3(0.0, 4.55, 0.0), Vector3(0.0, 90.0, 0.0))
	var plaque := BoxMesh.new(); plaque.size = Vector3(2.2, 0.56, 0.10)
	add_mesh(root, plaque, banner_mat, Vector3(0.0, 3.68, 0.0))
	var crest := SphereMesh.new(); crest.radius = 0.14; crest.height = 0.20
	add_mesh(root, crest, accent_mat, Vector3(-0.85, 3.68, 0.06), Vector3.ZERO, Vector3.ONE, false)
	add_mesh(root, crest, accent_mat, Vector3(0.85, 3.68, 0.06), Vector3.ZERO, Vector3.ONE, false)

	# Hanging warm lantern beneath the arch center
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color("#fff4c4"); glow_mat.emission_enabled = true
	glow_mat.emission = Color("#ffb845"); glow_mat.emission_energy_multiplier = 2.0
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var lant := BoxMesh.new(); lant.size = Vector3(0.28, 0.34, 0.28)
	add_mesh(root, lant, glow_mat, Vector3(0.0, 3.16, 0.0), Vector3.ZERO, Vector3.ONE, false)
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 3.0, 0.0)
	light.light_color = Color("#ffbe5e")
	light.omni_range = 9.0
	light.light_energy = 0.4
	root.add_child(light)

	return {"root": root, "light": light}


static func create_farm_garden_reserve() -> Dictionary:
	## Interactive 6-plot Sunny Farm Garden right beside Lilian's Mill with live 3D growth states:
	## locked / empty dry soil / wet watered soil / sprouts / mature sweet berries & jade melons!
	var root := Node3D.new()
	var timber_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#785234"), Vector2(1.2, 1.2), 0.10)
	var locked_soil_mat := make_cel_mat(Color("#8c7a5f"), 0.08)
	var locked_furrow_mat := make_cel_mat(Color("#75634a"), 0.08)
	var dry_soil_mat := make_cel_mat(Color("#6e4c31"), 0.12)
	var dry_furrow_mat := make_cel_mat(Color("#543823"), 0.10)
	var wet_soil_mat := make_cel_mat(Color("#3a2314"), 0.24, 0.42)
	var wet_furrow_mat := make_cel_mat(Color("#29170c"), 0.22, 0.40)

	var mound_mat := make_cel_mat(Color("#4c301c"), 0.12)
	var water_bead_mat := StandardMaterial3D.new()
	water_bead_mat.albedo_color = Color("#74dcff")
	water_bead_mat.emission_enabled = true
	water_bead_mat.emission = Color("#48c6f0")
	water_bead_mat.emission_energy_multiplier = 0.75
	water_bead_mat.roughness = 0.15

	var weed_mat := make_cel_mat(Color("#9da465"), 0.14)
	var stake_mat := make_cel_mat(Color("#69492c"), 0.10)
	var sprout_mat := make_cel_mat(Color("#73d14d"), 0.24)
	var melon_sprout_mat := make_cel_mat(Color("#49ba78"), 0.26)
	var berry_bush_mat := make_cel_mat(Color("#3b8a44"), 0.22)
	var berry_fruit_mat := make_cel_mat(Color("#e83d55"), 0.34, 0.35)
	var berry_blossom_mat := make_cel_mat(Color("#fff9eb"), 0.25)
	var melon_vine_mat := make_cel_mat(Color("#2f7d4d"), 0.22)
	var melon_fruit_mat := StandardMaterial3D.new()
	melon_fruit_mat.albedo_color = Color("#4ee397")
	melon_fruit_mat.emission_enabled = true
	melon_fruit_mat.emission = Color("#34c97d")
	melon_fruit_mat.emission_energy_multiplier = 0.48
	melon_fruit_mat.roughness = 0.30
	var melon_stripe_mat := make_cel_mat(Color("#dff799"), 0.32, 0.35)
	var iron_mat := make_cel_mat(Color("#434b57"), 0.25, 0.35)

	var plots: Array[Dictionary] = []
	var plot_states: Array[String] = []

	# 2x3 raised wooden planter soil beds (6 plots matching system_farming_6plots!)
	for row in 2:
		for col_i in 3:
			var px := (float(col_i) - 1.0) * 1.95
			var pz := (float(row) - 0.5) * 1.65
			var plot_node := Node3D.new()
			plot_node.name = "FarmPlot_%d" % (row * 3 + col_i + 1)
			plot_node.position = Vector3(px, 0.0, pz)
			root.add_child(plot_node)

			var border := BoxMesh.new(); border.size = Vector3(1.64, 0.34, 1.30)
			add_mesh(plot_node, border, timber_mat, Vector3(0.0, 0.17, 0.0))

			var soil_m := BoxMesh.new(); soil_m.size = Vector3(1.44, 0.28, 1.10)
			var soil_mi := add_mesh(plot_node, soil_m, dry_soil_mat, Vector3(0.0, 0.22, 0.0))

			var furrow_mis: Array[MeshInstance3D] = []
			for f_i in [-0.30, 0.0, 0.30]:
				var fur := BoxMesh.new(); fur.size = Vector3(1.28, 0.06, 0.13)
				furrow_mis.append(add_mesh(plot_node, fur, dry_furrow_mat, Vector3(0.0, 0.37, f_i), Vector3.ZERO, Vector3.ONE, false))

			# 1. Locked visual (crossed wooden markers + dry grass tufts)
			var locked_group := Node3D.new()
			locked_group.name = "LockedVisual"
			var stake := BoxMesh.new(); stake.size = Vector3(0.72, 0.06, 0.08)
			add_mesh(locked_group, stake, stake_mat, Vector3(0.0, 0.42, 0.0), Vector3(0, 26, 0), Vector3.ONE, false)
			add_mesh(locked_group, stake, stake_mat, Vector3(0.0, 0.42, 0.0), Vector3(0, -26, 0), Vector3.ONE, false)
			var weed_m := CylinderMesh.new(); weed_m.top_radius = 0.02; weed_m.bottom_radius = 0.11; weed_m.height = 0.22; weed_m.radial_segments = 5
			for wp in [Vector3(-0.42, 0.46, -0.26), Vector3(0.40, 0.45, 0.24)]:
				add_mesh(locked_group, weed_m, weed_mat, wp, Vector3(8, 0, -6), Vector3.ONE, false)
			plot_node.add_child(locked_group)

			# 2. Seeded mound visual (dry mounds + wet water beads toggled when watered)
			var seeded_group := Node3D.new()
			seeded_group.name = "SeededVisual"
			var mound_m := SphereMesh.new(); mound_m.radius = 0.11; mound_m.height = 0.14; mound_m.radial_segments = 6; mound_m.rings = 3
			var seed_offsets := [
				Vector3(-0.38, 0.38, -0.26), Vector3(0.0, 0.38, -0.26), Vector3(0.38, 0.38, -0.26),
				Vector3(-0.38, 0.38, 0.26), Vector3(0.0, 0.38, 0.26), Vector3(0.38, 0.38, 0.26)
			]
			for sp in seed_offsets:
				add_mesh(seeded_group, mound_m, mound_mat, sp, Vector3.ZERO, Vector3(1.2, 0.55, 1.0), false)
			var water_beads := Node3D.new()
			water_beads.name = "WaterBeads"
			var bead_m := SphereMesh.new(); bead_m.radius = 0.055; bead_m.height = 0.08; bead_m.radial_segments = 6; bead_m.rings = 3
			for wp in [Vector3(-0.24, 0.41, 0.0), Vector3(0.24, 0.41, 0.0), Vector3(0.0, 0.42, -0.14), Vector3(0.0, 0.42, 0.16)]:
				add_mesh(water_beads, bead_m, water_bead_mat, wp, Vector3.ZERO, Vector3(1.1, 0.65, 1.1), false)
			seeded_group.add_child(water_beads)
			plot_node.add_child(seeded_group)

			# 3a. Sweet Berry Sprout Visual
			var sprout_berry := Node3D.new()
			sprout_berry.name = "SproutBerryVisual"
			var stem_m := CylinderMesh.new(); stem_m.top_radius = 0.02; stem_m.bottom_radius = 0.03; stem_m.height = 0.22; stem_m.radial_segments = 5
			var leaf_m := SphereMesh.new(); leaf_m.radius = 0.11; leaf_m.height = 0.14; leaf_m.radial_segments = 6; leaf_m.rings = 4
			for sp in seed_offsets:
				var base_p := Vector3(sp.x, 0.46, sp.z)
				add_mesh(sprout_berry, stem_m, sprout_mat, base_p, Vector3.ZERO, Vector3.ONE, false)
				add_mesh(sprout_berry, leaf_m, sprout_mat, base_p + Vector3(-0.08, 0.08, 0.0), Vector3(0, 0, 28), Vector3(1.1, 0.45, 0.8), false)
				add_mesh(sprout_berry, leaf_m, sprout_mat, base_p + Vector3(0.08, 0.09, 0.02), Vector3(0, 0, -28), Vector3(1.1, 0.45, 0.8), false)
			plot_node.add_child(sprout_berry)

			# 3b. Jade Melon Sprout Visual
			var sprout_melon := Node3D.new()
			sprout_melon.name = "SproutMelonVisual"
			var broad_leaf := SphereMesh.new(); broad_leaf.radius = 0.15; broad_leaf.height = 0.16; broad_leaf.radial_segments = 7; broad_leaf.rings = 4
			for sp in [Vector3(-0.36, 0.45, -0.18), Vector3(0.36, 0.45, -0.16), Vector3(0.0, 0.46, 0.22)]:
				add_mesh(sprout_melon, stem_m, melon_sprout_mat, sp, Vector3(0, 0, 12), Vector3(1.2, 1.0, 1.2), false)
				add_mesh(sprout_melon, broad_leaf, melon_sprout_mat, sp + Vector3(-0.11, 0.09, 0.04), Vector3(14, 0, 22), Vector3(1.2, 0.35, 1.0), false)
				add_mesh(sprout_melon, broad_leaf, melon_sprout_mat, sp + Vector3(0.11, 0.10, -0.04), Vector3(-12, 0, -22), Vector3(1.2, 0.35, 1.0), false)
			plot_node.add_child(sprout_melon)

			# 4a. Mature Sweet Berry Bush Visual (lush green clusters + bright crimson berries + white blossoms!)
			var mature_berry := Node3D.new()
			mature_berry.name = "MatureBerryVisual"
			var bush_m := SphereMesh.new(); bush_m.radius = 0.26; bush_m.height = 0.42; bush_m.radial_segments = 8; bush_m.rings = 5
			var berry_m := SphereMesh.new(); berry_m.radius = 0.075; berry_m.height = 0.14; berry_m.radial_segments = 6; berry_m.rings = 4
			var blossom_m := SphereMesh.new(); blossom_m.radius = 0.055; blossom_m.height = 0.06; blossom_m.radial_segments = 5; blossom_m.rings = 3
			var bush_centers := [Vector3(-0.40, 0.56, -0.20), Vector3(0.02, 0.60, 0.02), Vector3(0.42, 0.56, -0.18), Vector3(-0.22, 0.55, 0.26), Vector3(0.30, 0.55, 0.25)]
			for bc in bush_centers:
				add_mesh(mature_berry, bush_m, berry_bush_mat, bc, Vector3.ZERO, Vector3(1.15, 0.92, 1.08), true)
				add_mesh(mature_berry, berry_m, berry_fruit_mat, bc + Vector3(-0.15, 0.07, 0.16), Vector3.ZERO, Vector3.ONE, false)
				add_mesh(mature_berry, berry_m, berry_fruit_mat, bc + Vector3(0.15, 0.10, 0.12), Vector3.ZERO, Vector3.ONE, false)
				add_mesh(mature_berry, berry_m, berry_fruit_mat, bc + Vector3(0.02, 0.19, -0.08), Vector3.ZERO, Vector3.ONE, false)
				add_mesh(mature_berry, blossom_m, berry_blossom_mat, bc + Vector3(-0.08, 0.21, 0.05), Vector3.ZERO, Vector3.ONE, false)
			plot_node.add_child(mature_berry)

			# 4b. Mature Jade Melon Visual (sprawling vines + 3 glowing emerald-jade ribbed melons!)
			var mature_melon := Node3D.new()
			mature_melon.name = "MatureMelonVisual"
			var vine_leaf_m := SphereMesh.new(); vine_leaf_m.radius = 0.23; vine_leaf_m.height = 0.16; vine_leaf_m.radial_segments = 7; vine_leaf_m.rings = 4
			var melon_m := SphereMesh.new(); melon_m.radius = 0.23; melon_m.height = 0.42; melon_m.radial_segments = 10; melon_m.rings = 6
			var rib_m := TorusMesh.new(); rib_m.inner_radius = 0.19; rib_m.outer_radius = 0.245; rib_m.rings = 12; rib_m.ring_segments = 5
			for vp in [Vector3(-0.46, 0.44, -0.22), Vector3(0.45, 0.44, -0.24), Vector3(-0.36, 0.45, 0.28), Vector3(0.40, 0.45, 0.26), Vector3(0.0, 0.46, -0.30)]:
				add_mesh(mature_melon, vine_leaf_m, melon_vine_mat, vp, Vector3(8, 0, 10), Vector3(1.25, 0.42, 1.15), false)
			for mp in [
				[Vector3(-0.32, 0.56, -0.06), Vector3(12, 18, 8), 0.96],
				[Vector3(0.28, 0.58, 0.12), Vector3(-10, -24, 6), 1.05],
				[Vector3(0.06, 0.53, -0.26), Vector3(8, 42, -10), 0.84]
			]:
				var mpos: Vector3 = mp[0]
				var mrot: Vector3 = mp[1]
				var mscl := float(mp[2])
				add_mesh(mature_melon, melon_m, melon_fruit_mat, mpos, mrot, Vector3(1.12, 0.94, 1.02) * mscl, true)
				add_mesh(mature_melon, rib_m, melon_stripe_mat, mpos, mrot + Vector3(90, 0, 0), Vector3(0.95, 0.95, 0.95) * mscl, false)
				add_mesh(mature_melon, stem_m, melon_vine_mat, mpos + Vector3(0.0, 0.20 * mscl, 0.0), Vector3(15, 0, -18), Vector3(1.3, 0.8, 1.3), false)
			plot_node.add_child(mature_melon)

			plots.append({
				"root": plot_node,
				"soil_mi": soil_mi,
				"furrow_mis": furrow_mis,
				"locked": locked_group,
				"seeded": seeded_group,
				"water_beads": water_beads,
				"sprout_berry": sprout_berry,
				"sprout_melon": sprout_melon,
				"mature_berry": mature_berry,
				"mature_melon": mature_melon
			})
			plot_states.append("locked")

	# Low rustic timber fence along back & sides (open on plaza-facing east edge!)
	var post_m := CylinderMesh.new(); post_m.top_radius = 0.07; post_m.bottom_radius = 0.08; post_m.height = 0.78; post_m.radial_segments = 6
	var rail_x := BoxMesh.new(); rail_x.size = Vector3(6.4, 0.08, 0.07)
	var rail_z := BoxMesh.new(); rail_z.size = Vector3(0.07, 0.08, 3.8)
	for fx in [-3.15, -1.05, 1.05, 3.15]:
		add_mesh(root, post_m, timber_mat, Vector3(fx, 0.39, 1.95))
	add_mesh(root, rail_x, timber_mat, Vector3(0.0, 0.56, 1.95))
	add_mesh(root, rail_x, timber_mat, Vector3(0.0, 0.30, 1.95))
	for fz in [-1.85, 0.0, 1.95]:
		add_mesh(root, post_m, timber_mat, Vector3(-3.15, 0.39, fz))
	add_mesh(root, rail_z, timber_mat, Vector3(-3.15, 0.56, 0.05))
	add_mesh(root, rail_z, timber_mat, Vector3(-3.15, 0.30, 0.05))

	# Rainwater watering barrel beside the garden
	_add_oak_barrel(root, Vector3(3.45, 0.0, 1.45), timber_mat, iron_mat)

	# Keep NPCs from walking straight through the raised planter boxes (player can jump over!)
	var nav_block := StaticBody3D.new()
	nav_block.collision_layer = 1 << 4 # Layer 5 (jumpable by player, obstacle for NPC navmesh)
	nav_block.collision_mask = 0
	nav_block.set_meta("surface", "wood")
	nav_block.add_to_group("town_nav_source")
	var col := CollisionShape3D.new()
	var bsh := BoxShape3D.new(); bsh.size = Vector3(6.5, 0.8, 3.9)
	col.shape = bsh
	col.position = Vector3(0.0, 0.4, 0.1)
	nav_block.add_child(col)
	root.add_child(nav_block)

	return {
		"root": root,
		"plots": plots,
		"plot_states": plot_states,
		"materials": {
			"locked_soil": locked_soil_mat,
			"locked_furrow": locked_furrow_mat,
			"dry_soil": dry_soil_mat,
			"dry_furrow": dry_furrow_mat,
			"wet_soil": wet_soil_mat,
			"wet_furrow": wet_furrow_mat
		}
	}


static func update_farm_garden_visuals(farm_rig: Dictionary, farm_plots: Array, unlocked_count: int) -> void:
	if farm_rig.is_empty():
		return
	var plots_vis: Array = farm_rig.get("plots", [])
	var mats: Dictionary = farm_rig.get("materials", {})
	var states: Array = farm_rig.get("plot_states", [])
	while states.size() < plots_vis.size():
		states.append("locked")

	for idx in plots_vis.size():
		var pv: Dictionary = plots_vis[idx]
		var unlocked := idx < unlocked_count
		var data: Dictionary = farm_plots[idx] if idx < farm_plots.size() else {}
		var sid := String(data.get("seed_id", ""))
		var days_grown := int(data.get("days_grown", 0))
		var watered := bool(data.get("watered_today", false))
		var ready := bool(data.get("ready", false))

		var soil_mi: MeshInstance3D = pv["soil_mi"]
		var furrow_mis: Array = pv["furrow_mis"]
		(pv["locked"] as Node3D).visible = false
		(pv["seeded"] as Node3D).visible = false
		(pv["water_beads"] as Node3D).visible = false
		(pv["sprout_berry"] as Node3D).visible = false
		(pv["sprout_melon"] as Node3D).visible = false
		(pv["mature_berry"] as Node3D).visible = false
		(pv["mature_melon"] as Node3D).visible = false

		var soil_mat: Material = mats["dry_soil"]
		var fur_mat: Material = mats["dry_furrow"]
		var st_label := "empty"

		if not unlocked:
			soil_mat = mats["locked_soil"]
			fur_mat = mats["locked_furrow"]
			(pv["locked"] as Node3D).visible = true
			st_label = "locked"
		elif sid == "":
			soil_mat = mats["dry_soil"]
			fur_mat = mats["dry_furrow"]
			st_label = "empty"
		elif ready:
			soil_mat = mats["wet_soil"] if watered else mats["dry_soil"]
			fur_mat = mats["wet_furrow"] if watered else mats["dry_furrow"]
			if sid == "jade_melon_seed":
				(pv["mature_melon"] as Node3D).visible = true
				st_label = "mature_melon"
			else:
				(pv["mature_berry"] as Node3D).visible = true
				st_label = "mature_berry"
		else:
			if watered:
				soil_mat = mats["wet_soil"]
				fur_mat = mats["wet_furrow"]
			if days_grown >= 1:
				if sid == "jade_melon_seed":
					(pv["sprout_melon"] as Node3D).visible = true
					st_label = "sprout_melon"
				else:
					(pv["sprout_berry"] as Node3D).visible = true
					st_label = "sprout_berry"
			else:
				(pv["seeded"] as Node3D).visible = true
				(pv["water_beads"] as Node3D).visible = watered
				st_label = "wet_soil" if watered else "seeded_dry"

		soil_mi.material_override = soil_mat
		for fmi in furrow_mis:
			(fmi as MeshInstance3D).material_override = fur_mat
		states[idx] = st_label
	farm_rig["plot_states"] = states


static func create_plaza_bench() -> Node3D:
	var root := Node3D.new()
	var timber_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#7b5333"), Vector2(1.2, 1.0), 0.10)
	var dark_wood := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#4e331f"), Vector2(1.0, 1.0), 0.08)
	_add_wood_bench(root, Vector3.ZERO, 0.0, timber_mat, dark_wood)
	var body := StaticBody3D.new()
	body.collision_layer = 1 << 3
	body.collision_mask = 0
	body.set_meta("surface", "wood")
	body.add_to_group("town_nav_source")
	var col := CollisionShape3D.new()
	var bsh := BoxShape3D.new(); bsh.size = Vector3(1.70, 0.75, 0.56)
	col.shape = bsh
	col.position = Vector3(0.0, 0.38, 0.0)
	body.add_child(col)
	root.add_child(body)
	return root


static func create_arch_bridge(bridge: Dictionary) -> Node3D:
	## Wood-stone arch bridge driven 100% by WorldMath.sample_bridge_arch_y() (Single Source of Truth!)
	## Root sits at Vector3(center.x, 0.0, center.y) rotated by yaw_deg so local Y == world Y!
	var root := Node3D.new()
	var c: Vector2 = bridge["center"]
	root.position = Vector3(c.x, 0.0, c.y)
	root.rotation_degrees.y = float(bridge["yaw_deg"])

	var length := float(bridge["length"])
	var width := float(bridge["width"])
	var half_l := length * 0.5
	var half_w := width * 0.5

	var stone_mat := make_arch_mat(PainterlyTextures.get_stone_masonry_texture(), Color("#aba89e"), Vector2(2.0, 1.2), 0.12)
	var plank_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#9c6e44"), Vector2(1.8, 1.0), 0.12)
	var beam_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#5c3d24"), Vector2(1.4, 1.0), 0.10)
	var iron_mat := make_cel_mat(Color("#39404a"), 0.25, 0.40)

	# 1. Visual Arched Timber Planks (top face flush with WorldMath.sample_bridge_arch_y!)
	var plank_count := 18
	var plank_len := (length / float(plank_count)) * 0.92
	var plank_thick := 0.11
	var plank_mesh := BoxMesh.new()
	plank_mesh.size = Vector3(width + 0.12, plank_thick, plank_len)
	for i in plank_count:
		var t := (float(i) + 0.5) / float(plank_count)
		var lz := lerpf(-half_l, half_l, t)
		var y_top := WorldMath.sample_bridge_arch_y(bridge, lz)
		var y_prev := WorldMath.sample_bridge_arch_y(bridge, lz - 0.18)
		var y_next := WorldMath.sample_bridge_arch_y(bridge, lz + 0.18)
		var slope_x := rad_to_deg(atan2(y_prev - y_next, 0.36))
		add_mesh(root, plank_mesh, plank_mat, Vector3(0.0, y_top - plank_thick * 0.5, lz), Vector3(slope_x, 0.0, 0.0))

	# 2. Curved Stone Arch Side Ribs + Bank Stone Abutments anchoring cleanly into the riverbed
	var segs := 10
	for sx: float in [-half_w - 0.10, half_w + 0.10]:
		for i in segs:
			var z0 := lerpf(-half_l, half_l, float(i) / float(segs))
			var z1 := lerpf(-half_l, half_l, float(i + 1) / float(segs))
			var zm := (z0 + z1) * 0.5
			var y0 := WorldMath.sample_bridge_arch_y(bridge, z0)
			var y1 := WorldMath.sample_bridge_arch_y(bridge, z1)
			var ym := (y0 + y1) * 0.5
			var seg_len := Vector2(z1 - z0, y1 - y0).length()
			var pitch := rad_to_deg(atan2(y0 - y1, z1 - z0))
			var curb := BoxMesh.new(); curb.size = Vector3(0.24, 0.28, seg_len + 0.05)
			add_mesh(root, curb, stone_mat, Vector3(sx, ym - 0.06, zm), Vector3(pitch, 0.0, 0.0))
			# Top wooden handrail following exact same arch curve!
			var rail := BoxMesh.new(); rail.size = Vector3(0.11, 0.10, seg_len + 0.04)
			add_mesh(root, rail, beam_mat, Vector3(sx, ym + 0.86, zm), Vector3(pitch, 0.0, 0.0))
			var mid_rail := BoxMesh.new(); mid_rail.size = Vector3(0.08, 0.07, seg_len + 0.04)
			add_mesh(root, mid_rail, beam_mat, Vector3(sx, ym + 0.48, zm), Vector3(pitch, 0.0, 0.0))

		# 5 Stone/Timber Railing Posts + End Stone Bollards anchored into banks
		for p_idx in 5:
			var lz := lerpf(-half_l, half_l, float(p_idx) / 4.0)
			var py := WorldMath.sample_bridge_arch_y(bridge, lz)
			if p_idx == 0 or p_idx == 4:
				var bollard := BoxMesh.new(); bollard.size = Vector3(0.46, 1.55, 0.46)
				add_mesh(root, bollard, stone_mat, Vector3(sx, py + 0.16, lz))
				var cap := BoxMesh.new(); cap.size = Vector3(0.54, 0.14, 0.54)
				add_mesh(root, cap, stone_mat, Vector3(sx, py + 0.98, lz))
			else:
				var post := BoxMesh.new(); post.size = Vector3(0.14, 0.96, 0.14)
				add_mesh(root, post, beam_mat, Vector3(sx, py + 0.44, lz))
				var band := BoxMesh.new(); band.size = Vector3(0.16, 0.06, 0.16)
				add_mesh(root, band, iron_mat, Vector3(sx, py + 0.84, lz), Vector3.ZERO, Vector3.ONE, false)

	# Heavy stone bridge abutments anchoring both ends into the sloping banks
	for ez: float in [-half_l + 0.45, half_l - 0.45]:
		var abut := BoxMesh.new(); abut.size = Vector3(width + 0.65, 1.30, 1.05)
		add_mesh(root, abut, stone_mat, Vector3(0.0, float(bridge["base_y"]) - 0.68, ez))

	# 3. Exact Curved Walkable Deck Collision Mesh (Layer 1 + "town_nav_source" for NavigationRegion3D!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nav_segs := 16
	var nav_half_l := half_l + 0.45 # Overlap gently with ground at both mouths for seamless navmesh stitching!
	var nav_half_w := half_w - 0.05
	for i in nav_segs:
		var z0 := lerpf(-nav_half_l, nav_half_l, float(i) / float(nav_segs))
		var z1 := lerpf(-nav_half_l, nav_half_l, float(i + 1) / float(nav_segs))
		var y0 := WorldMath.sample_bridge_arch_y(bridge, z0)
		var y1 := WorldMath.sample_bridge_arch_y(bridge, z1)
		var p00 := Vector3(-nav_half_w, y0, z0)
		var p10 := Vector3(nav_half_w, y0, z0)
		var p11 := Vector3(nav_half_w, y1, z1)
		var p01 := Vector3(-nav_half_w, y1, z1)
		# CW winding viewed from +Y matches WorldBuilder terrain mesh (+Y outward normal!)
		st.set_normal(Vector3.UP); st.add_vertex(p00)
		st.set_normal(Vector3.UP); st.add_vertex(p10)
		st.set_normal(Vector3.UP); st.add_vertex(p11)
		st.set_normal(Vector3.UP); st.add_vertex(p00)
		st.set_normal(Vector3.UP); st.add_vertex(p11)
		st.set_normal(Vector3.UP); st.add_vertex(p01)
	var deck_mesh := st.commit()
	var walk_body := StaticBody3D.new()
	walk_body.name = "BridgeWalkDeck"
	walk_body.collision_layer = 1
	walk_body.collision_mask = 0
	walk_body.set_meta("surface", "wood")
	walk_body.add_to_group("town_nav_source")
	var walk_col := CollisionShape3D.new()
	walk_col.shape = deck_mesh.create_trimesh_shape()
	walk_body.add_child(walk_col)
	root.add_child(walk_body)

	# 4. Side Railing Solid Barriers + Creek-Bank Wing Walls (Layer 4 + "town_nav_source")
	# Keeps Hero & NPCs safely inside deck even under diagonal W+D movement and jump arcs!
	var rail_body := StaticBody3D.new()
	rail_body.name = "BridgeRailings"
	rail_body.collision_layer = 1 << 3
	rail_body.collision_mask = 0
	rail_body.set_meta("surface", "wood")
	rail_body.add_to_group("town_nav_source")
	for sx_sign: float in [-1.0, 1.0]:
		var sx := sx_sign * (half_w + 0.16)
		var rcol := CollisionShape3D.new()
		var rbox := BoxShape3D.new()
		rbox.size = Vector3(0.40, 3.0, length + 0.80)
		rcol.shape = rbox
		rcol.position = Vector3(sx, float(bridge["base_y"]) + 1.20, 0.0)
		rail_body.add_child(rcol)

		# Exterior wing-wall sealing the diagonal gap between bridge railing and creek bank barrier
		var wcol := CollisionShape3D.new()
		var wbox := BoxShape3D.new()
		wbox.size = Vector3(1.50, 3.0, 5.2)
		wcol.shape = wbox
		wcol.position = Vector3(sx_sign * (half_w + 0.98), float(bridge["base_y"]) + 0.90, 0.0)
		rail_body.add_child(wcol)
	root.add_child(rail_body)

	return root


static func create_wellside_berry_bush() -> Node3D:
	## Charming berry shrub + woven basket beside the Central Mossy Well so players can
	## directly gather 2 sweet berries for adopting the Wind-Bell Fox right in town!
	var root := Node3D.new()
	root.add_child(make_drop_shadow(0.95, 0.80))

	var leaf_mat := make_foliage_mat(Color("#9fd156"), Color("#4f9147"), Color("#325a37"), false)
	var berry_mat := make_cel_mat(Color("#f03e56"), 0.36, 0.25)
	var flower_mat := make_cel_mat(Color("#fff6de"), 0.25)
	var basket_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#b8864c"), Vector2(1.4, 1.0), 0.12)

	add_mesh(root, get_bush_leaf_mesh(), leaf_mat, Vector3(-0.10, 0.42, -0.05), Vector3(0, 22, 0), Vector3(1.08, 0.84, 1.05))
	for k in 7:
		var fa := float(k) * TAU / 7.0
		var dot := SphereMesh.new()
		dot.radius = 0.095; dot.height = 0.17; dot.radial_segments = 7; dot.rings = 4
		add_mesh(root, dot, berry_mat, Vector3(-0.10 + cos(fa) * 0.46, 0.50 + (k % 2) * 0.16, -0.05 + sin(fa) * 0.44), Vector3.ZERO, Vector3.ONE, false)
	for f_i in 3:
		var fa := float(f_i) * TAU / 3.0 + 0.55
		var bl := SphereMesh.new()
		bl.radius = 0.065; bl.height = 0.08; bl.radial_segments = 6; bl.rings = 3
		add_mesh(root, bl, flower_mat, Vector3(-0.10 + cos(fa) * 0.34, 0.72, -0.05 + sin(fa) * 0.34), Vector3.ZERO, Vector3.ONE, false)

	# Small woven basket at the foot holding 2 bright sweet berries
	var bsk := CylinderMesh.new()
	bsk.top_radius = 0.26; bsk.bottom_radius = 0.20; bsk.height = 0.24; bsk.radial_segments = 10
	add_mesh(root, bsk, basket_mat, Vector3(0.56, 0.12, 0.30))
	var b_dot := SphereMesh.new()
	b_dot.radius = 0.085; b_dot.height = 0.15; b_dot.radial_segments = 7; b_dot.rings = 4
	add_mesh(root, b_dot, berry_mat, Vector3(0.50, 0.26, 0.26), Vector3.ZERO, Vector3.ONE, false)
	add_mesh(root, b_dot, berry_mat, Vector3(0.62, 0.25, 0.34), Vector3.ZERO, Vector3.ONE, false)

	return root


static func create_umbrella_tea_table(stripe_col: Color = Color("#c85242")) -> Node3D:
	## Pelican-Town Inn outdoor cafe tea table with striped sun umbrella, teapot, cups & 2 chairs!
	var root := Node3D.new()
	var timber_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#8c5e38"), Vector2(1.2, 1.2), 0.12)
	var dark_wood := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#593a22"), Vector2(1.0, 1.0), 0.10)
	var cloth_a := make_cel_mat(stripe_col, 0.20)
	var cloth_b := make_cel_mat(Color("#f7efd8"), 0.18)
	var tea_mat := make_cel_mat(Color("#e8f0f2"), 0.32, 0.15)
	var leaf_mat := make_cel_mat(Color("#69b856"), 0.22)

	root.add_child(make_drop_shadow(1.85, 1.65))
	# Round cafe table + pedestal
	var top := CylinderMesh.new(); top.top_radius = 0.72; top.bottom_radius = 0.72; top.height = 0.09; top.radial_segments = 12
	add_mesh(root, top, timber_mat, Vector3(0, 0.76, 0))
	var leg := CylinderMesh.new(); leg.top_radius = 0.10; leg.bottom_radius = 0.26; leg.height = 0.74; leg.radial_segments = 10
	add_mesh(root, leg, dark_wood, Vector3(0, 0.37, 0))

	# Teapot & 2 teacups on the table
	var pot := SphereMesh.new(); pot.radius = 0.12; pot.height = 0.20; pot.radial_segments = 8; pot.rings = 5
	add_mesh(root, pot, tea_mat, Vector3(0.24, 0.89, 0.14), Vector3.ZERO, Vector3.ONE, false)
	var cup := CylinderMesh.new(); cup.top_radius = 0.065; cup.bottom_radius = 0.05; cup.height = 0.09; cup.radial_segments = 8
	add_mesh(root, cup, tea_mat, Vector3(-0.28, 0.85, 0.18), Vector3.ZERO, Vector3.ONE, false)
	add_mesh(root, cup, leaf_mat, Vector3(0.18, 0.85, -0.26), Vector3.ZERO, Vector3.ONE, false)

	# Tall wooden sun-umbrella pole + 8 alternating pastel-striped fabric panels
	var pole := CylinderMesh.new(); pole.top_radius = 0.045; pole.bottom_radius = 0.055; pole.height = 2.65; pole.radial_segments = 8
	add_mesh(root, pole, dark_wood, Vector3(0, 1.38, 0))
	var finial := SphereMesh.new(); finial.radius = 0.09; finial.height = 0.16
	add_mesh(root, finial, dark_wood, Vector3(0, 2.74, 0), Vector3.ZERO, Vector3.ONE, false)

	var panel_m := PrismMesh.new(); panel_m.size = Vector3(1.18, 0.06, 1.48)
	for si in 8:
		var ang := float(si) * TAU / 8.0
		var piv := Node3D.new()
		piv.position = Vector3(0.0, 2.62, 0.0)
		piv.rotation.y = ang
		add_mesh(piv, panel_m, cloth_a if si % 2 == 0 else cloth_b, Vector3(0.0, -0.18, 0.72), Vector3(16.0, 0.0, 0.0))
		root.add_child(piv)

	# 2 Cozy wooden chairs with backrests flanking the table
	for side_dir: float in [-1.0, 1.0]:
		var ch := Node3D.new()
		ch.position = Vector3(side_dir * 1.08, 0.0, 0.0)
		ch.rotation_degrees.y = -side_dir * 90.0
		var seat := BoxMesh.new(); seat.size = Vector3(0.50, 0.08, 0.48)
		add_mesh(ch, seat, timber_mat, Vector3(0, 0.44, 0))
		var back := BoxMesh.new(); back.size = Vector3(0.50, 0.50, 0.08)
		add_mesh(ch, back, dark_wood, Vector3(0, 0.72, -0.20))
		var cleg := BoxMesh.new(); cleg.size = Vector3(0.08, 0.44, 0.08)
		for cx in [-0.18, 0.18]:
			for cz in [-0.18, 0.18]:
				add_mesh(ch, cleg, dark_wood, Vector3(cx, 0.22, cz))
		root.add_child(ch)

	# Solid obstacle collider for Player & TownNavRegion
	var body := StaticBody3D.new()
	body.collision_layer = 1 << 3
	body.collision_mask = 0
	body.set_meta("surface", "wood")
	body.add_to_group("town_nav_source")
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new(); cyl.radius = 1.25; cyl.height = 2.6
	col.shape = cyl; col.position.y = 1.3
	body.add_child(col)
	root.add_child(body)
	return root


static func create_flowerbed_planter(length: float = 2.6, width: float = 1.0, use_stone: bool = true) -> Node3D:
	## Low Pelican-Town blooming flowerbed planter (stone or timber curb + lush soil & colorful blossoms!)
	var root := Node3D.new()
	var curb_mat := make_arch_mat(PainterlyTextures.get_stone_masonry_texture(), Color("#b4b2a8"), Vector2(2.0, 0.6), 0.10) if use_stone \
		else make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#785234"), Vector2(1.5, 0.6), 0.10)
	var soil_mat := make_cel_mat(Color("#5e422b"), 0.10)
	var leaf_mat := make_cel_mat(Color("#549648"), 0.18)
	var bloom_cols := [Color("#f7df5e"), Color("#f2766b"), Color("#82c8f5"), Color("#d69af2"), Color("#fff7db")]

	var curb := BoxMesh.new(); curb.size = Vector3(length, 0.34, width)
	add_mesh(root, curb, curb_mat, Vector3(0, 0.17, 0))
	var soil := BoxMesh.new(); soil.size = Vector3(length - 0.24, 0.28, width - 0.24)
	add_mesh(root, soil, soil_mat, Vector3(0, 0.22, 0))

	var tuft := SphereMesh.new(); tuft.radius = 0.20; tuft.height = 0.28; tuft.radial_segments = 7; tuft.rings = 4
	var fl := SphereMesh.new(); fl.radius = 0.095; fl.height = 0.14; fl.radial_segments = 6; fl.rings = 3
	var count := maxi(3, int(round(length * 2.1)))
	for i in count:
		var fx := lerpf(-length * 0.38, length * 0.38, float(i) / float(maxi(1, count - 1)))
		var fz := (0.14 if i % 2 == 0 else -0.14) * minf(1.0, width)
		add_mesh(root, tuft, leaf_mat, Vector3(fx, 0.38, fz), Vector3.ZERO, Vector3(1.1, 0.82, 1.1), false)
		var bmat := make_cel_mat(bloom_cols[i % bloom_cols.size()], 0.24)
		add_mesh(root, fl, bmat, Vector3(fx + 0.08, 0.50, fz + 0.06), Vector3.ZERO, Vector3.ONE, false)
		var bmat2 := make_cel_mat(bloom_cols[(i + 2) % bloom_cols.size()], 0.24)
		add_mesh(root, fl, bmat2, Vector3(fx - 0.09, 0.48, fz - 0.07), Vector3.ZERO, Vector3.ONE, false)

	var body := StaticBody3D.new()
	body.collision_layer = 1 << 4 # Jumpable by player, solid obstacle for NPC navmesh
	body.collision_mask = 0
	body.set_meta("surface", "stone" if use_stone else "wood")
	body.add_to_group("town_nav_source")
	var col := CollisionShape3D.new()
	var bsh := BoxShape3D.new(); bsh.size = Vector3(length + 0.08, 0.60, width + 0.08)
	col.shape = bsh; col.position.y = 0.30
	body.add_child(col)
	root.add_child(body)
	return root


static func create_well_flowerbed_ring(radius: float = 3.2) -> Node3D:
	## 4 curved corner flowerbed planters framing the Central Mossy Stone Well (wide N/S/E/W walkways!)
	var root := Node3D.new()
	for idx in 4:
		var ang_deg := 45.0 + float(idx) * 90.0
		var rad := deg_to_rad(ang_deg)
		var planter := create_flowerbed_planter(2.15, 0.78, true)
		planter.position = Vector3(cos(rad) * radius, 0.0, sin(rad) * radius)
		planter.rotation_degrees.y = -ang_deg + 90.0
		root.add_child(planter)
	return root


static func create_rustic_fence_segment(length: float = 4.2, add_collider: bool = true) -> Node3D:
	## Split-rail pastoral wooden fence segment for farms, cottage yards & lane bends
	var root := Node3D.new()
	var timber_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#7d5636"), Vector2(1.4, 1.0), 0.10)
	var post_m := CylinderMesh.new(); post_m.top_radius = 0.075; post_m.bottom_radius = 0.088; post_m.height = 0.86; post_m.radial_segments = 6
	var posts := maxi(2, int(round(length / 1.9)) + 1)
	for i in posts:
		var px := lerpf(-length * 0.5, length * 0.5, float(i) / float(posts - 1))
		add_mesh(root, post_m, timber_mat, Vector3(px, 0.43, 0.0))
	var rail := BoxMesh.new(); rail.size = Vector3(length + 0.06, 0.085, 0.075)
	add_mesh(root, rail, timber_mat, Vector3(0.0, 0.64, 0.0))
	add_mesh(root, rail, timber_mat, Vector3(0.0, 0.34, 0.0))

	if add_collider:
		var body := StaticBody3D.new()
		body.collision_layer = 1 << 4 # Jumpable low fence for Hero, clean barrier for NPCs!
		body.collision_mask = 0
		body.set_meta("surface", "wood")
		body.add_to_group("town_nav_source")
		var col := CollisionShape3D.new()
		var bsh := BoxShape3D.new(); bsh.size = Vector3(length + 0.15, 0.90, 0.28)
		col.shape = bsh; col.position.y = 0.45
		body.add_child(col)
		root.add_child(body)
	return root


static func create_barrel_cluster(variant: int = 0) -> Node3D:
	## Cozy oak barrels + wooden supply crate tucked outside cottages & shops
	var root := Node3D.new()
	var timber_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#785032"), Vector2(1.0, 1.0), 0.12)
	var crate_mat := make_arch_mat(PainterlyTextures.get_timber_wood_texture(), Color("#9c7244"), Vector2(1.0, 1.0), 0.12)
	var iron_mat := make_cel_mat(Color("#3b414a"), 0.25, 0.40)

	_add_oak_barrel(root, Vector3(-0.34, 0.0, 0.10), timber_mat, iron_mat)
	_add_oak_barrel(root, Vector3(0.32, 0.0, -0.18), timber_mat, iron_mat)
	if variant % 2 == 0:
		var crate := BoxMesh.new(); crate.size = Vector3(0.68, 0.62, 0.68)
		add_mesh(root, crate, crate_mat, Vector3(0.28, 0.31, 0.48), Vector3(0, 18, 0))
	else:
		var sack_mat := make_cel_mat(Color("#eadbb8"), 0.14)
		var sack := SphereMesh.new(); sack.radius = 0.32; sack.height = 0.58; sack.radial_segments = 8; sack.rings = 5
		add_mesh(root, sack, sack_mat, Vector3(0.25, 0.29, 0.46), Vector3(8, 0, -10))

	var body := StaticBody3D.new()
	body.collision_layer = 1 << 3
	body.collision_mask = 0
	body.set_meta("surface", "wood")
	body.add_to_group("town_nav_source")
	var col := CollisionShape3D.new()
	var bsh := BoxShape3D.new(); bsh.size = Vector3(1.35, 0.90, 1.25)
	col.shape = bsh; col.position = Vector3(0.05, 0.45, 0.15)
	body.add_child(col)
	root.add_child(body)
	return root


