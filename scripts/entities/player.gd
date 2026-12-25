class_name PlayerController
extends CharacterBody3D

## True 3D Ghibli Cel-Shaded Ranger Hero:
## - Decoupled 360° WASD movement + independent mouse ground aiming (fluid kiting!)
## - Parabolic Z/Y jump directly over flower hedges (Layer 5 mask clearance + ground shadow shrink)
## - 4 Swappable 3D weapons/tools (1: Sword, 2: Wind Bow, 3: Axe, 4: Pickaxe)
## - Right-Click Charged Wind Shot, Shift Sprint Dash, and Q/E/G/R Talent Skills!

signal interacted_requested
signal hero_damaged(amount: int)

const BASE_SPEED := 7.6
const GRAVITY := 26.0
const BASE_JUMP_VEL := 10.6
const HEDGE_LAYER_BIT := 1 << 4 # Layer 5 = JumpableHedge

var aim_dir: Vector3 = Vector3(0.0, 0.0, 1.0)
var aim_world_pos: Vector3 = Vector3.ZERO
var jump_height: float = 0.0

var _jump_vel: float = 0.0
var _was_airborne: bool = false
var _invuln_timer: float = 0.0
var _attack_cd: float = 0.0
var _sprint_cd: float = 0.0
var _sprint_timer: float = 0.0
var _backflip_vel: Vector3 = Vector3.ZERO
var _backflip_timer: float = 0.0
var _footstep_timer: float = 0.0
var _swing_timer: float = 0.0
var _charge_time: float = 0.0
var _is_charging: bool = false
var _heal_aura_timer: float = 0.0
var _heal_tick_timer: float = 0.0
var _walk_phase: float = 0.0

# Articulated full-body combat & tool animation state
var _action_kind: String = ""
var _action_time: float = 0.0
var _action_dur: float = 0.0
var _sword_combo: int = 0
var _bow_draw: float = 0.0
var _bow_recoil: float = 0.0
var _bow_aim_hold: float = 0.0
var _quick_draw_timer: float = 0.0
var _pending_quick_shot: float = 0.0
var _pending_vfx: Array[Dictionary] = []
var _land_squash: float = 0.0
var _world_attack_held: bool = false
var _world_charge_held: bool = false
var _world_charge_just_pressed: bool = false
var capture_freeze: bool = false

var _visual: Node3D
var _shadow: MeshInstance3D
var _torso: Node3D
var _head_root: Node3D
var _left_leg: Node3D
var _right_leg: Node3D
var _left_arm: Node3D
var _right_arm: Node3D
var _scarf_tail: Node3D
var _charge_ring: MeshInstance3D
var _bow_upper_limb: Node3D
var _bow_lower_limb: Node3D
var _bow_string_top: MeshInstance3D
var _bow_string_bot: MeshInstance3D
var _nocked_arrow: Node3D
var _nocked_tip_mat: StandardMaterial3D
var _weapon_meshes: Dictionary = {}
var _flash_mats: Array[ShaderMaterial] = []

var _vfx: VfxSpawner
var _world: WorldBuilder
var _spawn_arrow_cb: Callable
var _enemies_provider: Callable
var _spawn_drop_cb: Callable


func _ready() -> void:
	collision_layer = 1 << 1 # Layer 2 = Player
	collision_mask = (1 << 3) | HEDGE_LAYER_BIT # SolidObstacle + JumpableHedge
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.4
	col.shape = cap
	col.position.y = 0.72
	add_child(col)

	_build_3d_hero_model()
	GameState.weapon_changed.connect(_on_weapon_changed)
	_on_weapon_changed(GameState.active_slot)


func bind_systems(
	world: WorldBuilder,
	vfx: VfxSpawner,
	spawn_arrow_cb: Callable,
	enemies_provider: Callable,
	spawn_drop_cb: Callable
) -> void:
	_world = world
	_vfx = vfx
	_spawn_arrow_cb = spawn_arrow_cb
	_enemies_provider = enemies_provider
	_spawn_drop_cb = spawn_drop_cb


func _build_3d_hero_model() -> void:
	_shadow = StyleFactory.make_drop_shadow(0.54, 0.44)
	add_child(_shadow)

	_visual = Node3D.new()
	add_child(_visual)

	# Palette matching reference Elvia hero: deep forest-emerald hair/cap + warm chestnut tunic
	var skin_mat := StyleFactory.make_cel_mat(Color("#f4cfb0"), 0.16)
	var face_mat := StyleFactory.make_textured_cel_mat(StyleFactory.get_hero_face_texture())
	var hair_mat := StyleFactory.make_cel_mat(Color("#2a5440"), 0.22)
	var cap_mat := StyleFactory.make_cel_mat(Color("#36664c"), 0.24)
	var tunic_mat := StyleFactory.make_cel_mat(Color("#995833"), 0.24)
	var vest_mat := StyleFactory.make_cel_mat(Color("#663c24"), 0.16)
	var cream_mat := StyleFactory.make_cel_mat(Color("#f2e6cb"), 0.18)
	var scarf_mat := StyleFactory.make_cel_mat(Color("#b84b36"), 0.22)
	var pants_mat := StyleFactory.make_cel_mat(Color("#474238"), 0.14)
	var boot_mat := StyleFactory.make_cel_mat(Color("#5c3a22"), 0.14)
	var leather_mat := StyleFactory.make_cel_mat(Color("#4f321e"), 0.16)
	var gold_mat := StyleFactory.make_cel_mat(Color("#ebc454"), 0.35, 0.35)
	_flash_mats.append_array([skin_mat, hair_mat, cap_mat, tunic_mat, vest_mat, cream_mat, scarf_mat, pants_mat, boot_mat])

	# Smooth rounded 3D Legs
	_left_leg = _make_leg(-0.14, pants_mat, boot_mat)
	_right_leg = _make_leg(0.14, pants_mat, boot_mat)
	_visual.add_child(_left_leg)
	_visual.add_child(_right_leg)

	# Smooth sculpted 3D Torso
	_torso = Node3D.new()
	_torso.position.y = 0.50
	_visual.add_child(_torso)

	var skirt := CylinderMesh.new()
	skirt.top_radius = 0.22; skirt.bottom_radius = 0.31; skirt.height = 0.24; skirt.radial_segments = 12
	StyleFactory.add_mesh(_torso, skirt, tunic_mat, Vector3(0, 0.08, 0))
	var chest := CapsuleMesh.new()
	chest.radius = 0.22; chest.height = 0.54; chest.radial_segments = 12; chest.rings = 6
	StyleFactory.add_mesh(_torso, chest, tunic_mat, Vector3(0, 0.36, 0), Vector3.ZERO, Vector3(1.04, 1.0, 0.88))
	# Soft rounded shoulder mantle & leather belt
	var mantle := SphereMesh.new()
	mantle.radius = 0.27; mantle.height = 0.24; mantle.radial_segments = 12; mantle.rings = 6
	StyleFactory.add_mesh(_torso, mantle, vest_mat, Vector3(0, 0.52, 0), Vector3.ZERO, Vector3(1.12, 0.72, 0.92))
	var belt := CylinderMesh.new()
	belt.top_radius = 0.245; belt.bottom_radius = 0.255; belt.height = 0.08; belt.radial_segments = 12
	StyleFactory.add_mesh(_torso, belt, leather_mat, Vector3(0, 0.19, 0))
	var buckle := SphereMesh.new()
	buckle.radius = 0.06; buckle.height = 0.10; buckle.radial_segments = 8; buckle.rings = 4
	StyleFactory.add_mesh(_torso, buckle, gold_mat, Vector3(0, 0.19, 0.24))

	# Compact traveler cloak tail & collar
	var collar := CylinderMesh.new()
	collar.top_radius = 0.20; collar.bottom_radius = 0.24; collar.height = 0.10; collar.radial_segments = 12
	StyleFactory.add_mesh(_torso, collar, cream_mat, Vector3(0, 0.60, 0))
	_scarf_tail = Node3D.new()
	_scarf_tail.position = Vector3(0, 0.54, -0.20)
	var tail_m := CapsuleMesh.new()
	tail_m.radius = 0.07; tail_m.height = 0.38; tail_m.radial_segments = 8; tail_m.rings = 4
	StyleFactory.add_mesh(_scarf_tail, tail_m, scarf_mat, Vector3(0, -0.16, -0.07), Vector3(24, 0, -5), Vector3(1.3, 1.0, 0.45))
	_torso.add_child(_scarf_tail)

	# Compact leather backpack & angled arrow quiver on back (-Z)
	var pack := CapsuleMesh.new()
	pack.radius = 0.14; pack.height = 0.34; pack.radial_segments = 10; pack.rings = 4
	StyleFactory.add_mesh(_torso, pack, vest_mat, Vector3(0.05, 0.34, -0.22), Vector3(0, 0, 0), Vector3(1.15, 1.0, 0.72))
	var quiv := CylinderMesh.new()
	quiv.top_radius = 0.085; quiv.bottom_radius = 0.07; quiv.height = 0.52; quiv.radial_segments = 8
	StyleFactory.add_mesh(_torso, quiv, leather_mat, Vector3(-0.14, 0.40, -0.25), Vector3(10, 0, 26))
	var fletch := SphereMesh.new()
	fletch.radius = 0.065; fletch.height = 0.14; fletch.radial_segments = 6; fletch.rings = 4
	StyleFactory.add_mesh(_torso, fletch, cream_mat, Vector3(-0.25, 0.68, -0.22), Vector3(10, 20, 26))

	# Smooth Articulated Arms
	_left_arm = _make_arm(-0.29, tunic_mat, skin_mat)
	_right_arm = _make_arm(0.29, tunic_mat, skin_mat)
	_torso.add_child(_left_arm)
	_torso.add_child(_right_arm)

	# Build 4 Swappable 3D Weapons attached to hands
	_build_weapons(leather_mat, gold_mat)

	# Smooth Chibi Head + Sculpted Layered Forest-Green Hair & Soft Ranger Cap
	_head_root = Node3D.new()
	_head_root.position = Vector3(0, 0.70, 0)
	_torso.add_child(_head_root)
	var head_root := _head_root

	var head := SphereMesh.new()
	head.radius = 0.27; head.height = 0.52; head.radial_segments = 14; head.rings = 8
	StyleFactory.add_mesh(head_root, head, skin_mat, Vector3(0, 0.18, 0))
	var face_q := QuadMesh.new()
	face_q.size = Vector2(0.32, 0.32)
	StyleFactory.add_mesh(head_root, face_q, face_mat, Vector3(0, 0.17, 0.258), Vector3.ZERO, Vector3.ONE, false)

	# Layered tousled forest-emerald hair tufts wrapping crown & back of head
	var hair_main := SphereMesh.new()
	hair_main.radius = 0.30; hair_main.height = 0.52; hair_main.radial_segments = 14; hair_main.rings = 8
	StyleFactory.add_mesh(head_root, hair_main, hair_mat, Vector3(0, 0.23, -0.05), Vector3.ZERO, Vector3(1.04, 0.96, 1.04))
	var tuft := SphereMesh.new()
	tuft.radius = 0.14; tuft.height = 0.24; tuft.radial_segments = 8; tuft.rings = 5
	StyleFactory.add_mesh(head_root, tuft, hair_mat, Vector3(-0.22, 0.18, 0.08), Vector3(0, 0, 18))
	StyleFactory.add_mesh(head_root, tuft, hair_mat, Vector3(0.22, 0.18, 0.08), Vector3(0, 0, -18))
	StyleFactory.add_mesh(head_root, tuft, hair_mat, Vector3(0.0, 0.16, -0.24), Vector3(-20, 0, 0), Vector3(1.25, 1.0, 0.9))

	# Soft sculpted ranger beret/hood cap (smooth dome silhouette matching reference!)
	var cap := SphereMesh.new()
	cap.radius = 0.31; cap.height = 0.36; cap.radial_segments = 14; cap.rings = 7
	StyleFactory.add_mesh(head_root, cap, cap_mat, Vector3(0, 0.33, -0.05), Vector3(-14, 0, 0), Vector3(1.08, 0.84, 1.12))
	var cap_tail := CapsuleMesh.new()
	cap_tail.radius = 0.10; cap_tail.height = 0.28; cap_tail.radial_segments = 8; cap_tail.rings = 4
	StyleFactory.add_mesh(head_root, cap_tail, cap_mat, Vector3(0.02, 0.30, -0.28), Vector3(58, 0, 12))

	# Glowing bow charge indicator ring under hero feet
	_charge_ring = MeshInstance3D.new()
	var cr_mesh := TorusMesh.new()
	cr_mesh.inner_radius = 0.62; cr_mesh.outer_radius = 0.74; cr_mesh.rings = 20; cr_mesh.ring_segments = 5
	_charge_ring.mesh = cr_mesh
	var cr_mat := StandardMaterial3D.new()
	cr_mat.albedo_color = Color("#e0ff78")
	cr_mat.emission_enabled = true
	cr_mat.emission = Color("#d2ff59")
	cr_mat.emission_energy_multiplier = 2.0
	cr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_charge_ring.material_override = cr_mat
	_charge_ring.position.y = 0.12
	_charge_ring.visible = false
	_charge_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_charge_ring)


