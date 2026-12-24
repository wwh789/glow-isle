class_name WorldMath
extends RefCounted

## Deterministic 168m x 168m rolling terrain (NE-expanded from 120m while preserving all
## v0.5/v0.6 wild zones & old save coordinates!), Pelican-Town 90m x 80m Elvia Town layout,
## winding cobblestone lanes, NE->SW creek channel, and single-source-of-truth arch bridge math.

const WORLD_MIN := Vector2(-60.0, -108.0)
const WORLD_MAX := Vector2(108.0, 60.0)
const WORLD_SIZE := 168.0
const HALF_SIZE := 84.0
const WORLD_ORIGIN := Vector2(24.0, -24.0)

const PLAYABLE_MIN := Vector2(-54.5, -102.5)
const PLAYABLE_MAX := Vector2(102.5, 54.5)

const START_POS := Vector2(0.0, 12.0)
const TOWN_CENTER := Vector2(56.0, -58.0)
const TOWN_MIN := Vector2(12.0, -100.0)
const TOWN_MAX := Vector2(102.0, -20.0)
const TOWN_PLATEAU_Y := 0.45

const BEE_GLADE_CENTER := Vector2(26.0, 22.0)
const WOODLAND_CENTER := Vector2(-26.0, -14.0)

# Country dirt roads connecting Meadow, Woodland, Bee Glade, and SW Entrance of Elvia Town
const MAIN_ROAD: Array[Vector2] = [
	Vector2(-38.0, 38.0),
	Vector2(-20.0, 26.0),
	Vector2(-4.0, 15.0),
	Vector2(6.0, 5.0),
	Vector2(16.0, -7.0),
	Vector2(26.0, -15.0),
	Vector2(36.0, -24.0)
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

# NE -> SW winding stream flowing through Elvia Town (keeps old v0.5 save spot (30, -28) dry!)
const CREEK_PATH: Array[Vector2] = [
	Vector2(104.0, -98.0),
	Vector2(86.0, -86.0),
	Vector2(73.0, -75.0),
	Vector2(69.0, -65.0), # North Arch Bridge crossing
	Vector2(63.0, -53.0),
	Vector2(50.0, -42.0), # South Arch Bridge crossing
	Vector2(34.0, -36.0),
	Vector2(18.0, -34.0),
	Vector2(4.0, -32.0)
]

# Single Source of Truth for the 2 Wood-Stone Arch Bridges (shared by walk height, mesh, and collider!)
const BRIDGES: Array[Dictionary] = [
	{
		"id": "north_bridge",
		"center": Vector2(69.0, -65.0),
		"yaw_deg": 66.0,
		"length": 9.2,
		"width": 3.4,
		"base_y": TOWN_PLATEAU_Y,
		"arch_rise": 0.46
	},
	{
		"id": "south_bridge",
		"center": Vector2(50.0, -42.0),
		"yaw_deg": 30.4,
		"length": 9.2,
		"width": 3.4,
		"base_y": TOWN_PLATEAU_Y,
		"arch_rise": 0.46
	}
]

# Winding Pelican-Town cobblestone lanes replacing the old giant slab plaza
const TOWN_PATHS: Array = [
	# 1. SW Entrance -> South Bridge -> Central Well -> Town Hall
	[
		Vector2(34.0, -22.5),
		Vector2(42.5, -29.5),
		Vector2(52.3, -38.0),
		Vector2(50.0, -42.0),
		Vector2(47.7, -46.0),
		Vector2(46.5, -54.5),
		Vector2(50.0, -66.0),
		Vector2(47.5, -77.5)
	],
	# 2. West Loop: South Bridge NW -> Mill & Farm Garden -> Central Well
	[
		Vector2(47.7, -46.0),
		Vector2(38.0, -48.5),
		Vector2(31.5, -53.5),
		Vector2(32.5, -62.5),
		Vector2(41.0, -65.5),
		Vector2(50.0, -66.0)
	],
	# 3. North Bridge Corridor: Central Well -> North Bridge -> Riverside Blacksmith
	[
		Vector2(50.0, -66.0),
		Vector2(58.0, -67.0),
		Vector2(64.8, -66.9),
		Vector2(69.0, -65.0),
		Vector2(73.2, -63.1),
		Vector2(79.5, -62.5),
		Vector2(84.0, -64.5)
	],
	# 4. East Bank Promenade: Blacksmith -> Inn Tea Terrace -> Campfire Terrace -> South Bridge SE
	[
		Vector2(79.5, -62.5),
		Vector2(77.5, -54.0),
		Vector2(74.8, -45.5),
		Vector2(68.5, -39.5),
		Vector2(60.0, -37.5),
		Vector2(52.3, -38.0)
	],
	# 5. Scholar Cottage Garden Lane: South Bridge SE -> Purple Scholar Cottage -> SW Entrance
	[
		Vector2(52.3, -38.0),
		Vector2(55.0, -30.5),
		Vector2(43.5, -29.5)
	],
	# 6. Notice Board Spur
	[
		Vector2(50.0, -66.0),
		Vector2(56.5, -74.5)
	]
]

# Compact architectural pads (well flowerbed circle, campfire terrace, blacksmith forge apron, inn tea patio)
const TOWN_PADS: Array = [
	{"center": Vector2(50.0, -66.0), "inner": 4.2, "outer": 5.4},
	{"center": Vector2(68.5, -38.5), "inner": 4.4, "outer": 5.6},
	{"center": Vector2(77.5, -45.5), "inner": 4.8, "outer": 6.2},
	{"center": Vector2(81.5, -64.5), "inner": 3.8, "outer": 5.0},
	{"center": Vector2(46.5, -79.0), "inner": 3.0, "outer": 4.2},
	{"center": Vector2(56.5, -29.0), "inner": 2.8, "outer": 4.0},
	{"center": Vector2(30.5, -63.5), "inner": 2.8, "outer": 4.0}
]

const FARM_GARDEN_CENTER := Vector2(23.5, -51.5)


static func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _dist_to_polyline(p: Vector2, pts: Array) -> float:
	var best := 9999.0
	for i in range(pts.size() - 1):
		best = minf(best, _dist_to_segment(p, pts[i] as Vector2, pts[i + 1] as Vector2))
	return best


static func world_to_bridge_local(bridge: Dictionary, wx: float, wz: float) -> Vector2:
	var c: Vector2 = bridge["center"]
	var yaw := deg_to_rad(float(bridge["yaw_deg"]))
	var right := Vector2(cos(yaw), -sin(yaw))
	var fwd := Vector2(sin(yaw), cos(yaw))
	var d := Vector2(wx - c.x, wz - c.y)
	return Vector2(d.dot(right), d.dot(fwd))


static func bridge_local_to_world(bridge: Dictionary, lx: float, lz: float) -> Vector2:
	var c: Vector2 = bridge["center"]
	var yaw := deg_to_rad(float(bridge["yaw_deg"]))
	var right := Vector2(cos(yaw), -sin(yaw))
	var fwd := Vector2(sin(yaw), cos(yaw))
	return c + right * lx + fwd * lz


static func sample_bridge_arch_y(bridge: Dictionary, local_z: float) -> float:
	var half_len := float(bridge["length"]) * 0.5
	var t := clampf(local_z / half_len, -1.0, 1.0)
	# C1 smooth arch: flush with TOWN_PLATEAU_Y at ends (zero step/crease), smooth arch_rise at center
	var arch := 0.5 * (1.0 + cos(t * PI))
	return float(bridge["base_y"]) + float(bridge["arch_rise"]) * arch


static func is_on_any_bridge(wx: float, wz: float, margin_x: float = 0.0, margin_z: float = 0.0) -> bool:
	for br in BRIDGES:
		var loc := world_to_bridge_local(br, wx, wz)
		if absf(loc.x) <= float(br["width"]) * 0.5 + margin_x and absf(loc.y) <= float(br["length"]) * 0.5 + margin_z:
			return true
	return false


static func get_creek_distance(x: float, z: float) -> float:
	return _dist_to_polyline(Vector2(x, z), CREEK_PATH)


static func get_creek_factor(x: float, z: float) -> float:
	# 1.0 in deep stream center (<= 2.1m), fading across wet pebbled bank out to 3.7m
	var d := get_creek_distance(x, z)
	return 1.0 - smoothstep(2.0, 3.7, d)


static func get_road_factor(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var d_main := _dist_to_polyline(p, MAIN_ROAD)
	var d_glade := _dist_to_polyline(p, GLADE_ROAD)
	var d_forest := _dist_to_polyline(p, FOREST_TRAIL)
	var m_main := 1.0 - smoothstep(1.9, 3.5, d_main)
	var m_glade := (1.0 - smoothstep(1.2, 2.5, d_glade)) * 0.82
	var m_forest := (1.0 - smoothstep(1.1, 2.3, d_forest)) * 0.72
	# Keep Sunny Farm Garden soil zone grass-free with warm tilled dirt apron
	var d_farm := p.distance_to(FARM_GARDEN_CENTER)
	var m_farm := (1.0 - smoothstep(3.8, 5.4, d_farm)) * 0.78
	return clampf(maxf(maxf(m_main, m_farm), maxf(m_glade, m_forest)), 0.0, 1.0)


static func get_plaza_factor(x: float, z: float) -> float:
	# Pelican-Town style: winding 2.7m cobblestone lanes + compact pads ONLY (no giant stone slab!)
	var p := Vector2(x, z)
	if not is_in_town_rect(x, z, 6.0):
		return 0.0
	var best := 0.0
	for path in TOWN_PATHS:
		var dp := _dist_to_polyline(p, path)
		best = maxf(best, 1.0 - smoothstep(1.25, 2.05, dp))
	for pad in TOWN_PADS:
		var dc := p.distance_to(pad["center"] as Vector2)
		best = maxf(best, 1.0 - smoothstep(float(pad["inner"]), float(pad["outer"]), dc))
	# Don't paint cobblestone across the sunken riverbed
	var creek := get_creek_factor(x, z)
	return clampf(best * (1.0 - smoothstep(0.15, 0.55, creek)), 0.0, 1.0)


static func get_woodland_factor(x: float, z: float) -> float:
	var d := Vector2(x, z).distance_to(WOODLAND_CENTER)
	return 1.0 - smoothstep(16.0, 32.0, d)


static func get_town_rect_factor(x: float, z: float, margin: float = 0.0) -> float:
	# Smooth 0..1 mask covering the 90m x 80m Elvia Town plateau (x: 12..102, z: -100..-20)
	var dx := maxf(maxf((TOWN_MIN.x - margin) - x, x - (TOWN_MAX.x + margin)), 0.0)
	var dz := maxf(maxf((TOWN_MIN.y - margin) - z, z - (TOWN_MAX.y + margin)), 0.0)
	var dist_out := Vector2(dx, dz).length()
	return 1.0 - smoothstep(0.0, 8.5, dist_out)


static func is_in_town_rect(x: float, z: float, margin: float = 0.0) -> bool:
	return x >= TOWN_MIN.x - margin and x <= TOWN_MAX.x + margin and z >= TOWN_MIN.y - margin and z <= TOWN_MAX.y + margin


static func get_height(x: float, z: float) -> float:
	# Gentle rolling Ghibli sunlit slopes & cool valleys
	var h := sin(x * 0.065 + 0.4) * cos(z * 0.058 - 0.2) * 1.15
	h += sin(x * 0.13 - z * 0.11) * 0.36
	h += cos((x + z) * 0.038) * 0.52

	# Gently flatten wild country roads for natural pastoral walking
	var road := get_road_factor(x, z)
	h = lerpf(h, h * 0.55 + 0.15, road * 0.6)

	# Smoothly level the 90m x 80m Elvia Town plateau to TOWN_PLATEAU_Y (0.45m)
	var town_f := get_town_rect_factor(x, z, 0.0)
	h = lerpf(h, TOWN_PLATEAU_Y, town_f)

	# Gently flatten Bee Glade arena center so hedge jumping feels super clean
	var glade := 1.0 - smoothstep(10.0, 18.0, Vector2(x, z).distance_to(BEE_GLADE_CENTER))
	h = lerpf(h, 0.30, glade * 0.75)

	# Carve smooth riverbed along the NE -> SW town creek!
	var d_creek := get_creek_distance(x, z)
	var bed_carve := 1.0 - smoothstep(1.3, 4.1, d_creek)
	h -= bed_carve * 1.15

	return h


static func get_walk_height(x: float, z: float) -> float:
	# Single Source of Truth for grounded Player & NPC vertical placement (seamless over arch bridges!)
	var base_h := get_height(x, z)
	for br in BRIDGES:
		var loc := world_to_bridge_local(br, x, z)
		var half_w := float(br["width"]) * 0.5 + 0.18
		var half_l := float(br["length"]) * 0.5 + 0.12
		if absf(loc.x) <= half_w and absf(loc.y) <= half_l:
			return maxf(base_h, sample_bridge_arch_y(br, loc.y))
	return base_h


static func get_normal(x: float, z: float) -> Vector3:
	var eps := 0.35
	var hl := get_height(x - eps, z)
	var hr := get_height(x + eps, z)
	var hd := get_height(x, z - eps)
	var hu := get_height(x, z + eps)
	return Vector3(hl - hr, 2.0 * eps, hd - hu).normalized()


static func get_zone_name(x: float, z: float) -> String:
	if is_in_town_rect(x, z, 2.0):
		return "伊尔薇亚小镇"
	var p := Vector2(x, z)
	if p.distance_to(BEE_GLADE_CENTER) < 22.0 or (x > 10.0 and z > 6.0):
		return "篱笆野蜂林地"
	if p.distance_to(WOODLAND_CENTER) < 24.0 or (x < -12.0 and z < 14.0):
		return "幽绿林间小径"
	return "新手暖阳草甸"


static func is_in_town(x: float, z: float) -> bool:
	return is_in_town_rect(x, z, 1.0)


const HEIGHT_MIN := -4.0
const HEIGHT_RANGE := 8.0


static func generate_splat_texture(tex_size: int = 512) -> ImageTexture:
	# R = dirt road / farm apron, G = cobblestone paths & small pads, B = woodland shade, A = creek bed/bank
	var img := Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	for py in tex_size:
		var wz := WORLD_MIN.y + (float(py) / float(tex_size - 1)) * WORLD_SIZE
		for px in tex_size:
			var wx := WORLD_MIN.x + (float(px) / float(tex_size - 1)) * WORLD_SIZE
			var r := get_road_factor(wx, wz)
			var g := get_plaza_factor(wx, wz)
			var b := get_woodland_factor(wx, wz)
			var a := get_creek_factor(wx, wz)
			img.set_pixel(px, py, Color(r, g, b, a))
	return ImageTexture.create_from_image(img)


static func generate_height_texture(tex_size: int = 512) -> ImageTexture:
	# R = normalized height over [HEIGHT_MIN, HEIGHT_MIN + HEIGHT_RANGE], G/B = terrain normal XZ, A = manicured town lawn mask
	var img := Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	for py in tex_size:
		var wz := WORLD_MIN.y + (float(py) / float(tex_size - 1)) * WORLD_SIZE
		for px in tex_size:
			var wx := WORLD_MIN.x + (float(px) / float(tex_size - 1)) * WORLD_SIZE
			var h := get_height(wx, wz)
			var hn := clampf((h - HEIGHT_MIN) / HEIGHT_RANGE, 0.0, 1.0)
			var n := get_normal(wx, wz)
			var lawn := get_town_rect_factor(wx, wz, -2.0)
			img.set_pixel(px, py, Color(hn, n.x * 0.5 + 0.5, n.z * 0.5 + 0.5, lawn))
	return ImageTexture.create_from_image(img)
