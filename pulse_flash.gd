extends Node3D
# Электроимпульс Николы Теслы. Катушка заряжается, когда игрок входит
# в радиус удара, и выбрасывает разряд из молний. Папка: res://props/tesla.gd

enum State { IDLE, CHARGE, STRIKE }

const RADIUS := 6.0
const GROUND := 0.08

var state: int = State.IDLE
var state_t := 1.0
var mini_t := 0.0
var flash := 0.0
var charge_k := 0.0

var bolt_mesh := CylinderMesh.new()
var mat_bolt: StandardMaterial3D
var mat_coil: StandardMaterial3D
var mat_bright: StandardMaterial3D
var mat_electrode: StandardMaterial3D
var mat_ring: StandardMaterial3D

var light: OmniLight3D
var ring: MeshInstance3D
var electrode: MeshInstance3D
var sparks: CPUParticles3D
var audio: AudioStreamPlayer3D

var bolts: Array = []

func _ready() -> void:
	add_to_group("tesla")
	bolt_mesh.top_radius = 1.0
	bolt_mesh.bottom_radius = 1.0
	bolt_mesh.height = 1.0
	bolt_mesh.radial_segments = 8
	mat_bolt = StandardMaterial3D.new()
	mat_bolt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_bolt.albedo_color = Color(0.75, 0.88, 1.0, 0.95)
	mat_bolt.emission_enabled = true
	mat_bolt.emission = Color(0.7, 0.85, 1.0)
	mat_bolt.emission_energy_multiplier = 3.0
	mat_bolt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_bolt.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat_coil = StandardMaterial3D.new()
	mat_coil.albedo_color = Color(0.16, 0.17, 0.18)
	mat_coil.roughness = 0.55
	mat_coil.metallic = 0.8
	mat_bright = StandardMaterial3D.new()
	mat_bright.albedo_color = Color(0.45, 0.47, 0.5)
	mat_bright.roughness = 0.35
	mat_bright.metallic = 0.9
	mat_electrode = StandardMaterial3D.new()
	mat_electrode.albedo_color = Color(0.5, 0.65, 0.9)
	mat_electrode.emission_enabled = true
	mat_electrode.emission = Color(0.5, 0.7, 1.0)
	mat_electrode.emission_energy_multiplier = 0.5
	mat_ring = StandardMaterial3D.new()
	mat_ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_ring.albedo_color = Color(0.4, 0.75, 1.0, 0.0)
	mat_ring.emission_enabled = true
	mat_ring.emission = Color(0.4, 0.7, 1.0)
	mat_ring.emission_energy_multiplier = 1.0
	mat_ring.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_ring.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_build_coil()
	# Необязательный звук: положи файл res://sfx/tesla.ogg — заиграет сам
	if ResourceLoader.exists("res://sfx/tesla.ogg"):
		audio = AudioStreamPlayer3D.new()
		audio.stream = load("res://sfx/tesla.ogg")
		audio.position = Vector3(0, 2.7, 0)
		audio.max_distance = 30.0
		add_child(audio)

