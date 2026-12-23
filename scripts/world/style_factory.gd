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

	# 7. Unique thematic exterior details per cottage variant!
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
	else:
		# Baker/Miller cottage: firewood rack + oak barrel
		_add_oak_barrel(root, Vector3(-width * 0.5 - 0.52, 0.0, 0.5), timber_mat, iron_mat)
		var stack := BoxMesh.new(); stack.size = Vector3(0.62, 0.68, 1.35)
		add_mesh(root, stack, timber_mat, Vector3(width * 0.5 + 0.38, 0.34, 0.0))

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

	return {"root": root, "window_mat": win_mat}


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

	# Smooth rounded legs & boots
	var leg_mat := make_cel_mat(Color("#43423c"), 0.12)
	for lx in [-0.14, 0.14]:
		var thigh := CapsuleMesh.new(); thigh.radius = 0.088; thigh.height = 0.32; thigh.radial_segments = 10; thigh.rings = 4
		add_mesh(visual, thigh, leg_mat, Vector3(lx, 0.30, 0))
		var boot := CapsuleMesh.new(); boot.radius = 0.095; boot.height = 0.24; boot.radial_segments = 10; boot.rings = 4
		add_mesh(visual, boot, boot_mat, Vector3(lx, 0.11, 0.03), Vector3(82, 0, 0))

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
	else:
		# Innkeeper Mira: rose-terracotta cottage dress + crisp white apron
		tunic_mat = make_cel_mat(Color("#c45c6c"), 0.22)
		accent_mat = make_cel_mat(Color("#f7f1e3"), 0.18)
		hair_mat = make_cel_mat(Color("#8c4828"), 0.20)
		hat_mat = make_cel_mat(Color("#f0d8a8"), 0.20)

	# Skirt / coat lower flare + smooth capsule upper torso
	var skirt := CylinderMesh.new()
	skirt.top_radius = 0.23
	skirt.bottom_radius = 0.38 if role == "inn" else 0.31
	skirt.height = 0.36 if role == "inn" else 0.24
	skirt.radial_segments = 14
	add_mesh(torso, skirt, tunic_mat, Vector3(0, 0.08 if role != "inn" else 0.02, 0))

	var chest := CapsuleMesh.new(); chest.radius = 0.23; chest.height = 0.56; chest.radial_segments = 14; chest.rings = 6
	add_mesh(torso, chest, tunic_mat, Vector3(0, 0.38, 0), Vector3.ZERO, Vector3(1.06, 1.0, 0.90))

	# Distinct costume layers per NPC!
	if role == "mayor":
		# Tailored burgundy capelet + cream jabot + gold waist chain
		var cape := CylinderMesh.new(); cape.top_radius = 0.20; cape.bottom_radius = 0.34; cape.height = 0.26; cape.radial_segments = 14
		add_mesh(torso, cape, accent_mat, Vector3(0, 0.52, -0.02))
		var jabot := CapsuleMesh.new(); jabot.radius = 0.075; jabot.height = 0.22; jabot.radial_segments = 8
		add_mesh(torso, jabot, cream_mat, Vector3(0, 0.48, 0.21))
		var belt := CylinderMesh.new(); belt.top_radius = 0.255; belt.bottom_radius = 0.265; belt.height = 0.08; belt.radial_segments = 12
		add_mesh(torso, belt, leather_mat, Vector3(0, 0.20, 0))
		var buckle := SphereMesh.new(); buckle.radius = 0.06; buckle.height = 0.10
		add_mesh(torso, buckle, gold_mat, Vector3(0, 0.20, 0.25))
	elif role == "smith":
		# Heavy brown leather blacksmith apron + brass studs + tool belt!
		var apron := BoxMesh.new(); apron.size = Vector3(0.36, 0.62, 0.12)
		add_mesh(torso, apron, accent_mat, Vector3(0, 0.24, 0.18))
		var strap := BoxMesh.new(); strap.size = Vector3(0.08, 0.26, 0.42)
		add_mesh(torso, strap, leather_mat, Vector3(-0.14, 0.54, 0.0))
		add_mesh(torso, strap, leather_mat, Vector3(0.14, 0.54, 0.0))
		var belt := CylinderMesh.new(); belt.top_radius = 0.265; belt.bottom_radius = 0.275; belt.height = 0.10; belt.radial_segments = 12
		add_mesh(torso, belt, leather_mat, Vector3(0, 0.22, 0))
		var buckle := BoxMesh.new(); buckle.size = Vector3(0.12, 0.11, 0.06)
		add_mesh(torso, buckle, gold_mat, Vector3(0, 0.22, 0.27))
	else:
		# Cozy knitted shawl + crisp white ruffled front apron + ribbon bow on back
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
		# Rolled parchment town charter with red wax ribbon in right hand
		var scroll := CylinderMesh.new(); scroll.top_radius = 0.048; scroll.bottom_radius = 0.048; scroll.height = 0.42; scroll.radial_segments = 8
		add_mesh(right_arm, scroll, cream_mat, Vector3(0, -0.36, 0.16), Vector3(72, 10, 0))
		var rib := CylinderMesh.new(); rib.top_radius = 0.054; rib.bottom_radius = 0.054; rib.height = 0.06; rib.radial_segments = 8
		add_mesh(right_arm, rib, accent_mat, Vector3(0, -0.36, 0.16), Vector3(72, 10, 0))
	elif role == "smith":
		# Heavy iron blacksmith forging hammer held proudly in right hand!
		var ham := Node3D.new(); ham.position = Vector3(0.04, -0.35, 0.08); ham.rotation_degrees = Vector3(132, 0, -14)
		var h_grip := CylinderMesh.new(); h_grip.top_radius = 0.034; h_grip.bottom_radius = 0.038; h_grip.height = 0.72; h_grip.radial_segments = 8
		add_mesh(ham, h_grip, leather_mat, Vector3(0, 0.28, 0))
		var h_head := BoxMesh.new(); h_head.size = Vector3(0.20, 0.20, 0.40)
		add_mesh(ham, h_head, iron_mat, Vector3(0, 0.64, 0))
		right_arm.add_child(ham)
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
		# Flowing chestnut side locks + wide pastoral felt mayor hat tilted softly back so eyes show clearly!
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
		# Rugged smith's forged cap (tilted slightly back to show brows/eyes) + sculpted beard chin volume
		var beard := SphereMesh.new(); beard.radius = 0.20; beard.height = 0.24; beard.radial_segments = 10; beard.rings = 5
		add_mesh(head, beard, hair_mat, Vector3(0, 0.01, 0.14), Vector3.ZERO, Vector3(1.1, 0.9, 0.85))
		var cap := SphereMesh.new(); cap.radius = 0.31; cap.height = 0.30; cap.radial_segments = 12; cap.rings = 6
		add_mesh(head, cap, hat_mat, Vector3(0, 0.36, -0.06), Vector3(-14, 0, 0), Vector3(1.06, 0.82, 1.08))
		var visor := BoxMesh.new(); visor.size = Vector3(0.32, 0.045, 0.16)
		add_mesh(head, visor, hat_mat, Vector3(0, 0.33, 0.21), Vector3(-6, 0, 0))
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
		"torso": torso,
		"head": head,
		"left_arm": left_arm,
		"right_arm": right_arm,
		"role": role,
		"base_yaw": 0.0
	}

