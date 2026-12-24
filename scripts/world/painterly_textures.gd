class_name PainterlyTextures
extends RefCounted

## Procedural hand-painted RGBA8 texture generator for Ghibli / Elvia aesthetics:
## - Silky fine-blade grass tuft cards (alpha-cutout feathery strokes)
## - Fluffy painterly leaf-cluster cards for bushes & tree canopies
## - Organic torn-edge handmade parchment scroll for the top-right quest card

static var _grass_tex: ImageTexture = null
static var _foliage_tex: ImageTexture = null
static var _parchment_tex: ImageTexture = null
static var _plaster_tex: ImageTexture = null
static var _shingle_tex: ImageTexture = null
static var _timber_tex: ImageTexture = null
static var _stone_tex: ImageTexture = null
static var _window_tex: ImageTexture = null
static var _npc_face_cache: Dictionary = {}


static func get_grass_tuft_texture() -> ImageTexture:
	if _grass_tex != null:
		return _grass_tex

	var w := 128
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var rng := RandomNumberGenerator.new()
	rng.seed = 20260711

	# Paint 17 graceful, ultra-fine curved grass strands fanning naturally from the bottom edge
	var blade_count := 17
	for i in blade_count:
		var t_slot := (float(i) + 0.5) / float(blade_count)
		var base_x := lerpf(10.0, float(w) - 10.0, t_slot) + rng.randf_range(-4.0, 4.0)
		var height_px := rng.randf_range(76.0, 122.0)
		var lean_px := rng.randf_range(-24.0, -4.0) + (t_slot - 0.5) * 18.0
		var base_half_w := rng.randf_range(3.2, 5.2)
		var shade_var := rng.randf_range(0.86, 1.12)

		var steps := int(height_px)
		for s in range(steps + 1):
			var u := float(s) / maxf(1.0, float(steps)) # 0 = root (bottom), 1 = fine pointed tip
			var py := h - 1 - s
			if py < 0 or py >= h:
				continue
			# Smooth exponential curve leaning gracefully in wind direction
			var cx := base_x + lean_px * (u * u) + sin(u * 2.4 + float(i)) * 2.2
			# Taper sharply to a silky needle tip
			var half_w := maxf(0.55, base_half_w * pow(1.0 - u, 0.82))

			# Painterly value gradient stored in RGB (shader mixes terrain tint + sunlit tip!)
			var v := clampf((0.62 + u * 0.42) * shade_var, 0.35, 1.0)
			var warm_r := clampf(v * (0.94 + u * 0.12), 0.0, 1.0)
			var warm_g := clampf(v * (0.98 + u * 0.05), 0.0, 1.0)
			var warm_b := clampf(v * (0.86 - u * 0.06), 0.0, 1.0)

			var x0 := maxi(0, int(floor(cx - half_w - 1.0)))
			var x1 := mini(w - 1, int(ceil(cx + half_w + 1.0)))
			for px in range(x0, x1 + 1):
				var dist := absf(float(px) - cx)
				if dist <= half_w + 0.65:
					var edge_a := clampf(1.0 - smoothstep(maxf(0.0, half_w - 0.4), half_w + 0.65, dist), 0.0, 1.0)
					# Subtle brushstroke highlight on left edge of blade
					var edge_hl := 1.05 if float(px) < cx else 0.94
					var cur := img.get_pixel(px, py)
					if edge_a > cur.a:
						img.set_pixel(px, py, Color(
							clampf(warm_r * edge_hl, 0.0, 1.0),
							clampf(warm_g * edge_hl, 0.0, 1.0),
							clampf(warm_b * edge_hl, 0.0, 1.0),
							edge_a
						))

	# Dense grounded root tuft along bottom 14px so carpet merges seamlessly into terrain
	for py in range(h - 16, h):
		var root_t := float(h - 1 - py) / 16.0
		for px in range(8, w - 8):
			var edge_fade := 1.0 - smoothstep(0.68, 1.0, absf((float(px) / float(w)) * 2.0 - 1.0))
			var a := (1.0 - root_t * 0.85) * edge_fade * 0.92
			var cur := img.get_pixel(px, py)
			if a > cur.a:
				img.set_pixel(px, py, Color(0.66, 0.72, 0.56, a))

	img.generate_mipmaps()
	_grass_tex = ImageTexture.create_from_image(img)
	return _grass_tex