func _build_coil() -> void:
	var base := CylinderMesh.new()
	base.top_radius = 0.8
	base.bottom_radius = 0.9
	base.height = 0.4
	base.radial_segments = 24
	_mi(base, mat_coil, Vector3(0, GROUND + 0.2, 0))
	var column := CylinderMesh.new()
	column.top_radius = 0.22
	column.bottom_radius = 0.28
	column.height = 2.0
	column.radial_segments = 24
	_mi(column, mat_coil, Vector3(0, GROUND + 1.4, 0))
	# Кольца-обмотки на колонне
	for ry in [0.8, 1.4, 2.0]:
		var tor := TorusMesh.new()
		tor.inner_radius = 0.42
		tor.outer_radius = 0.62
		tor.rings = 32
		tor.ring_segments = 10
		_mi(tor, mat_bright, Vector3(0, GROUND + ry, 0))
	# Верхний диск-контакт
	var disc := CylinderMesh.new()
	disc.top_radius = 0.5
	disc.bottom_radius = 0.55
	disc.height = 0.2
	disc.radial_segments = 24
	_mi(disc, mat_bright, Vector3(0, GROUND + 2.45, 0))
	# Электрод-сфера
	var el := SphereMesh.new()
	el.radius = 0.42
	el.height = 0.84
	el.radial_segments = 32
	el.rings = 16
	electrode = _mi(el, mat_electrode, Vector3(0, GROUND + 2.85, 0))
	# Боковые стержни
	for i in range(4):
		var ang := TAU * float(i) / 4.0
		_mi(box_mesh_of(), mat_coil, Vector3(cos(ang) * 0.55, GROUND + 1.2, sin(ang) * 0.55), Vector3(0.08, 2.4, 0.08))
	# Кольцо радиуса удара — проявляется при зарядке
	var tor2 := TorusMesh.new()
	tor2.inner_radius = 5.7
	tor2.outer_radius = 6.25
	tor2.rings = 64
	tor2.ring_segments = 8
	ring = _mi(tor2, mat_ring, Vector3(0, GROUND + 0.06, 0))
	# Коллизия самой катушки
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.85
	sh.height = 2.6
	cs.shape = sh
	body.position = Vector3(0, GROUND + 1.3, 0)
	body.add_child(cs)
	add_child(body)
	# Свет и искры у электрода
	light = OmniLight3D.new()
	light.light_color = Color(0.55, 0.75, 1.0)
	light.light_energy = 0.35
	light.omni_range = 8.0
	light.position = Vector3(0, GROUND + 2.85, 0)
	add_child(light)
	sparks = CPUParticles3D.new()
	sparks.position = Vector3(0, GROUND + 2.85, 0)
	sparks.amount = 50
	sparks.lifetime = 0.7
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.35
	sparks.direction = Vector3(0, 0.5, 0)
	sparks.spread = 70.0
	sparks.gravity = Vector3(0, -1.0, 0)
	sparks.initial_velocity_min = 0.6
	sparks.initial_velocity_max = 1.6
	sparks.scale_amount_min = 0.06
	sparks.scale_amount_max = 0.2
	var q := QuadMesh.new()
	q.size = Vector2(0.08, 0.08)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.albedo_color = Color(0.7, 0.85, 1.0)
	qm.emission_enabled = true
	qm.emission = Color(0.6, 0.8, 1.0)
	qm.emission_energy_multiplier = 2.0
	q.material = qm
	sparks.mesh = q
	add_child(sparks)

func box_mesh_of() -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3.ONE
	return b

