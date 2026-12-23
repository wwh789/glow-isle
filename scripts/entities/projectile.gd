class_name WindArrow
extends Node3D

## High-speed glowing lime-gold wind arrow with particle dot trail, piercing, slow, and knockback.

var direction: Vector3 = Vector3.FORWARD
var speed: float = 28.0
var damage: float = 16.0
var knockback: float = 5.5
var pierce_left: int = 1
var slow_duration: float = 0.0
var is_crit: bool = false
var trail_color: Color = Color("#d8ff6e")
var life: float = 1.4

var _hit_ids: Dictionary = {}
var _trail_timer: float = 0.0
var _vfx: VfxSpawner
var _enemies_provider: Callable


func setup(
	start_pos: Vector3,
	dir: Vector3,
	dmg: float,
	kb: float,
	spd: float,
	pierce: int,
	slow_sec: float,
	crit: bool,
	col: Color,
	vfx: VfxSpawner,
	enemies_provider: Callable,
	scale_mult: float = 1.0
) -> void:
	position = start_pos
	direction = Vector3(dir.x, 0.0, dir.z).normalized()
	if direction.length_squared() < 0.001:
		direction = Vector3.FORWARD
	damage = dmg
	knockback = kb
	speed = spd
	pierce_left = pierce
	slow_duration = slow_sec
	is_crit = crit
	trail_color = col
	_vfx = vfx
	_enemies_provider = enemies_provider

	rotation.y = atan2(direction.x, direction.z)
	scale = Vector3.ONE * scale_mult
	_build_arrow_mesh()


func _build_arrow_mesh() -> void:
	var shaft_mat := StandardMaterial3D.new()
	shaft_mat.albedo_color = Color("#f6f0cf")
	shaft_mat.emission_enabled = true
	shaft_mat.emission = trail_color
	shaft_mat.emission_energy_multiplier = 1.6
	shaft_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.045
	shaft.bottom_radius = 0.045
	shaft.height = 1.05
	shaft.radial_segments = 5
	StyleFactory.add_mesh(self, shaft, shaft_mat, Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE, false)

	var tip := CylinderMesh.new()
	tip.top_radius = 0.005
	tip.bottom_radius = 0.11
	tip.height = 0.28
	tip.radial_segments = 4
	StyleFactory.add_mesh(self, tip, shaft_mat, Vector3(0, 0, 0.62), Vector3(90, 0, 0), Vector3.ONE, false)

	# Glowing wind-ribbon streak directly behind arrow
	var ribbon_mat := StandardMaterial3D.new()
	ribbon_mat.albedo_color = Color(trail_color.r, trail_color.g, trail_color.b, 0.68)
	ribbon_mat.emission_enabled = true
	ribbon_mat.emission = trail_color
	ribbon_mat.emission_energy_multiplier = 2.0
	ribbon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ribbon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ribbon := BoxMesh.new()
	ribbon.size = Vector3(0.16, 0.04, 1.35)
	StyleFactory.add_mesh(self, ribbon, ribbon_mat, Vector3(0, 0, -0.78), Vector3.ZERO, Vector3.ONE, false)


func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return

	var step := direction * speed * delta
	position += step
	# Follow rolling terrain smoothly at chest height
	var target_y := WorldMath.get_height(position.x, position.z) + 1.0
	position.y = lerpf(position.y, target_y, minf(1.0, delta * 14.0))

	# Emit glowing yellow-green wind dot trail particles
	_trail_timer -= delta
	if _trail_timer <= 0.0 and _vfx != null:
		_trail_timer = 0.025
		_vfx.spawn_burst(position - direction * 0.4, trail_color, 1, 0.5, 0.2, 0.62)

	# Check enemy hits
	if _enemies_provider.is_valid():
		var enemies: Array = _enemies_provider.call()
		for e in enemies:
			if not is_instance_valid(e) or not e.alive:
				continue
			var eid: int = e.get_instance_id()
			if _hit_ids.has(eid):
				continue
			var hit_r: float = float(e.hit_radius) + 0.45 * scale.x
			var dist := Vector2(e.position.x - position.x, e.position.z - position.z).length()
			if dist <= hit_r:
				_hit_ids[eid] = true
				e.take_hit(damage, direction * knockback, is_crit, slow_duration)
				if _vfx != null:
					_vfx.spawn_burst(position, trail_color, 7, 3.8, 7.0, 0.78)
				pierce_left -= 1
				if pierce_left <= 0:
					queue_free()
					return