static func get_foliage_cluster_texture() -> ImageTexture:
	if _foliage_tex != null:
		return _foliage_tex

	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var rng := RandomNumberGenerator.new()
	rng.seed = 20260919
	var center := Vector2(s * 0.5, s * 0.52)

	# Paint 34 overlapping pointed Ghibli brushstroke leaves forming a fluffy organic cluster
	for i in 34:
		var ang := rng.randf_range(0.0, TAU)
		var rad := pow(rng.randf(), 0.65) * 38.0
		var leaf_center := center + Vector2(cos(ang) * rad, sin(ang) * rad * 0.92)
		var leaf_dir := (leaf_center - center).normalized()
		if leaf_dir.length_squared() < 0.01:
			leaf_dir = Vector2(0.0, -1.0)
		var leaf_ang := leaf_dir.angle() + rng.randf_range(-0.45, 0.45)
		var leaf_len := rng.randf_range(13.0, 23.0)
		var leaf_w := rng.randf_range(6.5, 11.5)
		# Upper/outer leaves catch brighter warm sunlight; deeper inner leaves darker
		var height_boost := clampf((center.y - leaf_center.y) / 48.0 * 0.25 + 0.55, 0.25, 1.0)
		var leaf_lum := clampf(height_boost + rng.randf_range(-0.14, 0.16), 0.32, 1.0)

		var ca := cos(leaf_ang)
		var sa := sin(leaf_ang)
		var bb := int(ceil(maxf(leaf_len, leaf_w))) + 2
		var x0 := maxi(0, int(leaf_center.x) - bb)
		var x1 := mini(s - 1, int(leaf_center.x) + bb)
		var y0 := maxi(0, int(leaf_center.y) - bb)
		var y1 := mini(s - 1, int(leaf_center.y) + bb)

		for py in range(y0, y1 + 1):
			for px in range(x0, x1 + 1):
				var dx := float(px) - leaf_center.x
				var dy := float(py) - leaf_center.y
				# Rotate into leaf local space (u along leaf length, v across width)
				var u := (dx * ca + dy * sa) / leaf_len
				var v := (-dx * sa + dy * ca) / leaf_w
				if absf(u) > 1.0:
					continue
				# Almond / pointed brushstroke silhouette
				var max_v := sqrt(maxf(0.0, 1.0 - u * u)) * (1.0 - maxf(0.0, u) * 0.35)
				var av := absf(v)
				if av <= max_v:
					var edge_a := clampf(1.0 - smoothstep(max_v * 0.72, max_v, av), 0.0, 1.0)
					if edge_a < 0.05:
						continue
					# Slight tip brighten & painterly midrib shade
					var tip_hl := 0.88 + clampf((u + 1.0) * 0.5, 0.0, 1.0) * 0.24
					var lum := clampf(leaf_lum * tip_hl, 0.28, 1.0)
					var cur := img.get_pixel(px, py)
					if edge_a >= cur.a * 0.85:
						img.set_pixel(px, py, Color(
							clampf(lum * 1.02, 0.0, 1.0),
							clampf(lum * 1.0, 0.0, 1.0),
							clampf(lum * 0.90, 0.0, 1.0),
							maxf(cur.a, edge_a)
						))

	img.generate_mipmaps()
	_foliage_tex = ImageTexture.create_from_image(img)
	return _foliage_tex