func _mi(mesh: Mesh, m: StandardMaterial3D, pos: Vector3, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.scale = scl
	add_child(mi)
	return mi

func _process(delta: float) -> void:
	# Обновление существующих молний
	var i := bolts.size() - 1
	while i >= 0:
		var b: Dictionary = bolts[i]
		b["life"] = float(b["life"]) - delta
		if float(b["life"]) <= 0.0:
			var node: Node3D = b["node"]
			node.queue_free()
			bolts.remove_at(i)
		i -= 1
	flash = maxf(flash - 9.0 * delta, 0.0)
	match state:
		State.IDLE:
			light.light_energy = 0.35 + randf_range(-0.06, 0.06)
			ring.material_override.albedo_color.a = 0.0
			ring.material_override.emission_energy_multiplier = 0.2
			state_t -= delta
			if state_t <= 0.0 and _player_in_zone(RADIUS * 1.15):
				state = State.CHARGE
				state_t = 1.7
				if audio:
					audio.play()
		State.CHARGE:
			charge_k = clampf(1.0 - state_t / 1.7, 0.0, 1.0)
			light.light_energy = 0.35 + 2.4 * charge_k + randf_range(-0.15, 0.15)
			mat_electrode.emission_energy_multiplier = 0.5 + 4.5 * charge_k
			ring.material_override.albedo_color.a = 0.3 * charge_k
			ring.material_override.emission_energy_multiplier = 0.5 + 2.0 * charge_k
			mini_t -= delta
			if mini_t <= 0.0:
				mini_t = 0.14 / (0.25 + charge_k)
				var e_local := to_local(electrode.global_position)
				var off := Vector3(randf_range(-1.2, 1.2), randf_range(-0.8, 0.6), randf_range(-1.2, 1.2))
				_make_bolt(e_local, e_local + off, 0.04, randf_range(0.06, 0.1))
			state_t -= delta
			if state_t <= 0.0:
				_strike()
				state = State.STRIKE
				state_t = 0.5
		State.STRIKE:
			mat_electrode.emission_energy_multiplier = 2.0 + flash
			ring.material_override.albedo_color.a = maxf(0.4 - flash, 0.0)
			state_t -= delta
			if state_t <= 0.0:
				charge_k = 0.0
				mat_electrode.emission_energy_multiplier = 0.5
				state = State.IDLE
				state_t = randf_range(2.5, 6.0)

func _player_in_zone(dist: float) -> bool:
	for pl in get_tree().get_nodes_in_group("player"):
		if pl is Node3D:
			var n3d: Node3D = pl
			if n3d.global_position.distance_to(global_position) <= dist:
				return true
	return false

func _strike() -> void:
	flash = 5.0
	var n := 6 + randi() % 4
	for i in range(n):
		var ang := randf() * TAU
		var dist := randf_range(1.2, RADIUS)
		var target := global_position + Vector3(cos(ang) * dist, GROUND, sin(ang) * dist)
		var a_local := to_local(electrode.global_position)
		var b_local := to_local(target)
		_make_bolt(a_local, b_local, 0.09, randf_range(0.14, 0.24))
	# Урон всем игрокам в зоне удара
	for pl in get_tree().get_nodes_in_group("player"):
		if pl is Node3D:
			var n3d: Node3D = pl
			if n3d.global_position.distance_to(global_position) <= RADIUS:
				if n3d.has_method("take_damage"):
					n3d.take_damage(1000.0)
				elif n3d.has_method("kill"):
					n3d.kill()

func _make_bolt(a: Vector3, b: Vector3, thick: float, life: float) -> void:
	var root := Node3D.new()
	add_child(root)
	var dir := b - a
	var segs := maxi(4, int(dir.length() * 2.2))
	var pts: Array[Vector3] = []
	for k in range(segs + 1):
		var t := float(k) / float(segs)
		var p := a.lerp(b, t)
		if k > 0 and k < segs:
			var dn := dir.normalized()
			var perp := dn.cross(Vector3.UP)
			if perp.length() < 0.01:
				perp = Vector3.RIGHT
			p += perp * randf_range(-0.9, 0.9) * (thick * 10.0)
			p += Vector3.UP * randf_range(-0.4, 0.4)
		pts.append(p)
	for k in range(segs):
		var taper := 1.0 - 0.55 * float(k) / float(segs)
		_segment(root, pts[k], pts[k + 1], thick * taper)
	var branches := 1 + randi() % 2
	for bi in range(branches):
		var idx := randi_range(1, segs - 1)
		var off := Vector3(randf_range(-1.6, 1.6), randf_range(-0.6, 0.4), randf_range(-1.6, 1.6))
		_branch(root, pts[idx], pts[idx] + off, thick * 0.55)
	bolts.append({"node": root, "life": life})

func _branch(parent: Node3D, a: Vector3, b: Vector3, thick: float) -> void:
	var segs := 3
	var pts: Array[Vector3] = []
	for k in range(segs + 1):
		var t := float(k) / float(segs)
		var p := a.lerp(b, t)
		if k > 0 and k < segs:
			p += Vector3(randf_range(-0.5, 0.5), randf_range(-0.3, 0.3), randf_range(-0.5, 0.5))
		pts.append(p)
	for k in range(segs):
		_segment(parent, pts[k], pts[k + 1], thick * (1.0 - 0.5 * float(k) / float(segs)))

func _segment(parent: Node3D, a: Vector3, b: Vector3, thick: float) -> void:
	var seg_len := a.distance_to(b)
	if seg_len < 0.05:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = bolt_mesh
	mi.material_override = mat_bolt
	mi.position = (a + b) * 0.5
	var q := Quaternion(Vector3.UP, (b - a).normalized())
	mi.transform.basis = Basis(q)
	mi.scale = Vector3(thick, seg_len, thick)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
