class_name MinimapWidget
extends Control

## Circular Radar Minimap showing terrain biomes, country roads, 90x80m Pelican-Town
## cobblestone lanes, NE->SW creek, 2 arch bridges, live moving Town NPC markers,
## enemy dots, player directional arrow, and golden rim town waypoint indicator.

const MAP_RADIUS := 54.0
const VIEW_RANGE := 52.0

var player_pos: Vector3 = Vector3.ZERO
var player_dir: Vector3 = Vector3.FORWARD
var enemies_ref: Array = []
var npcs_ref: Array = []


func _ready() -> void:
	custom_minimum_size = Vector2(MAP_RADIUS * 2.0 + 10.0, MAP_RADIUS * 2.0 + 10.0)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _has_point(point: Vector2) -> bool:
	return point.distance_to(size * 0.5) <= MAP_RADIUS + 4.0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()


func update_radar(p_pos: Vector3, p_dir: Vector3, enemies: Array, town_npcs: Array = []) -> void:
	player_pos = p_pos
	player_dir = p_dir
	enemies_ref = enemies
	npcs_ref = town_npcs
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := MAP_RADIUS

	# Sleek muted dark olive circular frame
	draw_circle(c, r + 3.0, Color(0.14, 0.18, 0.15, 0.85))
	draw_circle(c, r + 1.2, Color(0.75, 0.78, 0.64, 0.55))
	draw_circle(c, r, Color("#496e52"))

	var to_radar := func(wx: float, wz: float) -> Vector2:
		var rel := Vector2(wx - player_pos.x, wz - player_pos.z) / VIEW_RANGE
		return c + rel * r

	draw_circle(c, r * 0.76, Color(0.45, 0.62, 0.42, 0.55))

	var wood_p: Vector2 = to_radar.call(WorldMath.WOODLAND_CENTER.x, WorldMath.WOODLAND_CENTER.y)
	_draw_clipped_circle(c, r, wood_p, 22.0 / VIEW_RANGE * r, Color(0.14, 0.25, 0.18, 0.62))

	var glade_p: Vector2 = to_radar.call(WorldMath.BEE_GLADE_CENTER.x, WorldMath.BEE_GLADE_CENTER.y)
	_draw_clipped_circle(c, r, glade_p, 16.0 / VIEW_RANGE * r, Color(0.68, 0.75, 0.40, 0.42))

	# Country dirt roads
	_draw_clipped_polyline(c, r, WorldMath.MAIN_ROAD, to_radar, Color(0.84, 0.79, 0.62, 0.78), 3.0)
	_draw_clipped_polyline(c, r, WorldMath.GLADE_ROAD, to_radar, Color(0.80, 0.75, 0.58, 0.65), 2.0)
	_draw_clipped_polyline(c, r, WorldMath.FOREST_TRAIL, to_radar, Color(0.72, 0.68, 0.52, 0.55), 1.8)

	# Pelican-Town winding cobblestone lanes & sparkling NE -> SW creek!
	for tpath in WorldMath.TOWN_PATHS:
		_draw_clipped_polyline(c, r, tpath, to_radar, Color(0.88, 0.84, 0.72, 0.85), 2.2)
	_draw_clipped_polyline(c, r, WorldMath.CREEK_PATH, to_radar, Color(0.32, 0.76, 0.88, 0.92), 3.6)

	# 2 Wood-Stone Arch Bridges on radar
	for br in WorldMath.BRIDGES:
		var bc: Vector2 = br["center"]
		var bp: Vector2 = to_radar.call(bc.x, bc.y)
		if bp.distance_to(c) <= r - 4.0:
			draw_circle(bp, 3.2, Color("#a87846"))
			draw_arc(bp, 3.2, 0.0, TAU, 10, Color("#4a321a"), 1.0)

	# Elvia Town Center gold star or golden rim arrow when outside radar
	var town_p: Vector2 = to_radar.call(WorldMath.TOWN_CENTER.x, WorldMath.TOWN_CENTER.y)
	var town_off := town_p - c
	if town_off.length() > r - 7.0:
		var edge_dir := town_off.normalized()
		var edge_p := c + edge_dir * (r - 6.0)
		var perp := Vector2(-edge_dir.y, edge_dir.x)
		var tri := PackedVector2Array([
			edge_p + edge_dir * 6.0,
			edge_p - edge_dir * 4.0 + perp * 4.5,
			edge_p - edge_dir * 4.0 - perp * 4.5
		])
		draw_colored_polygon(tri, Color("#ffd84d"))
		draw_polyline(tri, Color("#5c3f18"), 1.5, true)

	# Dynamic Live Town NPC Dots bound directly to TownNpcAgent.global_position!
	for npc in npcs_ref:
		if not is_instance_valid(npc):
			continue
		var np3: Vector3 = npc.global_position
		var np2: Vector2 = to_radar.call(np3.x, np3.z)
		if np2.distance_to(c) <= r - 4.0:
			var col: Color = npc.map_color
			draw_circle(np2, 4.2, Color("#241c14"))
			draw_circle(np2, 3.2, col)
			draw_circle(np2, 1.2, Color("#fffaf0"))

	# Enemy red dots
	for e in enemies_ref:
		if not is_instance_valid(e) or not e.alive:
			continue
		var ep: Vector2 = to_radar.call(e.position.x, e.position.z)
		if ep.distance_to(c) <= r - 4.0:
			var dot_r := 4.4 if e.kind == "hornet_queen" else 3.0
			var col := Color("#ff3b30") if e.is_aggro else Color("#e35d52")
			draw_circle(ep, dot_r + 1.0, Color("#2b1210"))
			draw_circle(ep, dot_r, col)

	# Player crisp white directional arrow at center
	var fd := Vector2(player_dir.x, player_dir.z)
	if fd.length_squared() < 0.001:
		fd = Vector2(0, -1)
	else:
		fd = fd.normalized()
	var side := Vector2(-fd.y, fd.x)
	var arrow := PackedVector2Array([
		c + fd * 7.5,
		c - fd * 5.0 + side * 5.0,
		c - fd * 2.5,
		c - fd * 5.0 - side * 5.0
	])
	draw_colored_polygon(arrow, Color("#ffffff"))
	draw_polyline(arrow, Color("#24332a"), 1.6, true)

	# Cardinal N indicator
	draw_string(UiTheme.get_cjk_font(), c + Vector2(-4.5, -r + 13.0), "N", HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color("#fff8dc"))


func _draw_clipped_circle(center: Vector2, rad: float, pos: Vector2, cr: float, col: Color) -> void:
	if pos.distance_to(center) < rad + cr * 0.6:
		var clamped := center + (pos - center).limit_length(maxf(0.0, rad - cr * 0.4))
		draw_circle(clamped, minf(cr, rad * 0.65), col)


func _draw_clipped_polyline(center: Vector2, rad: float, pts: Array, to_radar: Callable, col: Color, width: float) -> void:
	for i in range(pts.size() - 1):
		var a: Vector2 = to_radar.call((pts[i] as Vector2).x, (pts[i] as Vector2).y)
		var b: Vector2 = to_radar.call((pts[i + 1] as Vector2).x, (pts[i + 1] as Vector2).y)
		if a.distance_to(center) > rad + 22.0 and b.distance_to(center) > rad + 22.0:
			continue
		var ca := center + (a - center).limit_length(rad - 2.0)
		var cb := center + (b - center).limit_length(rad - 2.0)
		if ca.distance_to(cb) > 1.0:
			draw_line(ca, cb, col, width, true)