static func get_parchment_card_texture() -> ImageTexture:
	if _parchment_tex != null:
		return _parchment_tex

	var w := 256
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Warm apricot-cream deckle-edge parchment matching reference #f0d4b9
	for py in h:
		var ny := float(py) / float(h - 1)
		for px in w:
			var nx := float(px) / float(w - 1)
			# Organic hand-torn border wobble
			var wobble_x := sin(ny * 23.0) * 0.012 + sin(ny * 53.0 + 1.3) * 0.006
			var wobble_y := sin(nx * 29.0 + 0.7) * 0.025 + cos(nx * 67.0) * 0.012
			var left_d := nx - (0.022 + wobble_x)
			var right_d := (0.978 + wobble_x) - nx
			var top_d := ny - (0.045 + wobble_y)
			var bot_d := (0.945 + wobble_y) - ny
			var edge_d := minf(minf(left_d, right_d), minf(top_d * 0.45, bot_d * 0.45))
			if edge_d <= 0.0:
				continue

			var alpha := clampf(edge_d * 65.0, 0.0, 0.92)
			# Soft paper fiber grain & slightly aged warm vignette edges
			var grain := sin(float(px) * 0.7 + float(py) * 0.35) * 0.015 + cos(float(px) * 1.9 - float(py) * 1.3) * 0.01
			var edge_age := 1.0 - smoothstep(0.0, 0.14, edge_d)
			var base := Color("#f2d8bd").lerp(Color("#d9b48d"), edge_age * 0.55)
			base.r = clampf(base.r + grain, 0.0, 1.0)
			base.g = clampf(base.g + grain * 0.9, 0.0, 1.0)
			base.b = clampf(base.b + grain * 0.7, 0.0, 1.0)
			base.a = alpha
			img.set_pixel(px, py, base)

	_parchment_tex = ImageTexture.create_from_image(img)
	return _parchment_tex


static func get_plaster_wall_texture() -> ImageTexture:
	if _plaster_tex != null:
		return _plaster_tex
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for py in s:
		var ny := float(py) / float(s - 1)
		for px in s:
			var nx := float(px) / float(s - 1)
			var brush := sin(nx * 19.0 + sin(ny * 7.0) * 1.6) * 0.028 + cos(ny * 27.0 - nx * 9.0) * 0.022
			var speckle := sin(float(px) * 1.7 + float(py) * 2.3) * 0.015
			# Warm subtle darkening near foundation bottom and roof eave top
			var ao := 1.0 - (1.0 - smoothstep(0.0, 0.18, ny)) * 0.14 - (1.0 - smoothstep(0.0, 0.14, 1.0 - ny)) * 0.10
			var v := clampf((0.94 + brush + speckle) * ao, 0.65, 1.0)
			img.set_pixel(px, py, Color(v, v * 0.96, v * 0.87, 1.0))
	img.generate_mipmaps()
	_plaster_tex = ImageTexture.create_from_image(img)
	return _plaster_tex


static func get_roof_shingle_texture() -> ImageTexture:
	if _shingle_tex != null:
		return _shingle_tex
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rows := 8
	var cols := 6
	var row_h := float(s) / float(rows)
	var col_w := float(s) / float(cols)
	for py in s:
		var row_i := int(floor(float(py) / row_h))
		var row_u := fposmod(float(py), row_h) / row_h # 0 top -> 1 bottom lip
		var x_shift := (col_w * 0.5) if (row_i % 2 == 1) else 0.0
		for px in s:
			var sx := fposmod(float(px) + x_shift, float(s))
			var col_i := int(floor(sx / col_w))
			var col_u := fposmod(sx, col_w) / col_w # 0..1 across tile width
			# Scalloped rounded bottom lip curve
			var arch := sin(col_u * PI)
			var tile_hash := fposmod(sin(float(row_i * 31 + col_i * 17) * 12.9898) * 43758.5453, 1.0)
			var base_v := 0.84 + tile_hash * 0.22
			# Subtle top shadow under overhanging upper shingle + bright sunlit ridge before lip
			var shade := smoothstep(0.0, 0.24, row_u) * 0.28 + 0.72
			var lip := 1.0 - smoothstep(0.76 + arch * 0.14, 0.96 + arch * 0.04, row_u) * 0.42
			var side_seam := 0.86 + smoothstep(0.0, 0.10, minf(col_u, 1.0 - col_u)) * 0.14
			var v := clampf(base_v * shade * lip * side_seam, 0.42, 1.0)
			img.set_pixel(px, py, Color(v, v * 0.98, v * 0.95, 1.0))
	img.generate_mipmaps()
	_shingle_tex = ImageTexture.create_from_image(img)
	return _shingle_tex


