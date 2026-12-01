extends Node3D
# Чёрная дыра Энштейна: притягивает врагов, наносит урон, пульсирует.
# Папка: res://props/einstein.gd

enum State { IDLE, CAST, ACTIVE }

const CAST_COOLDOWN := 20.0
const CAST_RANGE := 12.0
const HOLE_RADIUS := 25.0
const HOLE_DURATION := 4.0
const PULL_FORCE := 18.0
const DAMAGE_PER_SEC := 45.0

var state: int = State.IDLE
var timer := 0.0
var hole_timer := 0.0
var next_cast := 0.0

var hole_mesh := SphereMesh.new()
var mat_hole: StandardMaterial3D
var mat_hole_inner: StandardMaterial3D

var hole_node: Node3D
var hole_light: OmniLight3D
var hole_particles: CPUParticles3D


func _ready() -> void:
	add_to_group("einstein")
	# Материалы чёрной дыры
	mat_hole = StandardMaterial3D.new()
	mat_hole.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_hole.albedo_color = Color(0.05, 0.05, 0.08, 0.95)
	mat_hole.emission_enabled = true
	mat_hole.emission = Color(0.08, 0.08, 0.12)
	mat_hole.emission_energy_multiplier = 1.2
	mat_hole.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_hole.blend_mode = BaseMaterial3D.BLEND_MODE_ADD

	mat_hole_inner = StandardMaterial3D.new()
	mat_hole_inner.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_hole_inner.albedo_color = Color(0.0, 0.0, 0.0, 0.98)
	mat_hole_inner.emission_enabled = true
	mat_hole_inner.emission = Color(0.05, 0.05, 0.08)
	mat_hole_inner.emission_energy_multiplier = 2.0
	mat_hole_inner.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_hole_inner.blend_mode = BaseMaterial3D.BLEND_MODE_ADD

	_build_einstein()

func _build_einstein() -> void:
	# Простая модель Энштейна: цилиндр-туловище + сфера-голова
	var body := CylinderMesh.new()
	body.top_radius = 0.35
	body.bottom_radius = 0.4
	body.height = 1.6
	body.radial_segments = 24
	_mi(body, _mat_white(), Vector3(0, 0.8, 0))

	var head := SphereMesh.new()
	head.radius = 0.32
	head.radial_segments = 32
	head.rings = 16
	_mi(head, _mat_white(), Vector3(0, 1.8, 0))

	# Коллизия Энштейна
	var body_col := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.45
	sh.height = 1.8
	cs.shape = sh
	body_col.position = Vector3(0, 0.9, 0)
	body_col.add_child(cs)
	add_child(body_col)

	# Чёрная дыра (создаётся при касте, здесь только заготовки)
	hole_mesh.radius = HOLE_RADIUS
	hole_mesh.radial_segments = 32
	hole_mesh.rings = 16

func _mat_white() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.92, 0.92, 0.94)
	m.roughness = 0.6
	m.metallic = 0.05
	return m

func _mi(mesh: Mesh, m: StandardMaterial3D, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	add_child(mi)
	return mi

func _process(delta: float) -> void:
	timer += delta
	match state:
		State.IDLE:
			if timer >= next_cast and _enemy_in_range(CAST_RANGE):
				_cast_hole()
				state = State.CAST
				timer = 0.0
		State.CAST:
			# Анимация каста: Энштейн «замирает» и смотрит в сторону цели
			timer = 0.0
			state = State.ACTIVE
			hole_timer = 0.0
		State.ACTIVE:
			hole_timer += delta
			_update_hole_visuals()
			_apply_pull_and_damage(delta)
			if hole_timer >= HOLE_DURATION:
				_destroy_hole()
				state = State.IDLE
				next_cast = randf_range(15.0, 25.0)
				timer = 0.0

func _enemy_in_range(dist: float) -> bool:
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node3D:
			if e.global_position.distance_to(global_position) <= dist:
				return true
	return false

func _cast_hole() -> void:
	# Находим ближайшего врага и кидаем дыру чуть перед ним (чтобы не в текстуре)
	var best_dist := 999.0
	var target_pos := global_position
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node3D:
			var d := e.global_position.distance_to(global_position)
			if d < best_dist:
				best_dist = d
				target_pos = e.global_position
	# Смещение вперёд на 2 метра от врага
	var aim := (target_pos - global_position).normalized()
	var hole_pos := target_pos + aim * 2.0
	hole_pos.y = 0.01

	hole_node = Node3D.new()
	add_child(hole_node)
	hole_node.position = hole_pos

	# Сфера-зона
	var vis := MeshInstance3D.new()
	vis.mesh = hole_mesh
	vis.material_override = mat_hole
	vis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hole_node.add_child(vis)

	# Внутренний «центр» (чуть меньше)
	var inner := MeshInstance3D.new()
	var inner_mesh := SphereMesh.new()
	inner_mesh.radius = HOLE_RADIUS * 0.65
	inner_mesh.radial_segments = 24
	inner_mesh.rings = 12
	inner.mesh = inner_mesh
	inner.material_override = mat_hole_inner
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hole_node.add_child(inner)

	# Свет
	hole_light = OmniLight3D.new()
	hole_light.light_color = Color(0.05, 0.05, 0.1)
	hole_light.light_energy = 0.8
	hole_light.omni_range = HOLE_RADIUS * 1.2
	hole_light.position = Vector3(0, 0.5, 0)
	hole_node.add_child(hole_light)

	# Частицы (вихрь)
	hole_particles = CPUParticles3D.new()
	hole_particles.position = Vector3(0, 0.5, 0)
	hole_particles.amount = 120
	hole_particles.lifetime = 1.2
	hole_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	hole_particles.emission_sphere_radius = HOLE_RADIUS * 0.8
	hole_particles.direction = Vector3(0, 0, 0)
	hole_particles.spread = 90.0
	hole_particles.gravity = Vector3(0, -0.8, 0)
	hole_particles.initial_velocity_min = 1.2
	hole_particles.initial_velocity_max = 2.8
	var q := QuadMesh.new()
	q.size = Vector2(0.12, 0.12)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.albedo_color = Color(0.1, 0.1, 0.15, 0.9)
	qm.emission_enabled = true
	qm.emission = Color(0.15, 0.15, 0.2)
	qm.emission_energy_multiplier = 1.5
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = qm
	hole_particles.mesh = q
	hole_node.add_child(hole_particles)

func _update_hole_visuals() -> void:
	var t := hole_timer / HOLE_DURATION
	var pulse := 0.9 + 0.2 * sin(t * 12.0)
	hole_node.scale = Vector3(pulse, pulse, pulse)
	hole_light.light_energy = 0.6 + 0.6 * sin(t * 10.0)

func _apply_pull_and_damage(delta: float) -> void:
	var center := hole_node.global_position
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node3D:
			var d := e.global_position.distance_to(center)
			if d <= HOLE_RADIUS:
				# Притяжение
				var dir := (center - e.global_position).normalized()
				var force := dir * PULL_FORCE * delta
				if e.has_method("add_force"):
					e.add_force(force)
				elif e is RigidBody3D:
					e.apply_central_impulse(force * 10.0)
				# Урон
				if e.has_method("take_damage"):
					e.take_damage(DAMAGE_PER_SEC * delta)

func _destroy_hole() -> void:
	if hole_node:
		hole_node.queue_free()
		hole_node = null

func _exit_tree() -> void:
	if hole_node:
		hole_node.queue_free()
