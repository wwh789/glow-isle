class_name WorldMath
extends RefCounted

## Deterministic 120m x 120m rolling terrain, road spline, biome masks, and splat texture generator.

const WORLD_SIZE := 120.0
const HALF_SIZE := 60.0
const START_POS := Vector2(0.0, 12.0)
const TOWN_CENTER := Vector2(34.0, -32.0)
const BEE_GLADE_CENTER := Vector2(26.0, 22.0)
const WOODLAND_CENTER := Vector2(-26.0, -14.0)

const MAIN_ROAD: Array[Vector2] = [
	Vector2(-38.0, 38.0),
	Vector2(-20.0, 26.0),
	Vector2(-4.0, 15.0),
	Vector2(6.0, 5.0),
	Vector2(16.0, -7.0),
	Vector2(25.0, -19.0),
	Vector2(34.0, -32.0)
]

const GLADE_ROAD: Array[Vector2] = [
	Vector2(6.0, 5.0),
	Vector2(15.0, 14.0),
	Vector2(22.0, 20.0)
]

const FOREST_TRAIL: Array[Vector2] = [
	Vector2(-4.0, 15.0),
	Vector2(-15.0, 3.0),
	Vector2(-24.0, -12.0),
	Vector2(-30.0, -28.0)
]


static func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _dist_to_polyline(p: Vector2, pts: Array[Vector2]) -> float:
	var best := 9999.0
	for i in range(pts.size() - 1):
		best = minf(best, _dist_to_segment(p, pts[i], pts[i + 1]))
	return best


static func get_road_factor(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var d_main := _dist_to_polyline(p, MAIN_ROAD)
	var d_glade := _dist_to_polyline(p, GLADE_ROAD)
	var d_forest := _dist_to_polyline(p, FOREST_TRAIL)
	var m_main := 1.0 - smoothstep(1.9, 3.5, d_main)
	var m_glade := (1.0 - smoothstep(1.2, 2.5, d_glade)) * 0.82
	var m_forest := (1.0 - smoothstep(1.1, 2.3, d_forest)) * 0.72
	return clampf(maxf(m_main, maxf(m_glade, m_forest)), 0.0, 1.0)


static func get_plaza_factor(x: float, z: float) -> float:
	var d := Vector2(x, z).distance_to(TOWN_CENTER)
	return 1.0 - smoothstep(9.5, 13.5, d)


static func get_woodland_factor(x: float, z: float) -> float:
	var d := Vector2(x, z).distance_to(WOODLAND_CENTER)
	return 1.0 - smoothstep(16.0, 32.0, d)


static func get_height(x: float, z: float) -> float:
	# Gentle rolling Ghibli sunlit slopes & cool valleys
	var h := sin(x * 0.065 + 0.4) * cos(z * 0.058 - 0.2) * 1.15
	h += sin(x * 0.13 - z * 0.11) * 0.36
	h += cos((x + z) * 0.038) * 0.52

	# Gently flatten the road slightly for natural pastoral walking
	var road := get_road_factor(x, z)
	h = lerpf(h, h * 0.55 + 0.15, road * 0.6)

	# Flatten Elvia Town plateau cleanly so cottages & plaza sit flush
	var plaza := 1.0 - smoothstep(11.0, 21.0, Vector2(x, z).distance_to(TOWN_CENTER))
	h = lerpf(h, 0.45, plaza)

	# Gently flatten Bee Glade arena center so hedge jumping feels super clean
	var glade := 1.0 - smoothstep(10.0, 18.0, Vector2(x, z).distance_to(BEE_GLADE_CENTER))
	h = lerpf(h, 0.30, glade * 0.75)

	return h


static func get_normal(x: float, z: float) -> Vector3:
	var eps := 0.35
	var hl := get_height(x - eps, z)
	var hr := get_height(x + eps, z)
	var hd := get_height(x, z - eps)
	var hu := get_height(x, z + eps)
	return Vector3(hl - hr, 2.0 * eps, hd - hu).normalized()


static func get_zone_name(x: float, z: float) -> String:
	var p := Vector2(x, z)
	if p.distance_to(TOWN_CENTER) < 18.5:
		return "伊尔薇亚小镇"
	if p.distance_to(BEE_GLADE_CENTER) < 22.0 or (x > 10.0 and z > 6.0):
		return "篱笆野蜂林地"
	if p.distance_to(WOODLAND_CENTER) < 24.0 or (x < -12.0 and z < 14.0):
		return "幽绿林间小径"
	return "新手暖阳草甸"


static func is_in_town(x: float, z: float) -> bool:
	return Vector2(x, z).distance_to(TOWN_CENTER) < 17.0


const HEIGHT_MIN := -4.0
const HEIGHT_RANGE := 8.0


static func generate_splat_texture(tex_size: int = 256) -> ImageTexture:
	var img := Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	for py in tex_size:
		var wz := (float(py) / float(tex_size - 1)) * WORLD_SIZE - HALF_SIZE
		for px in tex_size:
			var wx := (float(px) / float(tex_size - 1)) * WORLD_SIZE - HALF_SIZE
			var r := get_road_factor(wx, wz)
			var g := get_plaza_factor(wx, wz)
			var b := get_woodland_factor(wx, wz)
			img.set_pixel(px, py, Color(r, g, b, 1.0))
	return ImageTexture.create_from_image(img)


static func generate_height_texture(tex_size: int = 256) -> ImageTexture:
	# R = smooth normalized height over [HEIGHT_MIN, HEIGHT_MIN + HEIGHT_RANGE], G/B = terrain normal XZ
	var img := Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	for py in tex_size:
		var wz := (float(py) / float(tex_size - 1)) * WORLD_SIZE - HALF_SIZE
		for px in tex_size:
			var wx := (float(px) / float(tex_size - 1)) * WORLD_SIZE - HALF_SIZE
			var h := get_height(wx, wz)
			var hn := clampf((h - HEIGHT_MIN) / HEIGHT_RANGE, 0.0, 1.0)
			var n := get_normal(wx, wz)
			img.set_pixel(px, py, Color(hn, n.x * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	return ImageTexture.create_from_image(img)
