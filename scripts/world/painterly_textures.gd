class_name PainterlyTextures
extends RefCounted

## Procedural hand-painted RGBA8 texture generator for Ghibli / Elvia aesthetics:
## - Silky fine-blade grass tuft cards (alpha-cutout feathery strokes)
## - Fluffy painterly leaf-cluster cards for bushes & tree canopies
## - Organic torn-edge handmade parchment scroll for the top-right quest card

static var _grass_tex: ImageTexture = null
static var _foliage_tex: ImageTexture = null
static var _parchment_tex: ImageTexture = null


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