static func get_timber_wood_texture() -> ImageTexture:
	if _timber_tex != null:
		return _timber_tex
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for py in s:
		var plank := int(py / 32)
		var py_in := float(py % 32) / 32.0
		var seam := 0.72 if (py % 32 < 2 or py % 32 > 30) else 1.0
		var plank_var := 0.92 + float((plank * 7) % 5) * 0.035
		for px in s:
			var grain := sin(float(py) * 0.85 + sin(float(px) * 0.11 + float(plank) * 2.1) * 2.2) * 0.08
			var fine := cos(float(px) * 0.25 + float(py) * 1.4) * 0.03
			var v := clampf((0.88 + grain + fine) * seam * plank_var * (0.94 + py_in * 0.10), 0.50, 1.0)
			img.set_pixel(px, py, Color(v, v * 0.92, v * 0.82, 1.0))
	img.generate_mipmaps()
	_timber_tex = ImageTexture.create_from_image(img)
	return _timber_tex


static func get_stone_masonry_texture() -> ImageTexture:
	if _stone_tex != null:
		return _stone_tex
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rows := 5
	var cols := 4
	var rh := float(s) / float(rows)
	var cw := float(s) / float(cols)
	for py in s:
		var ri := int(floor(float(py) / rh))
		var ru := fposmod(float(py), rh) / rh
		var shift := (cw * 0.5) if (ri % 2 == 1) else 0.0
		for px in s:
			var sx := fposmod(float(px) + shift, float(s))
			var ci := int(floor(sx / cw))
			var cu := fposmod(sx, cw) / cw
			var wobble := sin(cu * PI * 2.0 + float(ri)) * 0.04
			var edge := minf(minf(cu, 1.0 - cu), minf(ru + wobble, 1.0 - ru - wobble))
			var mortar := smoothstep(0.05, 0.13, edge)
			var sh := fposmod(sin(float(ri * 29 + ci * 13) * 78.233) * 43758.5453, 1.0)
			var stone_col := Color(0.76 + sh * 0.18, 0.75 + sh * 0.16, 0.70 + sh * 0.15, 1.0)
			# Subtle moss fleck along lower mortar
			var moss := 1.0 if (sh > 0.72 and mortar < 0.5) else 0.0
			var mortar_col := Color(0.46, 0.50, 0.43, 1.0) if moss > 0.5 else Color(0.52, 0.50, 0.46, 1.0)
			img.set_pixel(px, py, mortar_col.lerp(stone_col, mortar))
	img.generate_mipmaps()
	_stone_tex = ImageTexture.create_from_image(img)
	return _stone_tex


static func get_lattice_window_texture() -> ImageTexture:
	if _window_tex != null:
		return _window_tex
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var frame_col := Color("#4e331f")
	for py in s:
		var ny := float(py) / float(s - 1)
		for px in s:
			var nx := float(px) / float(s - 1)
			# Outer wooden casement frame + central cross mullions
			var is_frame: bool = (px < 5 or px >= s - 5 or py < 5 or py >= s - 5
				or absi(px - s / 2) <= 2 or absi(py - s / 2) <= 2)
			if is_frame:
				img.set_pixel(px, py, frame_col)
				continue
			# Warm glowing amber glass center with subtle cozy curtain shadow at upper corners
			var dist_c := Vector2(nx - 0.5, ny - 0.52).length()
			var glow := clampf(1.0 - dist_c * 0.82, 0.45, 1.0)
			var curtain := smoothstep(0.28, 0.08, minf(nx, 1.0 - nx) + ny * 0.25) * 0.35
			var col := Color("#ffd97a").lerp(Color("#ff9e3d"), clampf(dist_c * 1.15, 0.0, 1.0))
			col = col.darkened(curtain)
			col.r = clampf(col.r * (0.85 + glow * 0.2), 0.0, 1.0)
			col.g = clampf(col.g * (0.82 + glow * 0.2), 0.0, 1.0)
			col.b = clampf(col.b * (0.76 + glow * 0.2), 0.0, 1.0)
			img.set_pixel(px, py, col)
	img.generate_mipmaps()
	_window_tex = ImageTexture.create_from_image(img)
	return _window_tex


