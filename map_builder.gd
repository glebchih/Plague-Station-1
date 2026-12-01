extends Node3D
## map_builder.gd — ночной лес и заброшенная станция "Заря".
## Подключение: узел Node3D "MapBuilder" в scenes/match.tscn, скрипт res://scripts/map_builder.gd
## Ставит окружение всегда; генераторы/крюки/поезда — только если их нет в группах.

const MAP_RADIUS := 60.0
const WALL_RADIUS := 58.0
const TREE_COUNT := 260
const CLEAR_RADIUS := 15.0

var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 20241031
	_build_environment()
	_build_ground()
	_build_station()
	_build_rails()
	_build_trains()
	_build_generators()
	_build_hooks()
	_build_forest()
	_build_lanterns()
	_build_boundary()
	print("[MapBuilder] Карта построена: станция, %d деревьев, рельсы, граница." % TREE_COUNT)

# ---------- материалы ----------

func _mat(albedo: Color, emis: Color, e_energy: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = rough
	if e_energy > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = e_energy
	return m

# ---------- окружение, свет, туман ----------

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.02, 0.045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.10, 0.13, 0.22)
	env.ambient_light_energy = 0.5
	env.fog_enabled = true
	env.fog_light_color = Color(0.04, 0.06, 0.10)
	env.fog_density = 0.028
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.rotation_degrees = Vector3(-52.0, 35.0, 0.0)
	moon.light_color = Color(0.55, 0.62, 0.85)
	moon.light_energy = 0.35
	moon.shadow_enabled = true
	add_child(moon)

# ---------- земля ----------

func _build_ground() -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = MAP_RADIUS + 4.0
	mesh.bottom_radius = MAP_RADIUS + 4.0
	mesh.height = 1.0
	mesh.radial_segments = 48
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(Color(0.10, 0.14, 0.09), Color(), 0.0, 1.0)
	mi.position.y = -0.5
	ground.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = MAP_RADIUS + 4.0
	shape.height = 1.0
	col.shape = shape
	col.position.y = -0.5
	ground.add_child(col)
	add_child(ground)

# ---------- станция ----------

func _build_station() -> void:
	var root := Node3D.new()
	root.name = "Station"
	root.position = Vector3(0.0, 0.0, -20.0)
	add_child(root)

	var wall_mat := _mat(Color(0.30, 0.27, 0.24), Color(), 0.0, 0.9)
	var roof_mat := _mat(Color(0.18, 0.10, 0.09), Color(), 0.0, 0.9)
	var wood_mat := _mat(Color(0.28, 0.20, 0.13), Color(), 0.0, 0.95)
	var win_mat := _mat(Color(0.9, 0.75, 0.45), Color(0.95, 0.70, 0.35), 1.6, 0.4)

	# корпус
	_box(root, Vector3(0.0, 2.5, 0.0), Vector3(14.0, 5.0, 8.0), wall_mat)
	# окна со светлой стороной
	for i in range(4):
		var wx := -5.25 + 3.5 * float(i)
		_box(root, Vector3(wx, 2.4, 4.05), Vector3(1.6, 1.6, 0.1), win_mat)
	# двускатная крыша
	var roof := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(15.0, 2.6, 9.0)
	roof.mesh = prism
	roof.material_override = roof_mat
	roof.position = Vector3(0.0, 6.3, 0.0)
	root.add_child(roof)

	# платформа
	_box(root, Vector3(0.0, 0.25, 6.4), Vector3(16.0, 0.5, 4.0), _mat(Color(0.35, 0.32, 0.28), Color(), 0.0, 1.0))
	# навес на колоннах
	for i in range(4):
		var px := -6.0 + 4.0 * float(i)
		_box(root, Vector3(px, 1.75, 6.4), Vector3(0.3, 3.0, 0.3), wood_mat)
		_box(root, Vector3(px, 3.5, 6.4), Vector3(0.3, 0.4, 0.3), wood_mat)
	_box(root, Vector3(0.0, 3.75, 6.4), Vector3(16.0, 0.3, 4.4), roof_mat)
	# колонна-часы с табличкой
	_box(root, Vector3(0.0, 2.0, 9.4), Vector3(0.6, 4.0, 0.6), wood_mat)
	var sign := MeshInstance3D.new()
	var sign_m := BoxMesh.new()
	sign_m.size = Vector3(2.2, 0.7, 0.1)
	sign.mesh = sign_m
	sign.material_override = _mat(Color(0.12, 0.10, 0.08), Color(0.9, 0.6, 0.15), 0.8, 0.8)
	sign.position = Vector3(0.0, 3.4, 9.6)
	root.add_child(sign)

	# коллизия корпуса
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(14.0, 5.0, 8.0)
	col.shape = shape
	col.position = Vector3(0.0, 2.5, 0.0)
	body.add_child(col)
	root.add_child(body)

# ---------- рельсы ----------