func _make_leg(x_off: float, pants_mat: Material, boot_mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(x_off, 0.50, 0)
	var thigh := CapsuleMesh.new()
	thigh.radius = 0.088; thigh.height = 0.32; thigh.radial_segments = 10; thigh.rings = 4
	StyleFactory.add_mesh(pivot, thigh, pants_mat, Vector3(0, -0.16, 0))
	var boot := CapsuleMesh.new()
	boot.radius = 0.095; boot.height = 0.24; boot.radial_segments = 10; boot.rings = 4
	StyleFactory.add_mesh(pivot, boot, boot_mat, Vector3(0, -0.39, 0.03), Vector3(82, 0, 0), Vector3(0.95, 1.0, 0.92))
	return pivot


func _make_arm(x_off: float, sleeve_mat: Material, skin_mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(x_off, 0.50, 0)
	var sleeve := CapsuleMesh.new()
	sleeve.radius = 0.078; sleeve.height = 0.34; sleeve.radial_segments = 10; sleeve.rings = 4
	StyleFactory.add_mesh(pivot, sleeve, sleeve_mat, Vector3(0, -0.17, 0))
	var hand := SphereMesh.new()
	hand.radius = 0.076; hand.height = 0.15; hand.radial_segments = 10; hand.rings = 5
	StyleFactory.add_mesh(pivot, hand, skin_mat, Vector3(0, -0.35, 0.02))
	return pivot


func _build_weapons(wood_mat: Material, gold_mat: Material) -> void:
	var steel_mat := StyleFactory.make_cel_mat(Color("#dce8f5"), 0.48, 0.28)
	var dark_steel := StyleFactory.make_cel_mat(Color("#7d8b9e"), 0.32, 0.38)
	var bow_wood := StyleFactory.make_cel_mat(Color("#9e6b3b"), 0.24)
	var ruby_mat := StyleFactory.make_cel_mat(Color("#d94343"), 0.45, 0.25)
	var string_mat := StandardMaterial3D.new()
	string_mat.albedo_color = Color("#f6ffd6")
	string_mat.emission_enabled = true
	string_mat.emission = Color("#d8ff7a")
	string_mat.emission_energy_multiplier = 1.4
	string_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Slot 1: Refined Silver-Edge Iron Sword (Right hand — natural fighter angle so horizontal slash extends cleanly forward!)
	var sword := Node3D.new()
	sword.position = Vector3(0, -0.35, 0.04)
	sword.rotation_degrees = Vector3(148, 0, -6)
	var pommel := SphereMesh.new(); pommel.radius = 0.055; pommel.height = 0.11; pommel.radial_segments = 8
	StyleFactory.add_mesh(sword, pommel, ruby_mat, Vector3(0, -0.10, 0))
	var hilt := CylinderMesh.new(); hilt.top_radius = 0.032; hilt.bottom_radius = 0.036; hilt.height = 0.26; hilt.radial_segments = 8
	StyleFactory.add_mesh(sword, hilt, wood_mat, Vector3(0, 0.05, 0))
	var guard := BoxMesh.new(); guard.size = Vector3(0.34, 0.068, 0.095)
	StyleFactory.add_mesh(sword, guard, gold_mat, Vector3(0, 0.20, 0))
	var blade := BoxMesh.new(); blade.size = Vector3(0.125, 0.72, 0.040)
	StyleFactory.add_mesh(sword, blade, steel_mat, Vector3(0, 0.58, 0))
	var fuller := BoxMesh.new(); fuller.size = Vector3(0.036, 0.56, 0.046)
	StyleFactory.add_mesh(sword, fuller, dark_steel, Vector3(0, 0.54, 0))
	var tip := PrismMesh.new(); tip.size = Vector3(0.125, 0.24, 0.040)
	StyleFactory.add_mesh(sword, tip, steel_mat, Vector3(0, 1.06, 0))
	_right_arm.add_child(sword)
	_weapon_meshes[1] = sword

	# Slot 2: Articulated Wind Recurve Bow (Left hand) with flexing limbs, dynamic V-string & glowing nocked arrow!
	var bow := Node3D.new()
	bow.position = Vector3(0.0, -0.36, 0.05)
	bow.rotation_degrees = Vector3(90, 0, 0)

	var grip := CylinderMesh.new(); grip.top_radius = 0.045; grip.bottom_radius = 0.045; grip.height = 0.24; grip.radial_segments = 8
	StyleFactory.add_mesh(bow, grip, gold_mat, Vector3(0, 0, 0.02))

	# Upper flexible bow limb
	_bow_upper_limb = Node3D.new()
	_bow_upper_limb.position = Vector3(0, 0.10, 0.0)
	var limb_seg := CapsuleMesh.new(); limb_seg.radius = 0.038; limb_seg.height = 0.56; limb_seg.radial_segments = 8
	var tip_cap := SphereMesh.new(); tip_cap.radius = 0.042; tip_cap.height = 0.09
	StyleFactory.add_mesh(_bow_upper_limb, limb_seg, bow_wood, Vector3(0, 0.24, -0.09), Vector3(-24, 0, 0))
	StyleFactory.add_mesh(_bow_upper_limb, tip_cap, gold_mat, Vector3(0, 0.49, -0.21))
	bow.add_child(_bow_upper_limb)

	# Lower flexible bow limb
	_bow_lower_limb = Node3D.new()
	_bow_lower_limb.position = Vector3(0, -0.10, 0.0)
	StyleFactory.add_mesh(_bow_lower_limb, limb_seg, bow_wood, Vector3(0, -0.24, -0.09), Vector3(24, 0, 0))
	StyleFactory.add_mesh(_bow_lower_limb, tip_cap, gold_mat, Vector3(0, -0.49, -0.21))
	bow.add_child(_bow_lower_limb)

	# Dynamic 2-segment V-bowstring (vertices smoothly stretch backward when drawing!)
	var seg_cyl := CylinderMesh.new(); seg_cyl.top_radius = 0.015; seg_cyl.bottom_radius = 0.015; seg_cyl.height = 1.0; seg_cyl.radial_segments = 6
	_bow_string_top = StyleFactory.add_mesh(bow, seg_cyl, string_mat, Vector3(0, 0.29, -0.21), Vector3.ZERO, Vector3(1, 0.58, 1), false)
	_bow_string_bot = StyleFactory.add_mesh(bow, seg_cyl, string_mat, Vector3(0, -0.29, -0.21), Vector3.ZERO, Vector3(1, 0.58, 1), false)

	# Glowing Wind Arrow visibly nocked on the bowstring during draw & charge!
	_nocked_arrow = Node3D.new()
	var shaft := CylinderMesh.new(); shaft.top_radius = 0.020; shaft.bottom_radius = 0.020; shaft.height = 0.98; shaft.radial_segments = 6
	var shaft_mat := StandardMaterial3D.new()
	shaft_mat.albedo_color = Color("#e8ffa8")
	shaft_mat.emission_enabled = true
	shaft_mat.emission = Color("#baff5c")
	shaft_mat.emission_energy_multiplier = 1.8
	shaft_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	StyleFactory.add_mesh(_nocked_arrow, shaft, shaft_mat, Vector3(0, 0, 0.48), Vector3(90, 0, 0), Vector3.ONE, false)
	_nocked_tip_mat = StandardMaterial3D.new()
	_nocked_tip_mat.albedo_color = Color("#fff699")
	_nocked_tip_mat.emission_enabled = true
	_nocked_tip_mat.emission = Color("#d8ff66")
	_nocked_tip_mat.emission_energy_multiplier = 2.6
	_nocked_tip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var a_tip := CylinderMesh.new(); a_tip.top_radius = 0.0; a_tip.bottom_radius = 0.072; a_tip.height = 0.22; a_tip.radial_segments = 5
	StyleFactory.add_mesh(_nocked_arrow, a_tip, _nocked_tip_mat, Vector3(0, 0, 1.03), Vector3(90, 0, 0), Vector3.ONE, false)
	var fletch := BoxMesh.new(); fletch.size = Vector3(0.13, 0.015, 0.17)
	StyleFactory.add_mesh(_nocked_arrow, fletch, string_mat, Vector3(0, 0, 0.06), Vector3.ZERO, Vector3.ONE, false)
	StyleFactory.add_mesh(_nocked_arrow, fletch, string_mat, Vector3(0, 0, 0.06), Vector3(0, 0, 90), Vector3.ONE, false)
	_nocked_arrow.visible = false
	bow.add_child(_nocked_arrow)

	_left_arm.add_child(bow)
	_weapon_meshes[2] = bow

	# Slot 3: Curved Crescent Forester Axe (Right hand — blade faces forward/down during overhead chop!)
	var axe := Node3D.new()
	axe.position = Vector3(0, -0.35, 0.04)
	axe.rotation_degrees = Vector3(145, 0, 0)
	var a_handle := CylinderMesh.new(); a_handle.top_radius = 0.034; a_handle.bottom_radius = 0.040; a_handle.height = 0.94; a_handle.radial_segments = 8
	StyleFactory.add_mesh(axe, a_handle, wood_mat, Vector3(0, 0.39, 0))
	var a_collar := BoxMesh.new(); a_collar.size = Vector3(0.10, 0.18, 0.13)
	StyleFactory.add_mesh(axe, a_collar, dark_steel, Vector3(0, 0.78, 0.0))
	var a_blade := BoxMesh.new(); a_blade.size = Vector3(0.060, 0.34, 0.30)
	StyleFactory.add_mesh(axe, a_blade, steel_mat, Vector3(0, 0.78, 0.17))
	var a_edge := PrismMesh.new(); a_edge.size = Vector3(0.36, 0.12, 0.048)
	StyleFactory.add_mesh(axe, a_edge, steel_mat, Vector3(0, 0.78, 0.36), Vector3(0, 90, -90))
	_right_arm.add_child(axe)
	_weapon_meshes[3] = axe

	# Slot 4: Sculpted Curved Miner's Pickaxe (Right hand — prongs arc forward & down on overhead slam!)
	var pick := Node3D.new()
	pick.position = Vector3(0, -0.35, 0.04)
	pick.rotation_degrees = Vector3(145, 0, 0)
	StyleFactory.add_mesh(pick, a_handle, wood_mat, Vector3(0, 0.39, 0))
	var p_hub := BoxMesh.new(); p_hub.size = Vector3(0.12, 0.15, 0.14)
	StyleFactory.add_mesh(pick, p_hub, dark_steel, Vector3(0, 0.80, 0))
	var p_prong := CylinderMesh.new(); p_prong.top_radius = 0.014; p_prong.bottom_radius = 0.056; p_prong.height = 0.42; p_prong.radial_segments = 6
	StyleFactory.add_mesh(pick, p_prong, steel_mat, Vector3(0, 0.75, 0.21), Vector3(108, 0, 0))
	StyleFactory.add_mesh(pick, p_prong, steel_mat, Vector3(0, 0.75, -0.21), Vector3(-108, 0, 0))
	_right_arm.add_child(pick)
	_weapon_meshes[4] = pick

	_update_bow_visual(0.0, 0.0, false)


func _on_weapon_changed(slot: int) -> void:
	_pending_vfx.clear()
	for k in _weapon_meshes.keys():
		(_weapon_meshes[k] as Node3D).visible = (int(k) == slot)
	if slot != 2:
		_is_charging = false
		_charge_ring.visible = false
		_bow_draw = 0.0
		_bow_recoil = 0.0
		_bow_aim_hold = 0.0
		_quick_draw_timer = 0.0
		_update_bow_visual(0.0, 0.0, false)


func _update_bow_visual(draw_t: float, recoil_t: float, show_arrow: bool) -> void:
	if _bow_upper_limb == null:
		return
	var flex := draw_t * 0.28 - recoil_t * 0.09
	_bow_upper_limb.rotation.x = -flex
	_bow_lower_limb.rotation.x = flex

	var tip_y := 0.59 - draw_t * 0.05
	var tip_z := -0.21 - draw_t * 0.11
	var twang := sin(recoil_t * 42.0) * recoil_t * 0.055
	var nock_z := -0.21 - draw_t * 0.45 + twang
	var top_pt := Vector3(0.0, tip_y, tip_z)
	var bot_pt := Vector3(0.0, -tip_y, tip_z)
	var nock_pt := Vector3(0.0, 0.0, nock_z)

	_place_string_segment(_bow_string_top, top_pt, nock_pt)
	_place_string_segment(_bow_string_bot, bot_pt, nock_pt)

	_nocked_arrow.visible = show_arrow
	if show_arrow:
		_nocked_arrow.position = Vector3(0.0, 0.0, nock_z)
		var glow_col := Color("#cfff66").lerp(Color("#ffe24d"), clampf(draw_t, 0.0, 1.0))
		_nocked_tip_mat.emission = glow_col
		_nocked_tip_mat.emission_energy_multiplier = lerpf(1.7, 4.0, draw_t)


func _place_string_segment(seg: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var diff := b - a
	var seg_len := maxf(0.02, diff.length())
	seg.position = (a + b) * 0.5
	seg.scale = Vector3(1.0, seg_len, 1.0)
	# Segment lies in YZ plane (x == 0), CylinderMesh runs along local Y
	seg.rotation = Vector3(atan2(diff.z, diff.y), 0.0, 0.0)


func update_aim(cam: Camera3D, mouse_pos: Vector2) -> void:
	var ray_orig := cam.project_ray_origin(mouse_pos)
	var ray_dir := cam.project_ray_normal(mouse_pos)
	var ground_plane := Plane(Vector3.UP, position.y + 0.6)
	var hit: Variant = ground_plane.intersects_ray(ray_orig, ray_dir)
	if hit != null:
		aim_world_pos = hit as Vector3
		var d := Vector3(aim_world_pos.x - position.x, 0.0, aim_world_pos.z - position.z)
		if d.length_squared() > 0.002:
			aim_dir = d.normalized()


func set_world_attack_held(held: bool) -> void:
	_world_attack_held = held


func trigger_world_charge_press() -> void:
	_world_charge_just_pressed = true
	_world_charge_held = true


func set_world_charge_held(held: bool) -> void:
	_world_charge_held = held
	if not held:
		_world_charge_just_pressed = false


func cancel_combat_inputs() -> void:
	_world_attack_held = false
	_world_charge_held = false
	_world_charge_just_pressed = false
	_is_charging = false
	_charge_time = 0.0
	_pending_quick_shot = 0.0
	if _charge_ring != null:
		_charge_ring.visible = false


func take_enemy_hit(damage: float, push_dir: Vector3) -> void:
	if _invuln_timer > 0.0:
		return
	_invuln_timer = 0.85
	var dead := GameState.take_damage(damage)
	AudioSynth.play_hit_bee()
	hero_damaged.emit(roundi(damage))

	for m in _flash_mats:
		m.set_shader_parameter("hit_flash", 1.0)
	_backflip_vel = push_dir * 7.0
	_backflip_timer = 0.14

	if dead:
		# Respawn gently at Elvia Town campfire / starting meadow with full HP!
		GameState.hp = float(GameState.get_max_hp())
		GameState.mp = float(GameState.get_max_mp())
		GameState.stats_changed.emit()
		var respawn_xz := Vector2(50.0, -60.5) if GameState.completed_quests.has("visit_town") else WorldMath.START_POS
		position = Vector3(respawn_xz.x, WorldMath.get_walk_height(respawn_xz.x, respawn_xz.y), respawn_xz.y)
		jump_height = 0.0
		_jump_vel = 0.0
		GameState.toast_requested.emit("重整旗鼓！", "已在安全地点恢复全部生命与法力", Color(0.96, 0.72, 0.45))


func _start_action(kind: String, duration: float) -> void:
	_action_kind = kind
	_action_time = 0.0
	_action_dur = duration
	_swing_timer = duration


func _queue_vfx(delay: float, fn: Callable) -> void:
	if delay <= 0.0:
		if fn.is_valid():
			fn.call()
		return
	_pending_vfx.append({"delay": delay, "fn": fn})


func step_player(delta: float, input_blocked: bool) -> void:
	if capture_freeze:
		return
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_sprint_cd = maxf(0.0, _sprint_cd - delta)
	_sprint_timer = maxf(0.0, _sprint_timer - delta)
	_backflip_timer = maxf(0.0, _backflip_timer - delta)
	_swing_timer = maxf(0.0, _swing_timer - delta)
	_bow_recoil = maxf(0.0, _bow_recoil - delta * 5.2)
	_bow_aim_hold = maxf(0.0, _bow_aim_hold - delta)
	_quick_draw_timer = maxf(0.0, _quick_draw_timer - delta)
	_land_squash = maxf(0.0, _land_squash - delta * 5.5)

	# Fire animation-synced melee slash crescents & ground cleavage impacts on exact swing frames!
	for i in range(_pending_vfx.size() - 1, -1, -1):
		var ev := _pending_vfx[i]
		ev["delay"] = float(ev["delay"]) - delta
		if float(ev["delay"]) <= 0.0:
			var cb: Callable = ev["fn"]
			_pending_vfx.remove_at(i)
			if cb.is_valid():
				cb.call()

	# Complete snappy quick-shot bow draw anticipation -> release wind arrow!
	if _pending_quick_shot > 0.0:
		_pending_quick_shot -= delta
		if _pending_quick_shot <= 0.0:
			_pending_quick_shot = 0.0
			if GameState.active_slot == 2:
				_release_quick_arrow()

	if _action_kind != "":
		_action_time += delta
		if _action_time >= _action_dur:
			_action_kind = ""
			_action_time = 0.0

	if _invuln_timer > 0.0:
		_invuln_timer = maxf(0.0, _invuln_timer - delta)
		if _invuln_timer <= 0.7:
			for m in _flash_mats:
				m.set_shader_parameter("hit_flash", 0.0)

	# Nature Heal aura tick (Skill G: 5s duration, 9 HP/sec + soft knockback pulse!)
	if _heal_aura_timer > 0.0:
		_heal_aura_timer -= delta
		_heal_tick_timer -= delta
		if _heal_tick_timer <= 0.0:
			_heal_tick_timer = 1.0
			GameState.heal_hp(9.0)
			if _vfx != null:
				_vfx.spawn_heal_aura(position, 2.7)
				_vfx.spawn_burst(position + Vector3(0, 0.8, 0), Color("#90f79e"), 6, 2.4, 1.5, 0.7)
			if _enemies_provider.is_valid():
				for e in _enemies_provider.call():
					if is_instance_valid(e) and e.alive:
						var dv := Vector3(e.position.x - position.x, 0.0, e.position.z - position.z)
						if dv.length() < 3.4:
							e.take_hit(4.0, dv.normalized() * 6.0, false)

	var move_vec := Vector3.ZERO
	if not input_blocked:
		var ix := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
		var iz := Input.get_action_strength("move_down") - Input.get_action_strength("move_up")
		move_vec = Vector3(ix, 0.0, iz)
		if move_vec.length_squared() > 1.0:
			move_vec = move_vec.normalized()

		# Jump (Space) — parabolic arc capable of jumping directly over flower hedges!
		if Input.is_action_just_pressed("jump") and jump_height <= 0.02:
			_jump_vel = BASE_JUMP_VEL * GameState.get_jump_mult()
			jump_height = 0.03
			_was_airborne = true
			AudioSynth.play_jump()
			if _vfx != null:
				_vfx.spawn_dust(position, 6)

		# Sprint dash (Shift)
		if Input.is_action_just_pressed("sprint") and _sprint_cd <= 0.0 and move_vec.length_squared() > 0.01:
			_sprint_timer = 0.22
			_sprint_cd = 1.55
			AudioSynth.play_jump()
			if _vfx != null:
				_vfx.spawn_dust(position, 8)

		# Hotbar weapon switch (1~4)
		if Input.is_action_just_pressed("slot_1"): GameState.set_active_slot(1)
		elif Input.is_action_just_pressed("slot_2"): GameState.set_active_slot(2)
		elif Input.is_action_just_pressed("slot_3"): GameState.set_active_slot(3)
		elif Input.is_action_just_pressed("slot_4"): GameState.set_active_slot(4)

		# Quick potion (F)
		if Input.is_action_just_pressed("use_potion"):
			GameState.use_red_potion()

		# Interact (Enter / T)
		if Input.is_action_just_pressed("interact"):
			interacted_requested.emit()

		# Active Talent Skills (Q / E / G / R — Q & R adapt per equipped weapon!)
		if Input.is_action_just_pressed("skill_q"):
			_cast_skill_q()
		if Input.is_action_just_pressed("skill_e"):
			_cast_skill_e()
		if Input.is_action_just_pressed("skill_g"):
			_cast_nature_heal()
		if Input.is_action_just_pressed("skill_r"):
			_cast_skill_r()

		# Safety reset if physical mouse button was released outside viewport focus
		if _world_attack_held and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_world_attack_held = false
		if _world_charge_held and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_world_charge_held = false

		# Left-click continuous/tap primary attack (gated via _unhandled_input so HUD/modals never shoot!)
		if _world_attack_held and not _is_charging and _attack_cd <= 0.0 and _pending_quick_shot <= 0.0:
			_perform_primary_attack()

		# Right-click: either interact near NPC/Board/Campfire OR Charged Wind Shot!
		if _world_charge_just_pressed:
			_world_charge_just_pressed = false
			var near_npc := _world.get_nearest_interactable(position, 3.6) if _world != null else {}
			if not near_npc.is_empty():
				_world_charge_held = false
				interacted_requested.emit()
			elif GameState.active_slot == 2:
				_pending_quick_shot = 0.0
				_is_charging = true
				_charge_time = 0.0
		if _is_charging:
			if _world_charge_held and GameState.active_slot == 2:
				_charge_time = minf(0.75, _charge_time + delta)
				_charge_ring.visible = true
				var f := clampf(_charge_time / 0.65, 0.15, 1.0)
				_charge_ring.scale = Vector3.ONE * lerpf(1.4, 0.72, f)
				_charge_ring.rotation.y += delta * 4.5
			else:
				_release_charged_shot()
	else:
		cancel_combat_inputs()

	# Parabolic jump height simulation + seamless Layer 5 (JumpableHedge) clearance!
	if jump_height > 0.0 or _jump_vel > 0.0:
		_jump_vel -= GRAVITY * delta
		jump_height += _jump_vel * delta
		if jump_height <= 0.0:
			jump_height = 0.0
			_jump_vel = 0.0
			if _was_airborne:
				_was_airborne = false
				_land_squash = 1.0
				AudioSynth.play_land()
				if _vfx != null:
					_vfx.spawn_dust(position, 5)
				if GameState.has_talent("nimble_leap"):
					GameState.restore_mp(3.0)

	# Clear hedge collision while airborne above 0.36m so player leaps cleanly over hedges!
	if jump_height > 0.36:
		collision_mask = 1 << 3
	else:
		collision_mask = (1 << 3) | HEDGE_LAYER_BIT

	# Calculate horizontal velocity (decoupled from aim direction!)
	var spd := BASE_SPEED * GameState.get_move_speed_mult()
	if _is_charging or _pending_quick_shot > 0.0 or (not input_blocked and _world_attack_held and GameState.active_slot == 2):
		spd *= GameState.get_draw_move_penalty()
	if _sprint_timer > 0.0:
		spd *= 1.95
	if jump_height > 0.05 and GameState.has_talent("nimble_leap"):
		spd *= 1.12

	var horiz := move_vec * spd
	if _backflip_timer > 0.0:
		horiz += _backflip_vel

	velocity = Vector3(horiz.x, 0.0, horiz.z)
	move_and_slide()
	position.x = clampf(position.x, WorldMath.PLAYABLE_MIN.x, WorldMath.PLAYABLE_MAX.x)
	position.z = clampf(position.z, WorldMath.PLAYABLE_MIN.y, WorldMath.PLAYABLE_MAX.y)
	position.y = WorldMath.get_walk_height(position.x, position.z)

	# Visual elevation, landing squash/stretch & grounded shrinking elliptical shadow
	_visual.position.y = jump_height
	if jump_height > 0.08:
		var stretch := clampf(_jump_vel * 0.012, -0.06, 0.12)
		_visual.scale = Vector3(1.0 - stretch * 0.45, 1.0 + stretch, 1.0 - stretch * 0.45)
	elif _land_squash > 0.01:
		var sq := sin(_land_squash * PI) * 0.16
		_visual.scale = Vector3(1.0 + sq * 0.65, 1.0 - sq, 1.0 + sq * 0.65)
	else:
		_visual.scale = Vector3.ONE

	var sh_scale := clampf(1.0 - jump_height * 0.16, 0.48, 1.0)
	_shadow.scale = Vector3(sh_scale, 1.0, sh_scale)

	# Smoothly face mouse aim while shooting/charging/attacking, or face movement direction while exploring
	var attacking_or_aiming := _is_charging or _pending_quick_shot > 0.0 or _bow_aim_hold > 0.0 or _swing_timer > 0.0 or (not input_blocked and _world_attack_held)
	var look_dir := aim_dir if attacking_or_aiming else (move_vec if move_vec.length_squared() > 0.01 else aim_dir)
	var target_yaw := atan2(look_dir.x, look_dir.z)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, minf(1.0, delta * 18.0))

	# Footstep grass rustle + full-body limb/weapon animation
	var moving := move_vec.length_squared() > 0.02
	if moving and jump_height <= 0.02:
		_footstep_timer -= delta
		if _footstep_timer <= 0.0:
			_footstep_timer = 0.28 if _sprint_timer <= 0.0 else 0.16
			AudioSynth.play_footstep()
			if _vfx != null and randf() < 0.45:
				_vfx.spawn_burst(position + Vector3(0, 0.1, 0), Color("#b9d66b"), 2, 1.6, 5.5, 0.55)

	_animate_limbs(delta, moving, not input_blocked and _world_attack_held)


func _animate_limbs(delta: float, moving: bool, attack_held: bool) -> void:
	var blend := minf(1.0, delta * 22.0)

	# 1. Legs, Torso bob & Cloak tail
	if jump_height > 0.08:
		_left_leg.rotation.x = lerpf(_left_leg.rotation.x, 0.55 if _jump_vel > 0.0 else -0.25, blend)
		_right_leg.rotation.x = lerpf(_right_leg.rotation.x, -0.42 if _jump_vel > 0.0 else 0.35, blend)
		_scarf_tail.rotation.x = 0.72
	elif moving:
		_walk_phase += delta * (15.5 if _sprint_timer > 0.0 else 11.5)
		var sw := sin(_walk_phase) * 0.68
		_left_leg.rotation.x = sw
		_right_leg.rotation.x = -sw
		_torso.position.y = 0.50 + absf(cos(_walk_phase)) * 0.055
		_scarf_tail.rotation.x = (0.85 if _sprint_timer > 0.0 else 0.55) + sin(_walk_phase * 2.0) * 0.16
	else:
		_walk_phase += delta * 2.4
		_left_leg.rotation.x = lerpf(_left_leg.rotation.x, 0.0, minf(1.0, delta * 10.0))
		_right_leg.rotation.x = lerpf(_right_leg.rotation.x, 0.0, minf(1.0, delta * 10.0))
		_torso.position.y = 0.50 + sin(_walk_phase) * 0.018
		_scarf_tail.rotation.x = 0.25 + sin(_walk_phase) * 0.08

	# Default target poses (will be overridden by active weapon / combat action!)
	var t_rot := Vector3(0.22 if _sprint_timer > 0.0 else (0.06 if moving else 0.0), 0.0, 0.0)
	if _backflip_timer > 0.0:
		t_rot.x = -0.45
	var h_rot := Vector3.ZERO
	var l_rot := Vector3(-sin(_walk_phase) * (0.52 if moving else 0.05), 0.0, 0.08)
	var r_rot := Vector3(sin(_walk_phase) * (0.52 if moving else 0.05), 0.0, -0.08)
	var l_pos := Vector3(-0.29, 0.50, 0.0)
	var r_pos := Vector3(0.29, 0.50, 0.0)

	# 2. Active Full-Body Weapon / Skill Animations!
	var show_nocked := false
	var target_draw := 0.0

	if _action_kind == "cast_heal":
		var u := clampf(_action_time / maxf(0.01, _action_dur), 0.0, 1.0)
		var lift := sin(u * PI)
		t_rot = Vector3(-0.14 * lift, 0.0, 0.0)
		l_rot = Vector3(lerpf(-0.4, -2.35, lift), 0.0, 0.65 * lift)
		r_rot = Vector3(lerpf(-0.4, -2.35, lift), 0.0, -0.65 * lift)
	elif _action_kind == "whirlwind":
		var u := clampf(_action_time / maxf(0.01, _action_dur), 0.0, 1.0)
		var spin := u * TAU * 1.5
		t_rot = Vector3(0.18, spin, 0.0)
		h_rot = Vector3(0.0, -sin(u * PI) * 0.25, 0.0)
		r_rot = Vector3(-1.48, -0.35, -1.25)
		l_rot = Vector3(-1.25, 0.45, 1.10)
	elif _action_kind == "axe_cleave_heavy":
		var u := clampf(_action_time / maxf(0.01, _action_dur), 0.0, 1.0)
		if u < 0.30:
			var k := u / 0.30
			t_rot = Vector3(-0.30 * k, 0.72 * k, 0.08 * k)
			h_rot = Vector3(0.0, -0.52 * k, 0.0)
			r_rot = Vector3(lerpf(-0.92, -2.85, k), 0.45 * k, -0.38 * k)
			l_rot = Vector3(lerpf(-0.30, -1.95, k), -0.52 * k, 0.34 * k)
		elif u < 0.62:
			var k := 1.0 - pow(1.0 - ((u - 0.30) / 0.32), 3.0)
			t_rot = Vector3(lerpf(-0.30, 0.44, k), lerpf(0.72, -0.68, k), lerpf(0.08, -0.10, k))
			r_rot = Vector3(lerpf(-2.85, -0.42, k), lerpf(0.45, -0.82, k), lerpf(-0.38, 0.28, k))
			l_rot = Vector3(lerpf(-1.95, -0.25, k), lerpf(-0.52, 0.35, k), 0.24)
		else:
			var k := (u - 0.62) / 0.38
			t_rot = Vector3(lerpf(0.44, 0.0, k), lerpf(-0.68, 0.0, k), lerpf(-0.10, 0.0, k))
			r_rot = Vector3(lerpf(-0.42, -0.92, k), lerpf(-0.82, 0.08, k), lerpf(0.28, -0.14, k))
			l_rot = Vector3(lerpf(-0.25, -0.18, k), 0.0, 0.12)
	elif _action_kind == "pick_slam_heavy":
		var u := clampf(_action_time / maxf(0.01, _action_dur), 0.0, 1.0)
		if u < 0.32:
			var k := u / 0.32
			t_rot = Vector3(-0.34 * k, 0.10 * k, 0.0)
			r_rot = Vector3(lerpf(-0.92, -2.92, k), -0.24 * k, 0.16 * k)
			l_rot = Vector3(lerpf(-0.30, -2.72, k), 0.38 * k, -0.24 * k)
		elif u < 0.62:
			var k := 1.0 - pow(1.0 - ((u - 0.32) / 0.30), 3.0)
			t_rot = Vector3(lerpf(-0.34, 0.56, k), lerpf(0.10, -0.08, k), 0.0)
			r_rot = Vector3(lerpf(-2.92, -0.22, k), -0.14, 0.06)
			l_rot = Vector3(lerpf(-2.72, -0.45, k), 0.22, -0.08)
		else:
			var k := (u - 0.62) / 0.38
			t_rot = Vector3(lerpf(0.56, 0.0, k), lerpf(-0.08, 0.0, k), 0.0)
			r_rot = Vector3(lerpf(-0.22, -0.92, k), 0.06, -0.12)
			l_rot = Vector3(lerpf(-0.45, -0.18, k), 0.0, 0.10)
	elif GameState.active_slot == 2:
		# === WIND BOW: True Side-On Archer Stance, Elastic String Draw & Release Recoil! ===
		var drawing_quick := _quick_draw_timer > 0.0 and _bow_recoil < 0.35
		var in_archer_stance := _is_charging or _pending_quick_shot > 0.0 or _bow_aim_hold > 0.0 or _bow_recoil > 0.01 or attack_held
		if _is_charging:
			target_draw = clampf(_charge_time / 0.58, 0.16, 1.0)
			show_nocked = true
		elif _pending_quick_shot > 0.0:
			# Snappy 90ms draw anticipation before firing every left-click shot!
			var p_prog := 1.0 - clampf(_pending_quick_shot / 0.09, 0.0, 1.0)
			target_draw = lerpf(0.32, 0.94, p_prog)
			show_nocked = true
		elif drawing_quick:
			# After crisp release recoil, right hand visibly nocks & draws next arrow!
			var q_prog := 1.0 - clampf(_quick_draw_timer / 0.24, 0.0, 1.0)
			target_draw = lerpf(0.06, 0.88 if attack_held else 0.34, q_prog)
			show_nocked = attack_held or q_prog > 0.25
		else:
			target_draw = 0.0
			show_nocked = false

		_bow_draw = lerpf(_bow_draw, target_draw, minf(1.0, delta * 28.0))

		if in_archer_stance:
			# Turn torso sideways (+0.72 rad) so left bow arm leads forward and right arm draws across chest to cheek!
			var stance_twist := 0.72 + _bow_draw * 0.12 - _bow_recoil * 0.10
			t_rot = Vector3(-0.06 * _bow_draw + _bow_recoil * 0.08, stance_twist, 0.0)
			h_rot = Vector3(0.0, -stance_twist * 0.94, 0.0)

			# Extended bow arm locked straight toward target (+Z), crisp kick on release!
			l_rot = Vector3(-1.56 - _bow_recoil * 0.22, -stance_twist * 0.92, 0.06)
			l_pos = Vector3(-0.25, 0.54, 0.08)

			# Drawing hand reaches INWARD across torso (yaw -1.25 -> -1.78) right onto the V-bowstring nock point!
			var pull := _bow_draw
			var rec := _bow_recoil
			r_rot = Vector3(
				-1.54 - rec * 0.14,
				lerpf(-1.26, -1.78, pull) - rec * 0.38,
				lerpf(0.08, -0.18, pull)
			)
			r_pos = Vector3(
				lerpf(0.20, 0.28, pull),
				lerpf(0.53, 0.56, pull),
				lerpf(0.06, -0.09 - rec * 0.10, pull)
			)
		else:
			# Relaxed pastoral ranger bow-carry stance while jogging or standing idle
			var bob := sin(_walk_phase) * (0.28 if moving else 0.04)
			l_rot = Vector3(-0.82 - bob * 0.5, -0.18, 0.16)
			r_rot = Vector3(-0.35 + bob, 0.12, -0.14)
	elif _action_kind == "sword_a" or _action_kind == "sword_b":
		# === IRON SWORD: Snappy 2-Hit Alternating Horizontal Combo Slash! ===
		var u := clampf(_action_time / maxf(0.01, _action_dur), 0.0, 1.0)
		var dir_sign := 1.0 if _action_kind == "sword_a" else -1.0
		if u < 0.22:
			# Anticipation coil open to swinging side
			var k := u / 0.22
			t_rot = Vector3(-0.10 * k, 0.68 * dir_sign * k, 0.0)
			h_rot = Vector3(0.0, -0.52 * dir_sign * k, 0.0)
			r_rot = Vector3(lerpf(-0.82, -1.52, k), 1.15 * dir_sign * k, -0.35 * dir_sign * k)
			l_rot = Vector3(-0.65 * k, -0.35 * dir_sign * k, 0.30)
		elif u < 0.58:
			# Explosive wide horizontal cleave sweeping cleanly across front + forward lunge!
			var k := 1.0 - pow(1.0 - ((u - 0.22) / 0.36), 3.0)
			var twist := lerpf(0.68, -0.82, k) * dir_sign
			t_rot = Vector3(lerpf(-0.10, 0.22, k), twist, 0.0)
			h_rot = Vector3(0.0, -twist * 0.78, 0.0)
			r_rot = Vector3(
				-1.52,
				lerpf(1.15, -1.32, k) * dir_sign,
				lerpf(-0.35, 0.25, k) * dir_sign
			)
			l_rot = Vector3(lerpf(-0.65, 0.42, k), 0.45 * dir_sign * k, 0.36)
		else:
			# Smooth follow-through recovery to combat ready
			var k := (u - 0.58) / 0.42
			t_rot = Vector3(lerpf(0.22, 0.0, k), lerpf(-0.82 * dir_sign, 0.0, k), 0.0)
			h_rot = Vector3(0.0, lerpf(0.62 * dir_sign, 0.0, k), 0.0)
			r_rot = Vector3(lerpf(-1.52, -0.82, k), lerpf(-1.32 * dir_sign, 0.14, k), lerpf(0.25 * dir_sign, -0.18, k))
			l_rot = Vector3(lerpf(0.42, -0.22, k), 0.0, 0.14)
	elif _action_kind == "axe_chop":
		# === FORESTER AXE: Heavy High-Shoulder Diagonal Woodchop! ===
		var u := clampf(_action_time / maxf(0.01, _action_dur), 0.0, 1.0)
		if u < 0.32:
			var k := u / 0.32
			t_rot = Vector3(-0.22 * k, 0.55 * k, 0.06 * k)
			h_rot = Vector3(0.0, -0.42 * k, 0.0)
			r_rot = Vector3(lerpf(-0.92, -2.62, k), 0.36 * k, -0.34 * k)
			l_rot = Vector3(lerpf(-0.30, -1.55, k), -0.45 * k, 0.32 * k)
		elif u < 0.60:
			var k := 1.0 - pow(1.0 - ((u - 0.32) / 0.28), 3.0)
			t_rot = Vector3(lerpf(-0.22, 0.34, k), lerpf(0.55, -0.52, k), lerpf(0.06, -0.08, k))
			h_rot = Vector3(0.0, lerpf(-0.42, 0.38, k), 0.0)
			r_rot = Vector3(lerpf(-2.62, -0.58, k), lerpf(0.36, -0.68, k), lerpf(-0.34, 0.22, k))
			l_rot = Vector3(lerpf(-1.55, -0.32, k), lerpf(-0.45, 0.25, k), 0.24)
		else:
			var k := (u - 0.60) / 0.40
			t_rot = Vector3(lerpf(0.34, 0.0, k), lerpf(-0.52, 0.0, k), lerpf(-0.08, 0.0, k))
			r_rot = Vector3(lerpf(-0.58, -0.92, k), lerpf(-0.68, 0.08, k), lerpf(0.22, -0.14, k))
			l_rot = Vector3(lerpf(-0.32, -0.18, k), 0.0, 0.12)
	elif _action_kind == "pick_strike":
		# === MINER'S PICKAXE: Dramatic Two-Hand Overhead Mining Slam! ===
		var u := clampf(_action_time / maxf(0.01, _action_dur), 0.0, 1.0)
		if u < 0.36:
			var k := u / 0.36
			t_rot = Vector3(-0.26 * k, 0.12 * k, 0.0)
			r_rot = Vector3(lerpf(-0.92, -2.75, k), -0.22 * k, 0.14 * k)
			l_rot = Vector3(lerpf(-0.30, -2.45, k), 0.36 * k, -0.22 * k)
		elif u < 0.62:
			var k := 1.0 - pow(1.0 - ((u - 0.36) / 0.26), 3.0)
			t_rot = Vector3(lerpf(-0.26, 0.40, k), lerpf(0.12, -0.10, k), 0.0)
			r_rot = Vector3(lerpf(-2.75, -0.42, k), -0.16, 0.06)
			l_rot = Vector3(lerpf(-2.45, -0.68, k), 0.26, -0.08)
		else:
			var k := (u - 0.62) / 0.38
			t_rot = Vector3(lerpf(0.40, 0.0, k), lerpf(-0.10, 0.0, k), 0.0)
			r_rot = Vector3(lerpf(-0.42, -0.92, k), 0.06, -0.12)
			l_rot = Vector3(lerpf(-0.68, -0.18, k), 0.0, 0.10)
	else:
		# Distinct ready/idle weapon stances for Sword / Axe / Pickaxe
		var sw := sin(_walk_phase) * (0.42 if moving else 0.04)
		if GameState.active_slot == 1:
			r_rot = Vector3(-0.82 + sw * 0.45, 0.14, -0.18)
			l_rot = Vector3(-0.22 - sw * 0.75, 0.0, 0.14)
		else:
			# Axe / Pickaxe carried ready at waist-forward angle
			r_rot = Vector3(-0.92 + sw * 0.40, 0.08, -0.14)
			l_rot = Vector3(-0.18 - sw * 0.80, 0.0, 0.12)

	# Smoothly apply joint transforms
	_torso.rotation = _torso.rotation.lerp(t_rot, blend)
	if _head_root != null:
		_head_root.rotation = _head_root.rotation.lerp(h_rot, blend)
	_left_arm.rotation = _left_arm.rotation.lerp(l_rot, blend)
	_right_arm.rotation = _right_arm.rotation.lerp(r_rot, blend)
	_left_arm.position = _left_arm.position.lerp(l_pos, blend)
	_right_arm.position = _right_arm.position.lerp(r_pos, blend)

	if GameState.active_slot == 2:
		_update_bow_visual(_bow_draw, _bow_recoil, show_nocked)


func _release_quick_arrow() -> void:
	_attack_cd = 0.28
	_bow_aim_hold = 0.78
	_bow_recoil = 1.05
	_bow_draw = 0.0
	_quick_draw_timer = 0.24
	var base_dmg := float(GameState.get_base_atk()) * randf_range(0.95, 1.12)
	var crit := randf() < 0.16
	if crit:
		base_dmg *= 1.55
	_fire_arrow(aim_dir, base_dmg, 5.2, 30.0, 1, 0.0, crit, Color("#d8ff6e"), 1.0)
	AudioSynth.play_bow_shoot(false)


func _perform_primary_attack() -> void:
	if GameState.active_slot == 2:
		# Snappy 90ms visible bow-draw anticipation before releasing wind arrow!
		if _bow_draw >= 0.72:
			_release_quick_arrow()
		else:
			_pending_quick_shot = 0.09
			_bow_aim_hold = 0.78
			_attack_cd = 0.34
		return

	# Distinct Melee / Tool Action Animation & Motion-Synced Curved VFX per Slot!
	var atk_elem := GameState.get_weapon_element()
	if GameState.active_slot == 1:
		_attack_cd = GameState.get_sword_cd()
		var is_forehand := (_sword_combo == 0)
		var slash_kind := "sword_a" if is_forehand else "sword_b"
		_sword_combo = 1 - _sword_combo
		_start_action(slash_kind, 0.28 if GameState.has_talent("keen_edge") else 0.32)
		AudioSynth.play_sword_swing()
		var dir_snap := aim_dir
		var arc_mode := "horiz_r2l" if is_forehand else "horiz_l2r"
		var arc_col := GameState.get_weapon_fx_color(1, Color("#4ad8ff") if is_forehand else Color("#7ef2cc"))
		_queue_vfx(0.055, func() -> void:
			if _vfx != null:
				_vfx.spawn_slash_arc(position + Vector3(0.0, jump_height + 0.96, 0.0), dir_snap, arc_col, 2.05, false, arc_mode)
		)
	elif GameState.active_slot == 3:
		_attack_cd = 0.42
		_start_action("axe_chop", 0.38)
		AudioSynth.play_sword_swing()
		var dir_snap := aim_dir
		var arc_col := GameState.get_weapon_fx_color(3, Color("#ff8c1a"))
		var imp_col := GameState.get_weapon_fx_color(3, Color("#ffa62b"))
		_queue_vfx(0.115, func() -> void:
			if _vfx != null:
				_vfx.spawn_slash_arc(position + Vector3(0.0, jump_height + 1.06, 0.0), dir_snap, arc_col, 1.78, false, "diag_chop")
		)
		_queue_vfx(0.175, func() -> void:
			if _vfx != null:
				_vfx.spawn_ground_impact(position + dir_snap * 1.42, dir_snap, imp_col, 1.32, false)
		)
	else:
		_attack_cd = 0.44
		_start_action("pick_strike", 0.40)
		AudioSynth.play_sword_swing()
		var dir_snap := aim_dir
		var arc_col := GameState.get_weapon_fx_color(4, Color("#ffaa1a"))
		var imp_col := GameState.get_weapon_fx_color(4, Color("#ffb229"))
		_queue_vfx(0.135, func() -> void:
			if _vfx != null:
				_vfx.spawn_slash_arc(position + Vector3(0.0, jump_height + 1.08, 0.0), dir_snap, arc_col, 1.80, false, "vert_slam")
		)
		_queue_vfx(0.195, func() -> void:
			if _vfx != null:
				_vfx.spawn_ground_impact(position + dir_snap * 1.42, dir_snap, imp_col, 1.40, false)
		)

	var hit_center := position + aim_dir * 1.45
	if _enemies_provider.is_valid():
		var base_dmg := float(GameState.get_base_atk())
		if GameState.active_slot == 1:
			base_dmg *= 1.2
		elif GameState.active_slot == 3:
			base_dmg *= 0.92 * GameState.get_axe_damage_mult()
		else:
			base_dmg *= 0.90 * GameState.get_pick_damage_mult()
		var crit_chance := GameState.get_sword_crit_chance() if GameState.active_slot == 1 else 0.18
		var slow_sec := 1.2 if (GameState.active_slot == 4 and GameState.has_talent("ore_prospector")) else 0.0

		for e in _enemies_provider.call():
			if is_instance_valid(e) and e.alive:
				var d := Vector2(e.position.x - hit_center.x, e.position.z - hit_center.z).length()
				if d <= float(e.hit_radius) + 1.55:
					var crit := randf() < crit_chance
					e.take_hit(base_dmg * (1.55 if crit else 1.0), aim_dir * 8.5, crit, slow_sec, atk_elem)
					if GameState.active_slot == 1 and GameState.has_talent("keen_edge"):
						GameState.restore_mp(3.0)
					elif GameState.active_slot == 3 and not e.alive and GameState.has_talent("lumberjack_vigor"):
						GameState.heal_hp(6.0)
						if _vfx != null:
							_vfx.spawn_burst(position + Vector3(0, 0.9, 0), Color("#80f294"), 6, 2.2, 2.5, 0.65)

	# Check gatherable resource nodes (berry bushes, branches, iron ore!)
	if _world != null and (GameState.active_slot == 3 or GameState.active_slot == 4 or GameState.active_slot == 1):
		var res := _world.hit_gather_node(hit_center, 2.0, GameState.active_slot)
		_handle_gather_result(res)


func _handle_gather_result(res: Dictionary) -> void:
	if not bool(res.get("hit", false)):
		return
	AudioSynth.play_hit_bee()
	var spark_col := Color("#ffd278") if GameState.active_slot == 4 else Color("#d4e675")
	if _vfx != null:
		_vfx.spawn_burst((res["pos"] as Vector3) + Vector3(0, 0.6, 0), spark_col, 8, 3.6)
	if bool(res.get("destroyed", false)) and _spawn_drop_cb.is_valid():
		var cnt := maxi(1, int(res.get("count", 1)))
		_spawn_drop_cb.call(res["pos"], String(res["item"]), cnt)
		var extra_id := String(res.get("extra_item", ""))
		if extra_id != "":
			_spawn_drop_cb.call((res["pos"] as Vector3) + Vector3(0.45, 0.0, 0.25), extra_id, 1)


func _release_charged_shot() -> void:
	var ratio := clampf(_charge_time / 0.65, 0.0, 1.0)
	_is_charging = false
	_charge_time = 0.0
	_charge_ring.visible = false
	if ratio < 0.25:
		_perform_primary_attack()
		return
	_attack_cd = 0.42
	_bow_aim_hold = 0.85
	_bow_recoil = 1.35
	_bow_draw = 0.0
	_quick_draw_timer = 0.24
	var dmg := float(GameState.get_base_atk()) * lerpf(1.25, 1.85, ratio)
	var crit := ratio >= 0.95 or randf() < 0.25
	if crit:
		dmg *= 1.45
	_fire_arrow(aim_dir, dmg, 10.5, 34.0, 2, 0.0, crit, Color("#ffe866"), 1.35)
	AudioSynth.play_bow_shoot(true)


func _cast_skill_q() -> void:
	match GameState.active_slot:
		1: _cast_whirlwind_slash()
		2: _cast_multishot()
		3: _cast_timber_cleave()
		4: _cast_earth_shatter()


func _cast_skill_e() -> void:
	_cast_backflip_shot()


func _cast_skill_r() -> void:
	match GameState.active_slot:
		1: _cast_sword_wave()
		2: _cast_piercing_sun()
		3: _cast_throwing_axe()
		4: _cast_meteor_strike()


func _cast_whirlwind_slash() -> void:
	if not GameState.can_cast_skill("Q", 12.0):
		if not GameState.is_skill_unlocked("Q"):
			GameState.toast_requested.emit("技能未解锁：旋风圆舞斩 (Q)", "按 N 打开天赋树解锁「铁剑 · 剑术」分支", Color(0.55, 0.82, 1.0))
		return
	GameState.consume_skill("Q", 12.0, 5.0)
	_start_action("whirlwind", 0.44)
	AudioSynth.play_whirlwind()
	var atk_elem := GameState.get_weapon_element(1)
	var fx_col := GameState.get_weapon_fx_color(1, Color("#2ecbff"))
	if _vfx != null:
		_vfx.spawn_whirlwind_slash(position, 3.3, fx_col, 0.44)
		_vfx.spawn_burst(position + Vector3(0.0, 0.9, 0.0), fx_col.lerp(Color.WHITE, 0.35), 10, 4.6, 4.0, 0.72)
	if _enemies_provider.is_valid():
		var dmg := float(GameState.get_base_atk()) * 1.55
		for e in _enemies_provider.call():
			if is_instance_valid(e) and e.alive:
				var dv := Vector3(e.position.x - position.x, 0.0, e.position.z - position.z)
				if dv.length() <= float(e.hit_radius) + 3.4:
					var push := dv.normalized() if dv.length_squared() > 0.01 else aim_dir
					var crit := randf() < GameState.get_sword_crit_chance()
					e.take_hit(dmg * (1.5 if crit else 1.0), push * 10.5, crit, 0.0, atk_elem)
					if GameState.has_talent("keen_edge"):
						GameState.restore_mp(3.0)


func _cast_sword_wave() -> void:
	if not GameState.can_cast_skill("R", 22.0):
		if not GameState.is_skill_unlocked("R"):
			GameState.toast_requested.emit("技能未解锁：裂风剑气 (R)", "按 N 打开天赋树解锁「铁剑 · 剑术」终极天赋", Color(0.55, 0.82, 1.0))
		return
	GameState.consume_skill("R", 22.0, 10.0)
	_start_action("sword_a", 0.34)
	AudioSynth.play_whirlwind()
	var dir_snap := aim_dir
	var fx_col := GameState.get_weapon_fx_color(1, Color("#38dcff"))
	_queue_vfx(0.055, func() -> void:
		if _vfx != null:
			_vfx.spawn_slash_arc(position + Vector3(0.0, jump_height + 0.96, 0.0), dir_snap, fx_col, 2.15, false, "horiz_r2l")
	)
	var dmg := float(GameState.get_base_atk()) * 2.2
	_fire_arrow(aim_dir, dmg, 12.0, 26.0, 6, 0.0, true, Color("#7ef2ff"), 1.0, "sword_wave", null)


func _cast_timber_cleave() -> void:
	if not GameState.can_cast_skill("Q", 12.0):
		if not GameState.is_skill_unlocked("Q"):
			GameState.toast_requested.emit("技能未解锁：裂木重劈 (Q)", "按 N 打开天赋树解锁「手斧 · 狂林」分支", Color(0.98, 0.72, 0.42))
		return
	GameState.consume_skill("Q", 12.0, 5.5)
	_start_action("axe_cleave_heavy", 0.44)
	_backflip_vel = aim_dir * 7.5
	_backflip_timer = 0.14
	AudioSynth.play_sword_swing()
	var dir_snap := aim_dir
	var atk_elem := GameState.get_weapon_element(3)
	var slash_col := GameState.get_weapon_fx_color(3, Color("#ff5214"))
	var imp_col := GameState.get_weapon_fx_color(3, Color("#ff7a1f"))
	var hit_center := position + aim_dir * 1.9
	_queue_vfx(0.125, func() -> void:
		if _vfx != null:
			_vfx.spawn_slash_arc(position + Vector3(0.0, jump_height + 1.12, 0.0), dir_snap, slash_col, 2.28, false, "vert_chop")
	)
	_queue_vfx(0.195, func() -> void:
		AudioSynth.play_earth_slam()
		if _vfx != null:
			var ic := position + dir_snap * 1.85
			_vfx.spawn_ground_impact(ic, dir_snap, imp_col, 2.15, true)
			_vfx.spawn_shockwave_ring(ic, 2.5, imp_col, 0.34)
	)
	if _enemies_provider.is_valid():
		var dmg := float(GameState.get_base_atk()) * 1.85 * GameState.get_axe_damage_mult()
		for e in _enemies_provider.call():
			if is_instance_valid(e) and e.alive:
				var d := Vector2(e.position.x - hit_center.x, e.position.z - hit_center.z).length()
				if d <= float(e.hit_radius) + 2.4:
					var crit := randf() < 0.25
					e.take_hit(dmg * (1.5 if crit else 1.0), aim_dir * 10.5, crit, 2.5, atk_elem)
					if not e.alive and GameState.has_talent("lumberjack_vigor"):
						GameState.heal_hp(6.0)
	if _world != null:
		_handle_gather_result(_world.hit_gather_node(hit_center, 2.8, 3, 5))


func _cast_throwing_axe() -> void:
	if not GameState.can_cast_skill("R", 20.0):
		if not GameState.is_skill_unlocked("R"):
			GameState.toast_requested.emit("技能未解锁：回旋飞斧 (R)", "按 N 打开天赋树解锁「手斧 · 狂林」终极天赋", Color(0.98, 0.72, 0.42))
		return
	GameState.consume_skill("R", 20.0, 9.0)
	_start_action("axe_chop", 0.36)
	AudioSynth.play_sword_swing()
	var dmg := float(GameState.get_base_atk()) * 1.5 * GameState.get_axe_damage_mult()
	_fire_arrow(aim_dir, dmg, 8.5, 22.0, 12, 1.5, false, Color("#ffaa4c"), 1.05, "boomerang_axe", self)


func _cast_earth_shatter() -> void:
	if not GameState.can_cast_skill("Q", 14.0):
		if not GameState.is_skill_unlocked("Q"):
			GameState.toast_requested.emit("技能未解锁：碎岩震地 (Q)", "按 N 打开天赋树解锁「矿镐 · 碎岩」分支", Color(0.96, 0.84, 0.44))
		return
	GameState.consume_skill("Q", 14.0, 6.0)
	_start_action("pick_slam_heavy", 0.48)
	AudioSynth.play_sword_swing()
	var dir_snap := aim_dir
	var atk_elem := GameState.get_weapon_element(4)
	var slash_col := GameState.get_weapon_fx_color(4, Color("#ff9614"))
	var imp_col := GameState.get_weapon_fx_color(4, Color("#ffad24"))
	_queue_vfx(0.145, func() -> void:
		if _vfx != null:
			_vfx.spawn_slash_arc(position + Vector3(0.0, jump_height + 1.14, 0.0), dir_snap, slash_col, 2.28, false, "vert_slam")
	)
	_queue_vfx(0.215, func() -> void:
		AudioSynth.play_earth_slam()
		if _vfx != null:
			_vfx.spawn_ground_impact(position + dir_snap * 1.15, dir_snap, imp_col, 2.35, true)
			_vfx.spawn_shockwave_ring(position, 4.0, imp_col, 0.42)
	)
	if _enemies_provider.is_valid():
		var dmg := float(GameState.get_base_atk()) * 1.60 * GameState.get_pick_damage_mult()
		for e in _enemies_provider.call():
			if is_instance_valid(e) and e.alive:
				var dv := Vector3(e.position.x - position.x, 0.0, e.position.z - position.z)
				if dv.length() <= float(e.hit_radius) + 4.0:
					var push := dv.normalized() if dv.length_squared() > 0.01 else aim_dir
					e.take_hit(dmg, push * 11.5, false, 1.8, atk_elem)
	if _world != null:
		_handle_gather_result(_world.hit_gather_node(position, 3.8, 4, 5))


func _cast_meteor_strike() -> void:
	if not GameState.can_cast_skill("R", 24.0):
		if not GameState.is_skill_unlocked("R"):
			GameState.toast_requested.emit("技能未解锁：崩山落镐 (R)", "按 N 打开天赋树解锁「矿镐 · 碎岩」终极天赋", Color(0.96, 0.84, 0.44))
		return
	GameState.consume_skill("R", 24.0, 11.0)
	_start_action("pick_slam_heavy", 0.52)
	_jump_vel = 6.2 * GameState.get_jump_mult()
	jump_height = maxf(jump_height, 0.05)
	_was_airborne = true
	_backflip_vel = aim_dir * 8.5
	_backflip_timer = 0.22
	AudioSynth.play_sword_swing()
	var dir_snap := aim_dir
	var atk_elem := GameState.get_weapon_element(4)
	var slash_col := GameState.get_weapon_fx_color(4, Color("#ff5e14"))
	var imp_col := GameState.get_weapon_fx_color(4, Color("#ff7e1f"))
	_queue_vfx(0.155, func() -> void:
		if _vfx != null:
			_vfx.spawn_slash_arc(position + Vector3(0.0, jump_height + 1.10, 0.0), dir_snap, slash_col, 2.48, false, "vert_slam")
	)

	var origin := position + Vector3(0.0, 0.86, 0.0)
	var max_dist := 6.4
	var space := get_world_3d().direct_space_state
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(origin, origin + aim_dir * max_dist, 1 << 3)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			max_dist = maxf(1.2, origin.distance_to(hit["position"] as Vector3) - 0.5)

	var hit_ids: Dictionary = {}
	var dmg := float(GameState.get_base_atk()) * 2.35 * GameState.get_pick_damage_mult()
	var step_dists: Array[float] = [2.0, 4.2, 6.4]
	for idx in step_dists.size():
		var step_d := step_dists[idx]
		if step_d > max_dist + 0.4:
			break
		var rp := position + aim_dir * minf(step_d, max_dist)
		rp.y = WorldMath.get_height(rp.x, rp.z)
		var rp_snap := rp
		var delay_t := 0.21 + float(idx) * 0.075
		var play_slam := (idx == 0)
		_queue_vfx(delay_t, func() -> void:
			if play_slam:
				AudioSynth.play_earth_slam()
			if _vfx != null:
				_vfx.spawn_ground_impact(rp_snap, dir_snap, imp_col, 1.95, true)
				_vfx.spawn_shockwave_ring(rp_snap, 2.3, imp_col, 0.42)
		)
		if _enemies_provider.is_valid():
			for e in _enemies_provider.call():
				if is_instance_valid(e) and e.alive:
					var eid: int = e.get_instance_id()
					if hit_ids.has(eid):
						continue
					var dv := Vector3(e.position.x - rp.x, 0.0, e.position.z - rp.z)
					if dv.length() <= float(e.hit_radius) + 2.3:
						hit_ids[eid] = true
						e.take_hit(dmg, aim_dir * 13.5, true, 2.2, atk_elem)
		if _world != null:
			_handle_gather_result(_world.hit_gather_node(rp, 2.5, 4, 5))


func _cast_multishot() -> void:
	if not GameState.can_cast_skill("Q", 12.0):
		if not GameState.is_skill_unlocked("Q"):
			GameState.toast_requested.emit("技能未解锁：多重箭 (Q)", "按 N 打开天赋树解锁「长弓 · 风矢」分支", Color(0.95, 0.82, 0.42))
		return
	GameState.consume_skill("Q", 12.0, 5.0)
	_bow_aim_hold = 0.85
	_bow_recoil = 1.25
	_bow_draw = 0.0
	_quick_draw_timer = 0.24
	AudioSynth.play_bow_shoot(true)
	var dmg := float(GameState.get_base_atk()) * 1.1
	for deg in [-14.0, 0.0, 14.0]:
		var dir := aim_dir.rotated(Vector3.UP, deg_to_rad(deg))
		_fire_arrow(dir, dmg, 6.5, 31.0, 2, 0.0, false, Color("#b8ff66"), 1.15)


func _cast_backflip_shot() -> void:
	if not GameState.can_cast_skill("E", 10.0):
		if not GameState.is_skill_unlocked("E"):
			GameState.toast_requested.emit("技能未解锁：灵动后跃 (E)", "按 N 打开天赋树解锁「通用 · 守林灵动」分支", Color(0.95, 0.82, 0.42))
		return
	GameState.consume_skill("E", 10.0, 6.0)
	AudioSynth.play_jump()
	_jump_vel = 7.8 * GameState.get_jump_mult()
	jump_height = maxf(jump_height, 0.05)
	_was_airborne = true
	_backflip_vel = -aim_dir * 13.5
	_backflip_timer = 0.26

	if GameState.active_slot == 2:
		_bow_aim_hold = 0.85
		_bow_recoil = 1.15
		_bow_draw = 0.0
		AudioSynth.play_bow_shoot(false)
		var dmg := float(GameState.get_base_atk()) * 1.15
		_fire_arrow(aim_dir, dmg, 7.5, 30.0, 1, 3.5, false, Color("#7ef2ff"), 1.2)
	else:
		# Melee/Tool weapons keep equipped tool & sweep a defensive slowing wind slash!
		_start_action("sword_b", 0.30)
		AudioSynth.play_sword_swing()
		var launch_pos := position
		var dir_snap := aim_dir
		var atk_elem := GameState.get_weapon_element()
		var fx_col := GameState.get_weapon_fx_color(GameState.active_slot, Color("#38dcff"))
		_queue_vfx(0.045, func() -> void:
			if _vfx != null:
				_vfx.spawn_slash_arc(launch_pos + Vector3(0.0, 0.94, 0.0), dir_snap, fx_col, 2.15, false, "horiz_l2r")
		)
		var hit_center := position + aim_dir * 1.5
		if _enemies_provider.is_valid():
			var dmg := float(GameState.get_base_atk()) * 1.05
			for e in _enemies_provider.call():
				if is_instance_valid(e) and e.alive:
					var d := Vector2(e.position.x - hit_center.x, e.position.z - hit_center.z).length()
					if d <= float(e.hit_radius) + 2.6:
						e.take_hit(dmg, aim_dir * 8.5, false, 3.0, atk_elem)


func _cast_nature_heal() -> void:
	if not GameState.can_cast_skill("G", 18.0):
		if not GameState.is_skill_unlocked("G"):
			GameState.toast_requested.emit("技能未解锁：自然愈合 (G)", "按 N 打开天赋树解锁「通用 · 守林灵动」分支", Color(0.95, 0.82, 0.42))
		return
	GameState.consume_skill("G", 18.0, 16.0)
	_start_action("cast_heal", 0.55)
	AudioSynth.play_heal()
	_heal_aura_timer = 5.0
	_heal_tick_timer = 0.05
	GameState.toast_requested.emit("展开自然愈合结界", "持续 5 秒回复生命并轻击退近身敌人", Color(0.55, 0.94, 0.62))


func _cast_piercing_sun() -> void:
	if not GameState.can_cast_skill("R", 25.0):
		if not GameState.is_skill_unlocked("R"):
			GameState.toast_requested.emit("技能未解锁：贯日蓄力箭 (R)", "按 N 打开天赋树解锁「长弓 · 风矢」终极天赋", Color(0.95, 0.82, 0.42))
		return
	GameState.consume_skill("R", 25.0, 12.0)
	_bow_aim_hold = 0.95
	_bow_recoil = 1.45
	_bow_draw = 0.0
	AudioSynth.play_bow_shoot(true)
	var dmg := float(GameState.get_base_atk()) * 2.4
	_fire_arrow(aim_dir, dmg, 13.0, 38.0, 8, 0.0, true, Color("#ffdf4d"), 1.75)


func _fire_arrow(
	dir: Vector3,
	dmg: float,
	kb: float,
	spd: float,
	pierce: int,
	slow_sec: float,
	crit: bool,
	col: Color,
	scl: float,
	proj_kind: String = "arrow",
	return_target: Node3D = null
) -> void:
	if _spawn_arrow_cb.is_valid():
		# Spawn from hero chest center so arrows NEVER start inside walls/trees/boulders right in front!
		var origin := position + Vector3(0.0, jump_height + 0.68, 0.0)
		var atk_elem := GameState.get_weapon_element()
		var eff_col := GameState.get_weapon_fx_color(GameState.active_slot, col)
		_spawn_arrow_cb.call(origin, dir, dmg, kb, spd, pierce, slow_sec, crit, eff_col, scl, proj_kind, return_target, atk_elem)