static func get_npc_face_texture(role: String) -> ImageTexture:
	if _npc_face_cache.has(role):
		return _npc_face_cache[role] as ImageTexture
	var s := 32
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)

	var skin := Color("#f5d1b0") if role != "smith" else Color("#eab990")
	var shade := skin.darkened(0.09)
	var hair := Color("#6a4228")
	var iris := Color("#2e6b58")
	var blush := Color("#f09a8a")
	var lash := Color("#261a14")
	var mouth := Color("#994a3c")
	if role == "smith":
		hair = Color("#3d2f29")
		iris = Color("#3a2b20")
		blush = Color("#db8970")
	elif role == "inn":
		hair = Color("#8f4a2a")
		iris = Color("#6e4422")
		blush = Color("#f4999c")
	elif role == "lilian":
		hair = Color("#d99c42")
		iris = Color("#8c5828")
		blush = Color("#f5a08c")
	elif role == "selena":
		hair = Color("#2e3c5c")
		iris = Color("#3b73b8")
		blush = Color("#e89a9c")
	elif role == "freya":
		hair = Color("#4a6e3e")
		iris = Color("#c47a28")
		blush = Color("#eb9678")

	for y in s:
		for x in s:
			var c := skin
			if y < 6 or (y < 9 and (x < 7 or x > 24)):
				c = hair
			elif y > 27:
				c = shade
			img.set_pixel(x, y, c)

	# Expressive eyebrows
	var brow_y := 10 if role == "smith" else 11
	for x in range(6, 13):
		img.set_pixel(x, brow_y, hair)
		if role == "smith":
			img.set_pixel(x, brow_y + 1, hair)
	for x in range(19, 26):
		img.set_pixel(x, brow_y, hair)
		if role == "smith":
			img.set_pixel(x, brow_y + 1, hair)

	# Crisp anime eyes with twin specular catchlights
	for ex in [9, 22]:
		for dy in range(13, 20):
			for dx in range(-2, 3):
				var px: int = clampi(ex + dx, 0, s - 1)
				if dy == 13:
					img.set_pixel(px, dy, lash)
				elif dy == 14 and (dx == -1 or dx == 0):
					img.set_pixel(px, dy, Color.WHITE)
				elif dy == 18 and dx == 1:
					img.set_pixel(px, dy, Color(0.95, 0.98, 1.0, 1.0))
				elif abs(dx) <= 1 and dy >= 15 and dy <= 18:
					img.set_pixel(px, dy, iris)
				elif abs(dx) == 2 and dy >= 14 and dy <= 18:
					img.set_pixel(px, dy, Color(0.98, 0.97, 0.95, 1.0))

	# Signature round gold-rim scholarly glasses for Selena!
	if role == "selena":
		var rim := Color("#c89f42")
		for gx in [9, 22]:
			for x in range(gx - 3, gx + 4):
				img.set_pixel(clampi(x, 0, s - 1), 12, rim)
				img.set_pixel(clampi(x, 0, s - 1), 20, rim)
			for y in range(13, 20):
				img.set_pixel(clampi(gx - 3, 0, s - 1), y, rim)
				img.set_pixel(clampi(gx + 3, 0, s - 1), y, rim)
		for bx in range(13, 19):
			img.set_pixel(bx, 15, rim)

	# Rosy cheeks
	for y in range(20, 22):
		for x in range(4, 8):
			img.set_pixel(x, y, blush)
		for x in range(24, 28):
			img.set_pixel(x, y, blush)

	if role == "smith":
		# Rugged chestnut beard & jovial mustache framing a warm grin
		for y in range(23, 31):
			for x in range(5, 27):
				if y >= 26 or x < 10 or x > 21 or y == 23:
					img.set_pixel(x, y, hair)
		for x in range(12, 20):
			img.set_pixel(x, 25, Color("#fff3e2"))
			img.set_pixel(x, 24, mouth)
	else:
		# Gentle welcoming smile
		for x in range(13, 19):
			img.set_pixel(x, 24, mouth)
		img.set_pixel(12, 23, mouth)
		img.set_pixel(19, 23, mouth)

	var tex := ImageTexture.create_from_image(img)
	_npc_face_cache[role] = tex
	return tex