func _build_rails() -> void:
	var rails_root := Node3D.new()
	rails_root.name = "Rails"
	add_child(rails_root)
	var rail_mat := _mat(Color(0.45, 0.45, 0.48), Color(), 0.0, 0.5)
	var sleeper_mat := _mat(Color(0.16, 0.12, 0.09), Color(), 0.0, 1.0)
	var track_centers := [-1.6, 1.6]
	for tc in track_centers:
		for side in [-0.8, 0.8]:
			var rail := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(0.12, 0.15, MAP_RADIUS * 2.0)
			rail.mesh = rm
			rail.material_override = rail_mat
			rail.position = Vector3(tc + side, 0.08, 0.0)
			rails_root.add_child(rail)
		for s in range(-28, 29):
			var sl := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(2.2, 0.12, 0.3)
			sl.mesh = sm
			sl.material_override = sleeper_mat
			sl.position = Vector3(tc, 0.05, s * 2.0)
			rails_root.add_child(sl)

# ---------- поезда ----------

func _build_trains() -> void:
	if not get_tree().get_nodes_in_group("train").is_empty():
		return
	_spawn_simple_train(Vector3(-1.6, 0.0, -6.0))
	_spawn_simple_train(Vector3(1.6, 0.0, 24.0))

func _spawn_simple_train(pos: Vector3) -> void:
	var t := Node3D.new()
	t.add_to_group("train")
	t.position = pos
	add_child(t)
	var body_mat := _mat(Color(0.35, 0.10, 0.08), Color(), 0.0, 0.7)
	var roof_mat := _mat(Color(0.12, 0.12, 0.13), Color(), 0.0, 0.8)
	for w in range(3):
		var car := StaticBody3D.new()
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3.2, 3.4, 8.0)
		mi.mesh = bm
		mi.material_override = body_mat
		mi.position = Vector3(0.0, 2.0, -w * 9.0)
		car.add_child(mi)
		var col := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(3.2, 3.4, 8.0)
		col.shape = sh
		col.position = mi.position
		car.add_child(col)
		var roof := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(3.4, 0.5, 8.4)
		roof.mesh = rm
		roof.material_override = roof_mat
		roof.position = mi.position + Vector3(0.0, 1.95, 0.0)
		car.add_child(roof)
		var win_mat := _mat(Color(0.85, 0.65, 0.3), Color(0.8, 0.55, 0.2), 1.0, 0.5)
		for wi in range(3):
			var wm := MeshInstance3D.new()
			var wmm := BoxMesh.new()
			wmm.size = Vector3(0.1, 0.9, 1.2)
			wm.mesh = wmm
			wm.material_override = win_mat
			wm.position = mi.position + Vector3(1.65, 0.4, -2.4 + 2.4 * float(wi))
			car.add_child(wm)
		t.add_child(car)

# ---------- генераторы и крюки (если match их ещё не создал) ----------

func _build_generators() -> void:
	if not get_tree().get_nodes_in_group("generator").is_empty():
		return
	var pts := [Vector3(-24.0, 0.0, -18.0), Vector3(22.0, 0.0, -14.0), Vector3(-30.0, 0.0, 18.0), Vector3(28.0, 0.0, 22.0), Vector3(4.0, 0.0, 42.0)]
	for p in pts:
		var g := StaticBody3D.new()
		g.add_to_group("generator")
		g.position = p
		add_child(g)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.6, 1.8, 1.2)
		mi.mesh = bm
		mi.material_override = _mat(Color(0.22, 0.22, 0.24), Color(), 0.0, 0.8)
		mi.position.y = 0.9
		g.add_child(mi)
		var col := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(1.6, 1.8, 1.2)
		col.shape = sh
		col.position.y = 0.9
		g.add_child(col)

func _build_hooks() -> void:
	if not get_tree().get_nodes_in_group("hook").is_empty():
		return
	var pts := [Vector3(-16.0, 0.0, 6.0), Vector3(18.0, 0.0, 4.0), Vector3(-34.0, 0.0, 34.0), Vector3(34.0, 0.0, -26.0), Vector3(-8.0, 0.0, -36.0), Vector3(12.0, 0.0, 34.0)]
	for p in pts:
		var h := Node3D.new()
		h.add_to_group("hook")
		h.position = p
		add_child(h)
		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.1
		cm.bottom_radius = 0.15
		cm.height = 4.0
		pole.mesh = cm
		pole.material_override = _mat(Color(0.2, 0.16, 0.12), Color(), 0.0, 1.0)
		pole.position.y = 2.0
		h.add_child(pole)
		var lamp := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.2
		sm.height = 0.4
		lamp.mesh = sm
		lamp.material_override = _mat(Color(0.9, 0.15, 0.1), Color(0.9, 0.1, 0.05), 1.4, 0.5)
		lamp.position.y = 4.1
		h.add_child(lamp)

# ---------- лес ----------

