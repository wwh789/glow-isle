class_name WorldOverlay
extends Control

## Screen-space projection layer drawing:
## - Enemy overhead Lv.X + HP bars
## - Signature Red Diamond '!' alert marker above alerted Wild Bees / Hornet Queen
## - Ground loot drop capsule nameplates (史莱姆黏液 x1, 野蜂的结晶 x1)
## - Floating damage numbers (enlarged gold on crit) & +XX 经验 / +X 金币 popups
## - Nearby Town NPC / Board / Campfire interaction prompt

var camera: Camera3D
var enemies: Array = []
var drops: Array = []
var near_interactable: Dictionary = {}

var _floaters: Array[Dictionary] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sync_viewport_size()
	get_viewport().size_changed.connect(_sync_viewport_size)


func _sync_viewport_size() -> void:
	size = get_viewport().get_visible_rect().size


func spawn_floating_text(world_pos: Vector3, text: String, color: Color, font_size: int = 16, life: float = 0.95) -> void:
	_floaters.append({
		"pos": world_pos + Vector3(randf_range(-0.3, 0.3), 0.2, randf_range(-0.2, 0.2)),
		"text": text,
		"color": color,
		"size": font_size,
		"age": 0.0,
		"life": life
	})


func update_overlay(delta: float, cam: Camera3D, enemy_list: Array, drop_list: Array, interact_info: Dictionary) -> void:
	camera = cam
	enemies = enemy_list
	drops = drop_list
	near_interactable = interact_info

	for i in range(_floaters.size() - 1, -1, -1):
		var f := _floaters[i]
		f["age"] = float(f["age"]) + delta
		f["pos"] = (f["pos"] as Vector3) + Vector3(0.0, delta * 1.45, 0.0)
		if float(f["age"]) >= float(f["life"]):
			_floaters.remove_at(i)

	queue_redraw()


func _draw() -> void:
	if camera == null:
		return
	var font := UiTheme.get_cjk_font()

	# 1. Enemy Overhead Lv + HP bar & Red Diamond '!' Alert Icon
	for e in enemies:
		if not is_instance_valid(e) or not e.alive:
			continue
		var wp: Vector3 = e.get_hud_anchor()
		if camera.is_position_behind(wp):
			continue
		var sp := camera.unproject_position(wp)
		if sp.x < -80 or sp.x > size.x + 80 or sp.y < -80 or sp.y > size.y + 80:
			continue

		var show_bar: bool = (e.hp < e.max_hp) or e.is_aggro or e.kind == "hornet_queen"
		if show_bar:
			var bw := 66.0 if e.kind == "hornet_queen" else 50.0
			var bh := 7.0
			var bx := sp.x - bw * 0.5
			var by := sp.y - 12.0
			var lv_str := "Lv.%d %s" % [int(e.enemy_level), String(e.display_name)]
			draw_string(font, Vector2(sp.x - 42.0, by - 5.0), lv_str, HORIZONTAL_ALIGNMENT_CENTER, 84.0, 11, Color("#1a1e1c"))
			draw_string(font, Vector2(sp.x - 43.0, by - 6.0), lv_str, HORIZONTAL_ALIGNMENT_CENTER, 84.0, 11, Color("#fff7df"))

			draw_rect(Rect2(bx - 1.0, by - 1.0, bw + 2.0, bh + 2.0), Color(0.1, 0.11, 0.12, 0.85))
			var ratio := clampf(float(e.hp) / maxf(1.0, float(e.max_hp)), 0.0, 1.0)
			draw_rect(Rect2(bx, by, bw * ratio, bh), Color("#e64b45"))

		# Signature Red Diamond '!' above newly alerted enemy!
		if float(e.alert_icon_timer) > 0.0:
			var pulse := 1.0 + sin(float(e.alert_icon_timer) * 14.0) * 0.08
			var dc := Vector2(sp.x, sp.y - 40.0)
			var r := 12.5 * pulse
			var diamond := PackedVector2Array([
				dc + Vector2(0, -r),
				dc + Vector2(r, 0),
				dc + Vector2(0, r),
				dc + Vector2(-r, 0)
			])
			draw_colored_polygon(diamond, Color("#e82c2c"))
			draw_polyline(diamond, Color("#fff6eb"), 2.0, true)
			draw_string(font, dc + Vector2(-5.0, 5.5), "!", HORIZONTAL_ALIGNMENT_CENTER, 10.0, 15, Color.WHITE)

	# 2. Ground Loot Drop Capsule Nameplates
	for d in drops:
		if not is_instance_valid(d) or d.collected:
			continue
		var wp: Vector3 = d.get_label_world_pos()
		if camera.is_position_behind(wp):
			continue
		var sp := camera.unproject_position(wp)
		if sp.x < -60 or sp.x > size.x + 60 or sp.y < -40 or sp.y > size.y + 40:
			continue

		var label: String = d.get_display_label()
		var item_info: Dictionary = GameState.ITEM_DB.get(d.item_id, {"color": Color("#ffe580")})
		var dot_col: Color = item_info.get("color", Color("#ffe580"))
		var text_w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var cap_w := text_w + 26.0
		var cap_h := 22.0
		var rect := Rect2(sp.x - cap_w * 0.5, sp.y - cap_h * 0.5, cap_w, cap_h)

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.12, 0.14, 0.80)
		sb.border_color = Color(dot_col.r, dot_col.g, dot_col.b, 0.72)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(11)
		draw_style_box(sb, rect)
		draw_circle(Vector2(rect.position.x + 10.0, rect.position.y + cap_h * 0.5), 4.0, dot_col)
		draw_string(font, Vector2(rect.position.x + 18.0, rect.position.y + 15.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#faf5e6"))

	# 3. Nearby Interactable Floating Prompt
	if not near_interactable.is_empty():
		var ip: Vector3 = (near_interactable["pos"] as Vector3) + Vector3(0.0, 2.35, 0.0)
		if not camera.is_position_behind(ip):
			var sp := camera.unproject_position(ip)
			var txt := "[右键 / Enter] %s · %s" % [String(near_interactable["name"]), String(near_interactable["prompt"])]
			var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			var rect := Rect2(sp.x - (tw + 24.0) * 0.5, sp.y - 14.0, tw + 24.0, 28.0)
			var sb := UiTheme.make_parchment_card(8, 4)
			draw_style_box(sb, rect)
			draw_string(font, Vector2(rect.position.x + 12.0, rect.position.y + 19.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#3a2b1a"))

	# 4. Floating Damage & XP/Gold Popups
	for f in _floaters:
		var wp: Vector3 = f["pos"]
		if camera.is_position_behind(wp):
			continue
		var sp := camera.unproject_position(wp)
		var ratio := float(f["age"]) / float(f["life"])
		var alpha := clampf(1.0 - maxf(0.0, (ratio - 0.55) / 0.45), 0.0, 1.0)
		var col: Color = f["color"]
		col.a = alpha
		var shadow_c := Color(0.08, 0.09, 0.1, alpha * 0.85)
		var fsize: int = int(f["size"])
		var txt: String = String(f["text"])
		draw_string(font, sp + Vector2(-48.0, 1.5), txt, HORIZONTAL_ALIGNMENT_CENTER, 96.0, fsize, shadow_c)
		draw_string(font, sp + Vector2(-49.0, 0.0), txt, HORIZONTAL_ALIGNMENT_CENTER, 96.0, fsize, col)
