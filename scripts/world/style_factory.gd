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

	# JumpableHedge collider on Layer 5 (bit 4) so walking bumps it, jumping clears it!
	var body := StaticBody3D.new()
	body.collision_layer = 1 << 4
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(length + 0.2, 0.88, 1.05)
	col.shape = box
	col.position.y = 0.44
	body.add_child(col)
	root.add_child(body)

	return root


static func create_boulder(scale_mult: float, stone_mat: Material, solid: bool = true) -> Node3D:
	var root := Node3D.new()
	root.add_child(make_drop_shadow(0.85 * scale_mult, 0.72 * scale_mult))
	var sph := SphereMesh.new()
	sph.radius = 0.72 * scale_mult
	sph.height = 1.15 * scale_mult
	sph.radial_segments = 7
	sph.rings = 4
	add_mesh(root, sph, stone_mat, Vector3(0, 0.36 * scale_mult, 0), Vector3(8, 25, -6), Vector3(1.15, 0.78, 0.96))

	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = 1 << 3
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		var shape := SphereShape3D.new()
		shape.radius = 0.68 * scale_mult
		col.shape = shape
		col.position.y = 0.42 * scale_mult
		body.add_child(col)
		root.add_child(body)
	return root


static func create_town_house(
	roof_color: Color,
	width: float = 5.4,
	depth: float = 4.4,
	wall_h: float = 2.9
) -> Dictionary:
	var root := Node3D.new()
	var stone_mat := make_cel_mat(Color("#9b9a94"), 0.12)
	var wall_mat := make_cel_mat(Color("#f4ebd4"), 0.15)
	var timber_mat := make_cel_mat(Color("#6b4931"), 0.12)
	var roof_mat := make_cel_mat(roof_color, 0.2)
	var door_mat := make_cel_mat(Color("#805334"), 0.14)
	var win_mat := StandardMaterial3D.new()
	win_mat.albedo_color = Color("#ffe082")
	win_mat.emission_enabled = true
	win_mat.emission = Color("#ffb84d")
	win_mat.emission_energy_multiplier = 0.35

	# Stone foundation
	var f_box := BoxMesh.new()
	f_box.size = Vector3(width + 0.35, 0.65, depth + 0.35)
	add_mesh(root, f_box, stone_mat, Vector3(0, 0.32, 0))

	# Warm cream plaster walls
	var w_box := BoxMesh.new()
	w_box.size = Vector3(width, wall_h, depth)
	add_mesh(root, w_box, wall_mat, Vector3(0, 0.65 + wall_h * 0.5, 0))

	# Timber corner beams
	var pillar := BoxMesh.new()
	pillar.size = Vector3(0.28, wall_h + 0.1, 0.28)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_mesh(root, pillar, timber_mat, Vector3(sx * width * 0.5, 0.65 + wall_h * 0.5, sz * depth * 0.5))

	# Recessed wooden door (+Z)
	var door := BoxMesh.new()
	door.size = Vector3(1.1, 1.95, 0.14)
	add_mesh(root, door, door_mat, Vector3(0, 0.65 + 0.98, depth * 0.5 + 0.04))

	# Windows flanking door
	var win := BoxMesh.new()
	win.size = Vector3(0.9, 0.9, 0.14)
	for wx in [-width * 0.3, width * 0.3]:
		add_mesh(root, win, win_mat, Vector3(wx, 0.65 + 1.55, depth * 0.5 + 0.05), Vector3.ZERO, Vector3.ONE, false)

	# Pitched Ghibli sloped roof (2 clean angled panels + ridge beam + gable prism)
	var ridge_h := 2.1
	var slope_len := sqrt(pow(depth * 0.5 + 0.55, 2.0) + pow(ridge_h, 2.0))
	var slope_ang := rad_to_deg(atan2(ridge_h, depth * 0.5 + 0.55))
	var panel := BoxMesh.new()
	panel.size = Vector3(width + 0.9, 0.24, slope_len)
	var roof_base_y := 0.65 + wall_h
	for dir in [-1.0, 1.0]:
		add_mesh(
			root,
			panel,
			roof_mat,
			Vector3(0, roof_base_y + ridge_h * 0.5, dir * (depth * 0.28 + 0.18)),
			Vector3(dir * slope_ang, 0, 0)
		)

	# Gable infill triangles via 3-sided prism
	var gable := PrismMesh.new()
	gable.size = Vector3(depth + 0.04, ridge_h, width - 0.04)
	add_mesh(root, gable, wall_mat, Vector3(0, roof_base_y + ridge_h * 0.5, 0), Vector3(0, 90, 0))

	# Ridge beam & stone chimney
	var ridge := BoxMesh.new()
	ridge.size = Vector3(width + 1.05, 0.26, 0.32)
	add_mesh(root, ridge, timber_mat, Vector3(0, roof_base_y + ridge_h + 0.08, 0))

	var chim := BoxMesh.new()
	chim.size = Vector3(0.82, 2.3, 0.82)
	add_mesh(root, chim, stone_mat, Vector3(width * 0.34, roof_base_y + 1.4, -depth * 0.22))

	# Solid building collider (Layer 4)
	var body := StaticBody3D.new()
	body.collision_layer = 1 << 3
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var box_sh := BoxShape3D.new()
	box_sh.size = Vector3(width + 0.4, 4.5, depth + 0.4)
	col.shape = box_sh
	col.position.y = 2.25
	body.add_child(col)
	root.add_child(body)

	return {"root": root, "window_mat": win_mat}