func _build_forest() -> void:
	var placed: Array[Vector2] = []
	var trunk_mat := _mat(Color(0.18, 0.13, 0.10), Color(), 0.0, 1.0)
	var leaf_mat := _mat(Color(0.06, 0.13, 0.07), Color(), 0.0, 1.0)
	var made := 0
	var guard := 0
	while made < TREE_COUNT and guard < TREE_COUNT * 20:
		guard += 1
		var ang := rng.randf() * TAU
		var r := sqrt(rng.randf()) * (WALL_RADIUS - 4.0)
		var x := cos(ang) * r
		var z := sin(ang) * r
		if Vector2(x, z).length() < CLEAR_RADIUS:
			continue
		if abs(x) < 4.0:
			continue
		var ok := true
		for p in placed:
			if (p - Vector2(x, z)).length() < 2.6:
				ok = false
				break
		if not ok:
			continue
		placed.append(Vector2(x, z))
		_spawn_tree(Vector3(x, 0.0, z), trunk_mat, leaf_mat)
		made += 1
	# камни
	for i in range(30):
		var ang2 := rng.randf() * TAU
		var r2 := sqrt(rng.randf()) * (WALL_RADIUS - 6.0)
		var x2 := cos(ang2) * r2
		var z2 := sin(ang2) * r2
		if abs(x2) < 4.0 or Vector2(x2, z2).length() < CLEAR_RADIUS:
			continue
		var rock := StaticBody3D.new()
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rng.randf_range(0.5, 1.4)
		sm.height = sm.radius * 2.0
		mi.mesh = sm
		mi.material_override = _mat(Color(0.2, 0.21, 0.23), Color(), 0.0, 1.0)
		mi.position = Vector3(x2, sm.radius * 0.5, z2)
		rock.add_child(mi)
		var col := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = sm.radius * 0.8
		col.shape = sh
		col.position = mi.position
		rock.add_child(col)
		add_child(rock)

func _spawn_tree(pos: Vector3, trunk_mat: StandardMaterial3D, leaf_mat: StandardMaterial3D) -> void:
	var t := StaticBody3D.new()
	t.position = pos
	var trunk := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.22
	cm.bottom_radius = 0.38
	cm.height = 5.0
	trunk.mesh = cm
	trunk.material_override = trunk_mat
	trunk.position.y = 2.5
	t.add_child(trunk)
	for k in range(3):
		var cone := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.05
		c.bottom_radius = 2.2 - 0.55 * float(k)
		c.height = 2.4
		cone.mesh = c
		cone.material_override = leaf_mat
		cone.position.y = 4.2 + 1.7 * float(k)
		t.add_child(cone)
	var col := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.4
	sh.height = 5.0
	col.shape = sh
	col.position.y = 2.5
	t.add_child(col)
	add_child(t)

# ---------- фонари ----------

func _build_lanterns() -> void:
	var pts := [Vector3(-6.0, 0.0, -12.0), Vector3(6.0, 0.0, -12.0), Vector3(-6.0, 0.0, -26.0), Vector3(6.0, 0.0, -26.0)]
	for i in range(10):
		var ang := TAU * float(i) / 10.0 + 0.3
		pts.append(Vector3(cos(ang) * 34.0, 0.0, sin(ang) * 34.0))
	for p in pts:
		var l := Node3D.new()
		l.position = p
		add_child(l)
		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.06
		cm.bottom_radius = 0.1
		cm.height = 4.0
		pole.mesh = cm
		pole.material_override = _mat(Color(0.12, 0.12, 0.14), Color(), 0.0, 0.9)
		pole.position.y = 2.0
		l.add_child(pole)
		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.18
		sm.height = 0.36
		bulb.mesh = sm
		bulb.material_override = _mat(Color(1.0, 0.85, 0.6), Color(1.0, 0.8, 0.5), 2.0, 0.4)
		bulb.position.y = 4.05
		l.add_child(bulb)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.8, 0.55)
		light.light_energy = 2.2
		light.omni_range = 12.0
		light.position.y = 4.0
		light.shadow_enabled = true
		l.add_child(light)

# ---------- граница ----------

func _build_boundary() -> void:
	# частокол
	var palisade_mat := _mat(Color(0.16, 0.12, 0.09), Color(), 0.0, 1.0)
	for i in range(90):
		var ang := TAU * float(i) / 90.0
		var x := cos(ang) * WALL_RADIUS
		var z := sin(ang) * WALL_RADIUS
		var p := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.18
		cm.bottom_radius = 0.18
		cm.height = 5.0
		p.mesh = cm
		p.material_override = palisade_mat
		p.position = Vector3(x, 2.5, z)
		add_child(p)
	# невидимая стена
	var wall := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = WALL_RADIUS
	sh.height = 10.0
	col.shape = sh
	col.position.y = 5.0
	wall.add_child(col)
	add_child(wall)

# ---------- утилиты ----------

func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