static func create_campfire() -> Dictionary:
	var root := Node3D.new()
	var stone_mat := make_cel_mat(Color("#7f858d"), 0.1)
	var log_mat := make_cel_mat(Color("#5c3d24"), 0.1)

	for i in 8:
		var a := float(i) * TAU / 8.0
		var st := SphereMesh.new()
		st.radius = 0.24
		st.height = 0.34
		st.radial_segments = 6
		st.rings = 3
		add_mesh(root, st, stone_mat, Vector3(cos(a) * 0.72, 0.12, sin(a) * 0.72))

	var log_m := CylinderMesh.new()
	log_m.top_radius = 0.1
	log_m.bottom_radius = 0.11
	log_m.height = 1.15
	log_m.radial_segments = 6
	add_mesh(root, log_m, log_mat, Vector3(0, 0.16, 0), Vector3(0, 20, 82))
	add_mesh(root, log_m, log_mat, Vector3(0, 0.18, 0), Vector3(0, 110, 82))

	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color("#ffae3b")
	flame_mat.emission_enabled = true
	flame_mat.emission = Color("#ff7c24")
	flame_mat.emission_energy_multiplier = 2.4
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = 0.38
	cone.height = 0.95
	cone.radial_segments = 6
	var flame := add_mesh(root, cone, flame_mat, Vector3(0, 0.58, 0), Vector3.ZERO, Vector3.ONE, false)

	var light := OmniLight3D.new()
	light.light_color = Color("#ffae52")
	light.light_energy = 2.4
	light.omni_range = 12.0
	light.position = Vector3(0, 1.35, 0)
	root.add_child(light)

	return {"root": root, "flame": flame, "light": light}


static func create_notice_board() -> Node3D:
	var root := Node3D.new()
	var wood_mat := make_cel_mat(Color("#6b492e"), 0.15)
	var plank_mat := make_cel_mat(Color("#9e7248"), 0.15)
	var paper_mat := make_cel_mat(Color("#f6ebcd"), 0.1)
	var roof_mat := make_cel_mat(Color("#b5553b"), 0.18)

	root.add_child(make_drop_shadow(1.3, 0.7))
	var post := BoxMesh.new()
	post.size = Vector3(0.2, 2.3, 0.2)
	add_mesh(root, post, wood_mat, Vector3(-1.05, 1.15, 0))
	add_mesh(root, post, wood_mat, Vector3(1.05, 1.15, 0))

	var board := BoxMesh.new()
	board.size = Vector3(2.1, 1.35, 0.14)
	add_mesh(root, board, plank_mat, Vector3(0, 1.48, 0))

	# Pinned parchment commission posters
	var note := BoxMesh.new()
	note.size = Vector3(0.48, 0.58, 0.04)
	add_mesh(root, note, paper_mat, Vector3(-0.56, 1.56, 0.09), Vector3(0, 0, 5), Vector3.ONE, false)
	add_mesh(root, note, paper_mat, Vector3(0.05, 1.44, 0.09), Vector3(0, 0, -4), Vector3.ONE, false)
	add_mesh(root, note, paper_mat, Vector3(0.62, 1.60, 0.09), Vector3(0, 0, 3), Vector3.ONE, false)

	var cap := PrismMesh.new()
	cap.size = Vector3(1.0, 0.45, 2.6)
	add_mesh(root, cap, roof_mat, Vector3(0, 2.42, 0), Vector3(0, 90, 0))

	return root


static func create_signpost() -> Node3D:
	var root := Node3D.new()
	var wood_mat := make_cel_mat(Color("#734f30"), 0.12)
	var board_mat := make_cel_mat(Color("#c49a68"), 0.14)
	root.add_child(make_drop_shadow(0.55, 0.45))

	var post := CylinderMesh.new()
	post.top_radius = 0.09
	post.bottom_radius = 0.12
	post.height = 1.85
	post.radial_segments = 6
	add_mesh(root, post, wood_mat, Vector3(0, 0.92, 0))

	var sign_b := BoxMesh.new()
	sign_b.size = Vector3(1.25, 0.34, 0.1)
	add_mesh(root, sign_b, board_mat, Vector3(0.28, 1.52, 0), Vector3(0, 38, 0))

	return root


static func create_npc_mesh(tunic_col: Color, hair_col: Color, hat_col: Color) -> Node3D:
	var root := Node3D.new()
	root.add_child(make_drop_shadow(0.52, 0.42))

	var skin_mat := make_cel_mat(Color("#f4cfa9"), 0.18)
	var face_mat := make_textured_cel_mat(get_hero_face_texture())
	var tunic_mat := make_cel_mat(tunic_col, 0.22)
	var hair_mat := make_cel_mat(hair_col, 0.18)
	var hat_mat := make_cel_mat(hat_col, 0.22)
	var boot_mat := make_cel_mat(Color("#5a3b26"), 0.12)

	# Boots + robe/tunic body
	var boot := BoxMesh.new()
	boot.size = Vector3(0.2, 0.22, 0.28)
	add_mesh(root, boot, boot_mat, Vector3(-0.15, 0.11, 0.03))
	add_mesh(root, boot, boot_mat, Vector3(0.15, 0.11, 0.03))

	var torso := CylinderMesh.new()
	torso.top_radius = 0.24
	torso.bottom_radius = 0.34
	torso.height = 0.78
	torso.radial_segments = 8
	add_mesh(root, torso, tunic_mat, Vector3(0, 0.62, 0))

	# Arms
	var arm := CylinderMesh.new()
	arm.top_radius = 0.08
	arm.bottom_radius = 0.09
	arm.height = 0.45
	arm.radial_segments = 6
	add_mesh(root, arm, tunic_mat, Vector3(-0.32, 0.74, 0), Vector3(0, 0, 14))
	add_mesh(root, arm, tunic_mat, Vector3(0.32, 0.74, 0), Vector3(0, 0, -14))

	# Head with crisp front face
	var head := SphereMesh.new()
	head.radius = 0.27
	head.height = 0.52
	head.radial_segments = 10
	head.rings = 6
	add_mesh(root, head, skin_mat, Vector3(0, 1.24, 0))

	var face_q := QuadMesh.new()
	face_q.size = Vector2(0.34, 0.34)
	add_mesh(root, face_q, face_mat, Vector3(0, 1.24, 0.255), Vector3.ZERO, Vector3.ONE, false)

	# Hair + hat
	var hair := SphereMesh.new()
	hair.radius = 0.29
	hair.height = 0.42
	hair.radial_segments = 8
	hair.rings = 4
	add_mesh(root, hair, hair_mat, Vector3(0, 1.32, -0.05))

	var brim := CylinderMesh.new()
	brim.top_radius = 0.24
	brim.bottom_radius = 0.44
	brim.height = 0.08
	brim.radial_segments = 8
	add_mesh(root, brim, hat_mat, Vector3(0, 1.48, 0))
	var crown := CylinderMesh.new()
	crown.top_radius = 0.16
	crown.bottom_radius = 0.25
	crown.height = 0.24
	crown.radial_segments = 8
	add_mesh(root, crown, hat_mat, Vector3(0, 1.62, 0))

	return root
