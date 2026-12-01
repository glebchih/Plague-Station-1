extends Node3D
# Карта: мёртвый микрорайон с интерьерами, церковь, кладбище, лес со снегом,
# паровоз на путях и полумесяц в небе. Прикрепить к узлу MapBuilder.

const R := 90.0
const GROUND_Y := 0.08

var rng := RandomNumberGenerator.new()
var trunk_mesh := CylinderMesh.new()
var crown_mesh := CylinderMesh.new()
var snowcap_mesh := CylinderMesh.new()
var bush_mesh := SphereMesh.new()
var tree_shape := CylinderShape3D.new()
var box_mesh := BoxMesh.new()
var rock_mesh := SphereMesh.new()

var mat_barks: Array = []
var mat_needles: Array = []
var mat_stone: StandardMaterial3D
var mat_gravel: StandardMaterial3D
var mat_rail: StandardMaterial3D
var mat_sleeper: StandardMaterial3D
var mat_truck: StandardMaterial3D
var mat_win: StandardMaterial3D
var mat_win_lit: StandardMaterial3D
var mat_win_red: StandardMaterial3D
var mat_wall: StandardMaterial3D
var mat_wall_khr: StandardMaterial3D
var mat_roof: StandardMaterial3D
var mat_floor_in: StandardMaterial3D
var mat_wood: StandardMaterial3D
var mat_wallpaper: StandardMaterial3D
var mat_furn: StandardMaterial3D
var mat_paper: StandardMaterial3D
var mat_snow: StandardMaterial3D
var mat_snowcap: StandardMaterial3D
var mat_post: StandardMaterial3D
var mat_fence: StandardMaterial3D
var mat_grave: StandardMaterial3D
var mat_dirt: StandardMaterial3D
var mat_loco: StandardMaterial3D
var mat_loco_bright: StandardMaterial3D
var mat_brass: StandardMaterial3D

var _rects: Array = []
var _circles: Array = []
var _paths: Array = []

func _ready() -> void:
	rng.seed = 424242
	box_mesh.size = Vector3.ONE
	trunk_mesh.top_radius = 0.3
	trunk_mesh.bottom_radius = 0.45
	trunk_mesh.height = 4.0
	trunk_mesh.radial_segments = 14
	crown_mesh.top_radius = 0.15
	crown_mesh.bottom_radius = 2.2
	crown_mesh.height = 4.5
	crown_mesh.radial_segments = 12
	crown_mesh.rings = 3
	snowcap_mesh.top_radius = 1.0
	snowcap_mesh.bottom_radius = 1.0
	snowcap_mesh.height = 1.0
	snowcap_mesh.radial_segments = 16
	bush_mesh.radius = 1.0
	bush_mesh.height = 2.0
	bush_mesh.radial_segments = 24
	bush_mesh.rings = 12
	tree_shape.radius = 0.6
	tree_shape.height = 6.0
	rock_mesh.radius = 1.0
	rock_mesh.height = 2.0
	rock_mesh.radial_segments = 24
	rock_mesh.rings = 12
	await get_tree().process_frame
	await get_tree().process_frame
	_make_materials()
	_build_environment()
	_build_paths()
	_build_ground()
	_build_moon()
	_build_station()
	_build_tracks()
	_build_microdistrict()
	_build_church()
	_build_cemetery()
	_build_snowfall()
	_spawn_props()
	_build_forest()
	_build_border()
	print("[MapBuilder] Карта построена: паровоз, луна, интерьеры, снежный лес.")

func _mat(c: Color, em := Color.BLACK, en := 0.0, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	m.specular = 0.4
	if en > 0.0:
		m.emission_enabled = true
		m.emission = em
		m.emission_energy_multiplier = en
	return m

func _make_materials() -> void:
	mat_barks = [
		_mat(Color(0.18, 0.13, 0.09), Color.BLACK, 0.0, 0.95),
		_mat(Color(0.14, 0.12, 0.10), Color.BLACK, 0.0, 0.95)
	]
	mat_needles = [
		_mat(Color(0.05, 0.11, 0.07), Color.BLACK, 0.0, 0.95),
		_mat(Color(0.06, 0.13, 0.08), Color.BLACK, 0.0, 0.95),
		_mat(Color(0.08, 0.15, 0.11), Color.BLACK, 0.0, 0.95),
		_mat(Color(0.10, 0.17, 0.14), Color.BLACK, 0.0, 0.95)
	]
	mat_snowcap = _mat(Color(0.82, 0.86, 0.94), Color.BLACK, 0.0, 0.85)
	mat_stone = _mat(Color(0.22, 0.23, 0.24), Color.BLACK, 0.0, 0.8)
	mat_gravel = _mat(Color(0.32, 0.31, 0.29), Color.BLACK, 0.0, 0.95)
	mat_rail = _mat(Color(0.20, 0.21, 0.23), Color(0.4, 0.45, 0.5), 0.25, 0.35, 0.9)
	mat_sleeper = _mat(Color(0.14, 0.10, 0.07), Color.BLACK, 0.0, 0.95)
	mat_truck = _mat(Color(0.28, 0.15, 0.12), Color.BLACK, 0.0, 0.7)
	mat_win = _mat(Color(0.03, 0.03, 0.04), Color.BLACK, 0.0, 0.3)
	mat_win_lit = _mat(Color(0.9, 0.6, 0.3), Color(1.0, 0.55, 0.25), 0.7, 0.4)
	mat_win_red = _mat(Color(0.6, 0.08, 0.04), Color(1.0, 0.08, 0.03), 1.4, 0.3)
	mat_wall = _mat(Color(0.26, 0.21, 0.17), Color.BLACK, 0.0, 0.9)
	mat_wall_khr = _mat(Color(0.42, 0.42, 0.40), Color.BLACK, 0.0, 0.92)
	mat_roof = _mat(Color(0.12, 0.10, 0.09), Color.BLACK, 0.0, 0.9)
	mat_floor_in = _mat(Color(0.20, 0.18, 0.15), Color.BLACK, 0.0, 0.95)
	mat_wood = _mat(Color(0.28, 0.19, 0.11), Color.BLACK, 0.0, 0.9)
	mat_wallpaper = _mat(Color(0.24, 0.28, 0.22), Color.BLACK, 0.0, 0.95)
	mat_furn = _mat(Color(0.22, 0.15, 0.09), Color.BLACK, 0.0, 0.85)
	mat_paper = _mat(Color(0.55, 0.53, 0.48), Color.BLACK, 0.0, 0.95)
	mat_snow = _mat(Color(0.70, 0.73, 0.80), Color.BLACK, 0.0, 0.95)
	mat_post = _mat(Color(0.18, 0.14, 0.10), Color.BLACK, 0.0, 0.9)
	mat_fence = _mat(Color(0.13, 0.10, 0.07), Color.BLACK, 0.0, 0.9)
	mat_grave = _mat(Color(0.35, 0.36, 0.37), Color.BLACK, 0.0, 0.75)
	mat_dirt = _mat(Color(0.11, 0.09, 0.07), Color.BLACK, 0.0, 1.0)
	mat_loco = _mat(Color(0.05, 0.05, 0.06), Color.BLACK, 0.0, 0.5, 0.65)
	mat_loco_bright = _mat(Color(0.35, 0.36, 0.38), Color.BLACK, 0.0, 0.35, 0.9)
	mat_brass = _mat(Color(0.55, 0.42, 0.18), Color.BLACK, 0.0, 0.3, 0.9)

func _mi(mesh: Mesh, m: StandardMaterial3D, pos: Vector3, scl: Vector3, parent: Node = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi

func _col(pos: Vector3, size: Vector3, parent: Node = self) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.position = pos
	b.add_child(cs)
	parent.add_child(b)

# ---------- Окружение: ночь, туман, луна ----------

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.01, 0.02, 0.05)
	sm.sky_horizon_color = Color(0.03, 0.05, 0.07)
	sm.ground_bottom_color = Color(0.01, 0.01, 0.02)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.2
	env.fog_enabled = true
	env.fog_density = 0.055
	env.fog_sky_affect = 1.0
	env.fog_light_color = Color(0.04, 0.06, 0.06)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var moon_light := DirectionalLight3D.new()
	moon_light.light_color = Color(0.5, 0.6, 0.8)
	moon_light.light_energy = 0.35
	moon_light.rotation_degrees = Vector3(-38, -140, 0)
	moon_light.shadow_enabled = true
	add_child(moon_light)

func _build_moon() -> void:
	# Полумесяц: яркая сфера + тёмная «проба», вырезающая серп.
	var mp := Vector3(-90.0, 110.0, -170.0)
	var moon := SphereMesh.new()
	moon.radius = 11.0
	moon.height = 22.0
	moon.radial_segments = 48
	moon.rings = 24
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = Color(1.0, 1.0, 0.98)
	mm.emission_enabled = true
	mm.emission = Color(1.0, 1.0, 0.95)
	mm.emission_energy_multiplier = 1.6
	_mi(moon, mm, mp, Vector3.ONE)
	var bite := SphereMesh.new()
	bite.radius = 10.2
	bite.height = 20.4
	bite.radial_segments = 48
	bite.rings = 24
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(0.008, 0.014, 0.03)
	var to_center := (Vector3.ZERO - mp).normalized()
	var bp := mp + to_center * 11.0 + Vector3(5.0, 8.0, 0)
	_mi(bite, bm, bp, Vector3.ONE)
	# Мягкое сияние вокруг серпа
	var glow := SphereMesh.new()
	glow.radius = 16.0
	glow.height = 32.0
	glow.radial_segments = 32
	glow.rings = 16
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color = Color(0.85, 0.9, 1.0, 0.05)
	_mi(glow, gm, mp, Vector3.ONE)

# ---------- Полая стена ----------

func _wall(a: Vector3, b: Vector3, height: float, thick: float, m: StandardMaterial3D, parent: Node = self, base := GROUND_Y) -> void:
	var seg_len := a.distance_to(b)
	if seg_len < 0.05:
		return
	var body := StaticBody3D.new()
	var mid := (a + b) * 0.5
	body.position = Vector3(mid.x, base + height * 0.5, mid.z)
	body.rotation.y = -atan2((b - a).z, (b - a).x)
	parent.add_child(body)
	var mi := MeshInstance3D.new()
	mi.mesh = box_mesh
	mi.material_override = m
	mi.scale = Vector3(seg_len, height, thick)
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(seg_len, height, thick)
	cs.shape = sh
	body.add_child(cs)

# ---------- Тропы ----------

func _path(points: Array, w: float, lamps := false, lamp_every := 12.0) -> void:
	var side := 1.0
	for i in range(points.size() - 1):
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		a.y = 0.0
		b.y = 0.0
		_paths.append({"a": a, "b": b, "w": w})
		var seg_len := a.distance_to(b)
		if seg_len < 0.5:
			continue
		var dir := (b - a).normalized()
		var ang := atan2(dir.z, dir.x)
		var steps := int(ceilf(seg_len / 3.0))
		var step_len := seg_len / float(steps)
		for s in range(steps):
			var t := (float(s) + 0.5) / float(steps)
			var mid := a.lerp(b, t)
			var seg := _mi(box_mesh, mat_gravel, Vector3(mid.x, GROUND_Y + 0.05, mid.z), Vector3(step_len, 0.08, w))
			seg.rotation.y = -ang
		if lamps:
			var n := int(seg_len / lamp_every)
			for k in range(1, n + 1):
				var lp := a.lerp(b, float(k) / float(n + 1))
				var perp := Vector3(-dir.z, 0, dir.x) * (w * 0.5 + 0.9) * side
				side = -side
				_streetlamp(lp + perp)

func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _build_paths() -> void:
	# Станция -> двор микрорайона
	_path([Vector3(0, 0, -8), Vector3(0, 0, -26.5)], 3.0, true, 10.0)
	# Поперечная дорожка двора
	_path([Vector3(-36, 0, -26.5), Vector3(36, 0, -26.5)], 2.6, true, 14.0)
	# Подходы к подъездам
	_path([Vector3(-36, 0, -26.5), Vector3(-36, 0, -28.6)], 2.0)
	_path([Vector3(0, 0, -26.5), Vector3(0, 0, -38.6)], 2.0)
	_path([Vector3(36, 0, -26.5), Vector3(36, 0, -28.6)], 2.0)
	# Двор -> церковь
	_path([Vector3(36, 0, -26.5), Vector3(38, 0, -6), Vector3(38, 0, 1.4)], 2.4, true, 16.0)
	# Церковь -> кладбище
	_path([Vector3(38, 0, 22), Vector3(38, 0, 29)], 2.2)
	# Дорожки кладбища
	_path([Vector3(38, 0, 30), Vector3(30, 0, 30), Vector3(30, 0, 42)], 1.8)
	_path([Vector3(38, 0, 30), Vector3(46, 0, 30), Vector3(46, 0, 42)], 1.8)
	# Лесная петля
	_path([Vector3(-36, 0, -26.5), Vector3(-46, 0, -8), Vector3(-48, 0, 10), Vector3(-42, 0, 28), Vector3(-28, 0, 42), Vector3(-6, 0, 46), Vector3(20, 0, 42), Vector3(34, 0, 46)], 2.2, true, 18.0)

func _streetlamp(p: Vector3) -> void:
	var roll := rng.randf()
	var pole := _mi(box_mesh, mat_post, Vector3(p.x, GROUND_Y + 2.4, p.z), Vector3(0.16, 4.8, 0.16))
	if roll < 0.35:
		pole.rotation_degrees.z = rng.randf_range(-14.0, 14.0)
	_col(Vector3(p.x, GROUND_Y + 2.4, p.z), Vector3(0.4, 4.8, 0.4))
	if roll < 0.30:
		_mi(box_mesh, mat_win, Vector3(p.x, GROUND_Y + 4.7, p.z), Vector3(0.45, 0.5, 0.45))
		return
	var head_mat := mat_win_red if roll > 0.88 else mat_win
	_mi(box_mesh, head_mat, Vector3(p.x, GROUND_Y + 4.7, p.z), Vector3(0.5, 0.5, 0.5))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.1, 0.05) if roll > 0.88 else Color(1.0, 0.7, 0.45)
	l.light_energy = 0.9 if roll > 0.88 else 1.3
	l.omni_range = 7.0
	l.position = Vector3(p.x, GROUND_Y + 4.7, p.z)
	add_child(l)

# ---------- Земля ----------

func _build_ground() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0 * R + 40.0, 2.0 * R + 40.0)
	_mi(pm, mat_snow, Vector3(0, GROUND_Y, 0), Vector3.ONE)
	_col(Vector3(0, GROUND_Y - 0.5, 0), Vector3(2.0 * R + 40.0, 1, 2.0 * R + 40.0))
	for i in range(26):
		var a := rng.randf() * TAU
		var r := rng.randf_range(35.0, R - 10.0)
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		if not _free(p):
			continue
		var d := CylinderMesh.new()
		d.top_radius = rng.randf_range(4.0, 9.0)
		d.bottom_radius = d.top_radius
		d.height = 0.05
		d.radial_segments = 24
		_mi(d, mat_dirt, Vector3(p.x, GROUND_Y + 0.04, p.z), Vector3.ONE)

# ---------- Станция ----------

func _build_station() -> void:
	_mi(box_mesh, mat_gravel, Vector3(0, GROUND_Y + 0.28, -5.0), Vector3(26, 0.4, 4.4))
	_col(Vector3(0, GROUND_Y + 0.28, -5.0), Vector3(26, 0.4, 4.4))
	_mi(box_mesh, mat_gravel, Vector3(0, GROUND_Y + 0.15, 5.2), Vector3(26, 0.22, 3.6))
	_col(Vector3(0, GROUND_Y + 0.15, 5.2), Vector3(26, 0.22, 3.6))
	_mi(box_mesh, mat_stone, Vector3(0, GROUND_Y + 0.5, -7.1), Vector3(26, 0.12, 0.2))
	_mi(box_mesh, mat_stone, Vector3(0, GROUND_Y + 0.5, -2.9), Vector3(26, 0.12, 0.2))
	for x in [-11.0, -4.0, 4.0, 11.0]:
		_mi(box_mesh, mat_post, Vector3(x, GROUND_Y + 2.5, -5.6), Vector3(0.35, 4.4, 0.35))
	_mi(box_mesh, mat_roof, Vector3(0, GROUND_Y + 4.85, -5.2), Vector3(26, 0.3, 5.2))
	_mi(box_mesh, mat_snow, Vector3(0, GROUND_Y + 5.05, -5.2), Vector3(26, 0.12, 5.1))
	_mi(box_mesh, mat_wall, Vector3(12, GROUND_Y + 1.6, -6.5), Vector3(2.2, 3.2, 2.2))
	_mi(box_mesh, mat_roof, Vector3(12, GROUND_Y + 3.35, -6.5), Vector3(2.6, 0.3, 2.6))
	_mi(box_mesh, mat_win_red, Vector3(12, GROUND_Y + 2.0, -5.35), Vector3(1.2, 0.7, 0.15))
	_col(Vector3(12, GROUND_Y + 1.6, -6.5), Vector3(2.4, 3.4, 2.4))
	for x in [-10.0, -3.3, 3.3, 10.0]:
		_lantern(Vector3(x, 0, -4.0))
	for i in range(-5, 6):
		var px := float(i) * 12.0
		if absf(px) < 14.0:
			continue
		_mi(box_mesh, mat_post, Vector3(px, GROUND_Y + 3.5, -8.0), Vector3(0.3, 7.0, 0.3))
		_mi(box_mesh, mat_post, Vector3(px, GROUND_Y + 6.4, -4.0), Vector3(0.2, 0.2, 7.0))

func _lantern(p: Vector3) -> void:
	_mi(box_mesh, mat_post, Vector3(p.x, GROUND_Y + 2.2, p.z), Vector3(0.15, 4.4, 0.15))
	_mi(box_mesh, mat_win, Vector3(p.x, GROUND_Y + 4.3, p.z), Vector3(0.45, 0.45, 0.45))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.4)
	l.light_energy = 1.3
	l.omni_range = 8.0
	l.position = Vector3(p.x, GROUND_Y + 4.3, p.z)
	add_child(l)

# ---------- Две колеи + паровоз ----------

func _build_tracks() -> void:
	for c in [-1.5, 1.5]:
		_mi(box_mesh, mat_rail, Vector3(0, GROUND_Y + 0.09, c - 0.75), Vector3(2.0 * R + 20.0, 0.08, 0.12))
		_mi(box_mesh, mat_rail, Vector3(0, GROUND_Y + 0.09, c + 0.75), Vector3(2.0 * R + 20.0, 0.08, 0.12))
		for i in range(-int(R) - 8, int(R) + 9, 3):
			_mi(box_mesh, mat_sleeper, Vector3(float(i), GROUND_Y + 0.04, c), Vector3(0.3, 0.1, 2.4))
	# Скриптовый поезд — на северной колее, если он есть в проекте
	if get_tree().get_nodes_in_group("train").is_empty() and ResourceLoader.exists("res://props/train.gd"):
		var ts: Script = load("res://props/train.gd")
		var t: Node3D = ts.new()
		t.position = Vector3(-20, GROUND_Y + 1.6, -1.5)
		add_child(t)
	# Паровоз с тендером и вагонами — на южной колее у станции
	_build_locomotive(Vector3(26, GROUND_Y, 1.5))

func _build_locomotive(base: Vector3) -> void:
	var L := Node3D.new()
	L.position = base
	add_child(L)
	# Рама и ходовая
	_mi(box_mesh, mat_loco, Vector3(0.5, 0.85, 0), Vector3(7.0, 0.4, 2.6), L)
	for wx in [-1.6, 0.3, 2.2]:
		for wz in [-1.4, 1.4]:
			var wheel := CylinderMesh.new()
			wheel.top_radius = 0.9
			wheel.bottom_radius = 0.9
			wheel.height = 0.28
			wheel.radial_segments = 24
			var w := _mi(wheel, mat_loco, Vector3(wx, 0.98, wz), Vector3.ONE, L)
			w.rotation_degrees.x = 90.0
			var hub := CylinderMesh.new()
			hub.top_radius = 0.25
			hub.bottom_radius = 0.25
			hub.height = 0.34
			hub.radial_segments = 16
			var h := _mi(hub, mat_loco_bright, Vector3(wx, 0.98, wz), Vector3.ONE, L)
			h.rotation_degrees.x = 90.0
	for wz2 in [-1.56, 1.56]:
		_mi(box_mesh, mat_loco_bright, Vector3(0.3, 1.0, wz2), Vector3(4.2, 0.1, 0.08), L)
	for wz3 in [-1.45, 1.45]:
		_mi(box_mesh, mat_loco_bright, Vector3(0.4, 1.6, wz3), Vector3(7.4, 0.08, 0.45), L)
		_mi(box_mesh, mat_loco, Vector3(0.3, 3.1, wz3 * 0.92), Vector3(7.2, 0.06, 0.06), L)
	# Котёл
	var boiler := CylinderMesh.new()
	boiler.top_radius = 1.0
	boiler.bottom_radius = 1.0
	boiler.height = 6.0
	boiler.radial_segments = 32
	var bl := _mi(boiler, mat_loco, Vector3(0.5, 2.55, 0), Vector3.ONE, L)
	bl.rotation_degrees.z = 90.0
	var smokebox := CylinderMesh.new()
	smokebox.top_radius = 1.15
	smokebox.bottom_radius = 1.15
	smokebox.height = 1.3
	smokebox.radial_segments = 32
	var sb := _mi(smokebox, mat_loco, Vector3(-2.6, 2.55, 0), Vector3.ONE, L)
	sb.rotation_degrees.z = 90.0
	var plate := CylinderMesh.new()
	plate.top_radius = 1.05
	plate.bottom_radius = 1.05
	plate.height = 0.25
	plate.radial_segments = 32
	var pl := _mi(plate, mat_rail, Vector3(-3.2, 2.55, 0), Vector3.ONE, L)
	pl.rotation_degrees.z = 90.0
	# Труба с раструбом
	var stack := CylinderMesh.new()
	stack.top_radius = 0.6
	stack.bottom_radius = 0.45
	stack.height = 1.5
	stack.radial_segments = 24
	_mi(stack, mat_loco, Vector3(-1.7, 4.2, 0), Vector3.ONE, L)
	var flare := CylinderMesh.new()
	flare.top_radius = 0.78
	flare.bottom_radius = 0.62
	flare.height = 0.4
	flare.radial_segments = 24
	_mi(flare, mat_loco, Vector3(-1.7, 5.1, 0), Vector3.ONE, L)
	# Купола и свисток
	var dome := SphereMesh.new()
	dome.radius = 0.55
	dome.height = 1.1
	dome.radial_segments = 24
	dome.rings = 12
	_mi(dome, mat_loco, Vector3(-0.3, 3.5, 0), Vector3.ONE, L)
	_mi(dome, mat_loco, Vector3(1.0, 3.5, 0), Vector3.ONE, L)
	var whistle := CylinderMesh.new()
	whistle.top_radius = 0.09
	whistle.bottom_radius = 0.09
	whistle.height = 0.5
	whistle.radial_segments = 12
	_mi(whistle, mat_brass, Vector3(1.7, 3.7, 0.35), Vector3.ONE, L)
	# Будка
	_mi(box_mesh, mat_loco, Vector3(2.8, 2.7, 0), Vector3(2.4, 3.6, 3.2), L)
	_mi(box_mesh, mat_loco, Vector3(2.8, 4.6, 0), Vector3(2.9, 0.25, 3.7), L)
	for wz4 in [-1.63, 1.63]:
		_mi(box_mesh, mat_win, Vector3(2.4, 3.5, wz4), Vector3(0.7, 0.9, 0.08), L)
		_mi(box_mesh, mat_win, Vector3(3.2, 3.5, wz4), Vector3(0.7, 0.9, 0.08), L)
	_mi(box_mesh, mat_win, Vector3(4.02, 3.5, 0), Vector3(0.08, 0.9, 1.2), L)
	# Фара: корпус, линза и направленный свет
	_mi(box_mesh, mat_loco, Vector3(-3.15, 3.95, 0), Vector3(0.5, 0.55, 0.5), L)
	var lens := CylinderMesh.new()
	lens.top_radius = 0.2
	lens.bottom_radius = 0.2
	lens.height = 0.08
	lens.radial_segments = 20
	var ln := _mi(lens, _mat(Color(1.0, 0.9, 0.7), Color(1.0, 0.85, 0.6), 2.5, 0.2), Vector3(-3.42, 3.95, 0), Vector3.ONE, L)
	ln.rotation_degrees.z = 90.0
	var spot := SpotLight3D.new()
	spot.light_color = Color(1.0, 0.85, 0.6)
	spot.light_energy = 3.0
	spot.spot_range = 32.0
	spot.spot_angle = 26.0
	spot.position = Vector3(-3.4, 3.95, 0)
	spot.rotation_degrees.y = 90.0
	L.add_child(spot)
	var hl := OmniLight3D.new()
	hl.light_color = Color(1.0, 0.85, 0.6)
	hl.light_energy = 1.4
	hl.omni_range = 9.0
	hl.position = Vector3(-3.6, 3.95, 0)
	L.add_child(hl)
	# Скотосбрасыватель
	for i in range(9):
		var ang := lerpf(-0.65, 0.65, float(i) / 8.0)
		_mi(box_mesh, mat_loco, Vector3(-3.45 + 0.8 * sin(ang), 0.35 + 0.85 * cos(ang), (i - 4) * 0.27), Vector3(0.09, 1.8, 0.09), L)
	_mi(box_mesh, mat_loco, Vector3(-3.2, 0.5, 0), Vector3(0.5, 0.5, 2.4), L)
	# Дым из трубы
	var smoke := CPUParticles3D.new()
	smoke.position = Vector3(-1.7, 5.5, 0)
	smoke.amount = 90
	smoke.lifetime = 6.0
	smoke.preprocess = 6.0
	smoke.direction = Vector3(0, 1, 0)
	smoke.spread = 15.0
	smoke.gravity = Vector3(0.3, 0.4, 0)
	smoke.initial_velocity_min = 0.8
	smoke.initial_velocity_max = 1.8
	smoke.scale_amount_min = 0.6
	smoke.scale_amount_max = 2.4
	var qm := QuadMesh.new()
	qm.size = Vector2(0.8, 0.8)
	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.albedo_color = Color(0.45, 0.47, 0.5, 0.3)
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.material = qmat
	smoke.mesh = qm
	L.add_child(smoke)
	# Снег на котле, будке и трубе
	_mi(box_mesh, mat_snowcap, Vector3(0.4, 3.62, 0), Vector3(5.6, 0.14, 2.0), L)
	_mi(box_mesh, mat_snowcap, Vector3(2.8, 4.78, 0), Vector3(2.9, 0.14, 3.7), L)
	# Тендер с углём
	_mi(box_mesh, mat_loco, Vector3(5.9, 1.9, 0), Vector3(3.2, 2.4, 2.9), L)
	for cx in [-0.7, 0.0, 0.7]:
		var coal := SphereMesh.new()
		coal.radius = 0.45
		coal.height = 0.9
		coal.radial_segments = 16
		coal.rings = 8
		_mi(coal, _mat(Color(0.03, 0.03, 0.03), Color.BLACK, 0.0, 1.0), Vector3(5.9 + cx, 3.15, rng.randf_range(-0.6, 0.6)), Vector3.ONE, L)
	for wx2 in [4.9, 6.9]:
		for wz5 in [-1.25, 1.25]:
			var tw := CylinderMesh.new()
			tw.top_radius = 0.6
			tw.bottom_radius = 0.6
			tw.height = 0.24
			tw.radial_segments = 20
			var twm := _mi(tw, mat_loco, Vector3(wx2, 0.68, wz5), Vector3.ONE, L)
			twm.rotation_degrees.x = 90.0
	_mi(box_mesh, mat_snowcap, Vector3(5.9, 3.2, -1.2), Vector3(3.2, 0.12, 0.5), L)
	_mi(box_mesh, mat_snowcap, Vector3(5.9, 3.2, 1.2), Vector3(3.2, 0.12, 0.5), L)
	# Два товарных вагона позади тендера
	_freight_wagon(L, 12.3)
	_freight_wagon(L, 19.8)
	# Общая коллизия состава
	_col(base + Vector3(9.0, 1.9, 0), Vector3(27.0, 3.8, 3.3))

func _freight_wagon(parent: Node3D, x: float) -> void:
	_mi(box_mesh, mat_truck, Vector3(x, 1.9, 0), Vector3(6.5, 2.8, 2.6), parent)
	_mi(box_mesh, mat_roof, Vector3(x, 3.38, 0), Vector3(6.9, 0.2, 2.9), parent)
	_mi(box_mesh, mat_snowcap, Vector3(x, 3.55, 0), Vector3(6.8, 0.12, 2.8), parent)
	_mi(box_mesh, mat_loco_bright, Vector3(x - 3.26, 1.9, 0), Vector3(0.08, 2.2, 2.3), parent)
	for wx in [x - 2.2, x + 2.2]:
		for wz in [-1.2, 1.2]:
			var wheel := CylinderMesh.new()
			wheel.top_radius = 0.55
			wheel.bottom_radius = 0.55
			wheel.height = 0.22
			wheel.radial_segments = 20
			var w := _mi(wheel, mat_loco, Vector3(wx, 0.62, wz), Vector3.ONE, parent)
			w.rotation_degrees.x = 90.0

# ---------- Микрорайон: три полые хрущёвки с интерьером ----------

func _build_microdistrict() -> void:
	_rects.append({"x0": -44.0, "x1": 44.0, "z0": -54.0, "z1": -28.0})
	_khrushchevka(Vector3(-28, 0, -34), -8.0, -1)
	_khrushchevka(Vector3(0, 0, -44), 0.0, 1)
	_khrushchevka(Vector3(28, 0, -34), 8.0, -1)
	# Двор: карусель-скелет и лавочки
	_mi(crown_mesh, mat_post, Vector3(-8, GROUND_Y + 1.6, -30), Vector3(0.6, 0.7, 0.6))
	_col(Vector3(-8, GROUND_Y + 1.6, -30), Vector3(1.4, 3.2, 1.4))
	for b in [Vector3(-14, 0, -25), Vector3(6, 0, -25), Vector3(18, 0, -25)]:
		_mi(box_mesh, mat_post, Vector3(b.x, GROUND_Y + 0.45, b.z), Vector3(2.2, 0.15, 0.6))
		_mi(box_mesh, mat_post, Vector3(b.x - 0.9, GROUND_Y + 0.45, b.z - 0.25), Vector3(0.15, 0.9, 0.15))
		_mi(box_mesh, mat_post, Vector3(b.x + 0.9, GROUND_Y + 0.45, b.z - 0.25), Vector3(0.15, 0.9, 0.15))

func _khrushchevka(pos: Vector3, door_rel: float, gen_room: int) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var w := 26.0
	var h := 15.0
	var d := 10.0
	var t := 0.4
	# Полые стены: фасад с дверью обращён к двору (+z)
	_wall(Vector3(-w * 0.5, 0, d * 0.5), Vector3(door_rel - 1.0, 0, d * 0.5), h, t, mat_wall_khr, root)
	_wall(Vector3(door_rel + 1.0, 0, d * 0.5), Vector3(w * 0.5, 0, d * 0.5), h, t, mat_wall_khr, root)
	_wall(Vector3(door_rel - 1.0, 2.4, d * 0.5), Vector3(door_rel + 1.0, 2.4, d * 0.5), h - 2.4, t, mat_wall_khr, root)
	_wall(Vector3(-w * 0.5, 0, -d * 0.5), Vector3(w * 0.5, 0, -d * 0.5), h, t, mat_wall_khr, root)
	_wall(Vector3(-w * 0.5, 0, -d * 0.5), Vector3(-w * 0.5, 0, d * 0.5), h, t, mat_wall_khr, root)
	_wall(Vector3(w * 0.5, 0, -d * 0.5), Vector3(w * 0.5, 0, d * 0.5), h, t, mat_wall_khr, root)
	# Деревянный пол и потолок
	_mi(box_mesh, mat_wood, Vector3(0, GROUND_Y + 0.12, 0), Vector3(w - 0.9, 0.24, d - 0.9), root)
	_col(Vector3(0, GROUND_Y + 0.12, 0), Vector3(w - 0.9, 0.24, d - 0.9), root)
	_mi(box_mesh, mat_floor_in, Vector3(0, GROUND_Y + h - 0.15, 0), Vector3(w - 0.9, 0.3, d - 0.9), root)
	# Перегородки с проходом со стороны коридора
	_wall(Vector3(-6, 0, -d * 0.5 + t), Vector3(-6, 0, d * 0.5 - 3.0), h, t, mat_wallpaper, root)
	_wall(Vector3(6, 0, -d * 0.5 + t), Vector3(6, 0, d * 0.5 - 3.0), h, t, mat_wallpaper, root)
	# Интерьер трёх комнат: левая, средняя, правая
	_furnish(root, -w * 0.5 + t, -6.0 - t, -d * 0.5 + t, d * 0.5 - 3.0, gen_room == -1, Color(0.9, 0.7, 0.4))
	_furnish(root, -6.0 + t, 6.0 - t, -d * 0.5 + t, d * 0.5 - 3.0, gen_room == 0, Color(1.0, 0.15, 0.08))
	_furnish(root, 6.0 + t, w * 0.5 - t, -d * 0.5 + t, d * 0.5 - 3.0, gen_room == 1, Color(0.9, 0.7, 0.4))
	# Кровля, карниз, снежная шапка, антенны
	_mi(box_mesh, mat_roof, Vector3(0, GROUND_Y + h + 0.15, 0), Vector3(w + 0.4, 0.3, d + 0.4), root)
	_mi(box_mesh, mat_wall_khr, Vector3(0, GROUND_Y + h - 0.05, 0), Vector3(w + 0.7, 0.4, d + 0.7), root)
	_mi(box_mesh, mat_snowcap, Vector3(0, GROUND_Y + h + 0.46, 0), Vector3(w + 0.5, 0.22, d + 0.5), root)
	for ax in [-9.0, -3.0, 6.0]:
		_mi(box_mesh, mat_post, Vector3(ax, GROUND_Y + h + 1.6, 2.0), Vector3(0.1, 2.2, 0.1), root)
	# Пилястры и окна на обоих фасадах
	var floors := 5
	var cols := 5
	for f in range(floors):
		var wy := GROUND_Y + 2.0 + 2.8 * float(f)
		for c in range(cols):
			var wx := -w * 0.4 + float(c) * w * 0.2
			var lit := rng.randf() < 0.12
			var wm := mat_win_lit if lit else mat_win
			for zf in [-1.0, 1.0]:
				var win := _mi(box_mesh, wm, Vector3(wx, wy, zf * (d * 0.5 + 0.26)), Vector3(1.5, 1.5, 0.1), root)
				if not lit and rng.randf() < 0.3:
					win.rotation_degrees.z = rng.randf_range(-4.0, 4.0)
			if f < floors - 1 and (c == 1 or c == 3):
				_mi(box_mesh, mat_stone, Vector3(wx, wy - 0.85, d * 0.5 + 0.9), Vector3(2.2, 0.2, 1.4), root)
				_mi(box_mesh, mat_post, Vector3(wx - 1.0, wy - 0.3, d * 0.5 + 1.55), Vector3(0.08, 1.0, 0.08), root)
				_mi(box_mesh, mat_post, Vector3(wx + 1.0, wy - 0.3, d * 0.5 + 1.55), Vector3(0.08, 1.0, 0.08), root)
				_mi(box_mesh, mat_post, Vector3(wx, wy + 0.2, d * 0.5 + 1.55), Vector3(2.1, 0.08, 0.08), root)
	# Козырёк над подъездом
	_mi(box_mesh, mat_roof, Vector3(door_rel, GROUND_Y + 2.7, d * 0.5 + 0.7), Vector3(3.0, 0.15, 1.2), root)
	_mi(box_mesh, mat_post, Vector3(door_rel - 1.2, GROUND_Y + 1.35, d * 0.5 + 1.2), Vector3(0.1, 2.7, 0.1), root)
	_mi(box_mesh, mat_post, Vector3(door_rel + 1.2, GROUND_Y + 1.35, d * 0.5 + 1.2), Vector3(0.1, 2.7, 0.1), root)

func _furnish(root: Node3D, x0: float, x1: float, z0: float, z1: float, has_gen: bool, lamp_color: Color) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	# Лампочка на проводе с потолка
	var ceil_y := GROUND_Y + 14.7
	var bulb_y := GROUND_Y + 3.3
	_mi(box_mesh, mat_post, Vector3(cx, (ceil_y + bulb_y) * 0.5, cz), Vector3(0.04, ceil_y - bulb_y, 0.04), root)
	var bulb := SphereMesh.new()
	bulb.radius = 0.13
	bulb.height = 0.26
	bulb.radial_segments = 16
	bulb.rings = 8
	_mi(bulb, _mat(Color(0.9, 0.75, 0.5), lamp_color, 2.2, 0.3), Vector3(cx, bulb_y, cz), Vector3.ONE, root)
	var il := OmniLight3D.new()
	il.light_color = lamp_color
	il.light_energy = 0.3
	il.omni_range = 5.0
	il.position = Vector3(cx, bulb_y - 0.2, cz)
	root.add_child(il)
	if has_gen:
		return
	# Стол на ножках
	_mi(box_mesh, mat_furn, Vector3(cx, GROUND_Y + 0.76, cz), Vector3(1.6, 0.08, 0.9), root)
	for dx in [-0.7, 0.7]:
		for dz in [-0.35, 0.35]:
			_mi(box_mesh, mat_furn, Vector3(cx + dx, GROUND_Y + 0.38, cz + dz), Vector3(0.08, 0.72, 0.08), root)
	_col(Vector3(cx, GROUND_Y + 0.5, cz), Vector3(1.7, 1.0, 1.0), root)
	# Шкаф у дальней стены
	_mi(box_mesh, mat_furn, Vector3(x0 + 0.45, GROUND_Y + 1.15, z0 + 0.7), Vector3(0.7, 2.3, 1.2), root)
	_col(Vector3(x0 + 0.45, GROUND_Y + 1.15, z0 + 0.7), Vector3(0.8, 2.3, 1.3), root)
	# Кровать с подушкой у боковой стены
	var bed_z := z1 - 1.2
	_mi(box_mesh, mat_furn, Vector3(x1 - 0.7, GROUND_Y + 0.3, bed_z), Vector3(1.2, 0.5, 2.0), root)
	_mi(box_mesh, mat_paper, Vector3(x1 - 0.7, GROUND_Y + 0.62, bed_z + 0.7), Vector3(1.1, 0.22, 0.55), root)
	_col(Vector3(x1 - 0.7, GROUND_Y + 0.35, bed_z), Vector3(1.3, 0.7, 2.1), root)
	# Опрокинутый стул
	_mi(box_mesh, mat_furn, Vector3(cx + 1.4, GROUND_Y + 0.22, cz - 1.6), Vector3(0.5, 0.12, 0.5), root)
	_mi(box_mesh, mat_furn, Vector3(cx + 1.7, GROUND_Y + 0.35, cz - 1.6), Vector3(0.5, 0.5, 0.08), root)
	# Разбросанные бумаги
	for i in range(4):
		var px := rng.randf_range(x0 + 0.6, x1 - 0.6)
		var pz := rng.randf_range(z0 + 0.6, z1 - 0.6)
		var pp := _mi(box_mesh, mat_paper, Vector3(px, GROUND_Y + 0.15, pz), Vector3(0.3, 0.02, 0.4), root)
		pp.rotation.y = rng.randf() * TAU

# ---------- Церковь: полая, с алтарём и свечами ----------

func _build_church() -> void:
	_circles.append({"c": Vector3(38, 0, 14), "r": 11.0})
	var t := 0.5
	_wall(Vector3(34, 0, 7), Vector3(34, 0, 21), 6.0, t, mat_wall)
	_wall(Vector3(42, 0, 7), Vector3(42, 0, 21), 6.0, t, mat_wall)
	_wall(Vector3(34, 0, 21), Vector3(42, 0, 21), 6.0, t, mat_wall)
	_wall(Vector3(34, 0, 7), Vector3(37, 0, 7), 6.0, t, mat_wall)
	_wall(Vector3(39, 0, 7), Vector3(42, 0, 7), 6.0, t, mat_wall)
	_wall(Vector3(37, 2.6, 7), Vector3(39, 2.6, 7), 3.4, t, mat_wall)
	_mi(box_mesh, mat_floor_in, Vector3(38, GROUND_Y + 0.12, 14), Vector3(7.0, 0.24, 13.0))
	_col(Vector3(38, GROUND_Y + 0.12, 14), Vector3(7.0, 0.24, 13.0))
	var il := OmniLight3D.new()
	il.light_color = Color(0.5, 0.45, 0.7)
	il.light_energy = 0.3
	il.omni_range = 7.0
	il.position = Vector3(38, GROUND_Y + 4.5, 14)
	add_child(il)
	# Скамьи
	for z in [11.0, 14.0, 17.0]:
		_mi(box_mesh, mat_wood, Vector3(36, GROUND_Y + 0.45, z), Vector3(2.0, 0.8, 0.5))
		_mi(box_mesh, mat_wood, Vector3(40, GROUND_Y + 0.45, z), Vector3(2.0, 0.8, 0.5))
	# Алтарь со свечами
	_mi(box_mesh, mat_wood, Vector3(38, GROUND_Y + 0.9, 19.5), Vector3(2.4, 1.8, 0.9))
	_col(Vector3(38, GROUND_Y + 0.9, 19.5), Vector3(2.4, 1.8, 0.9))
	for cx2 in [36.8, 38.0, 39.2]:
		var candle := SphereMesh.new()
		candle.radius = 0.07
		candle.height = 0.14
		candle.radial_segments = 12
		candle.rings = 6
		_mi(candle, _mat(Color(1.0, 0.6, 0.2), Color(1.0, 0.45, 0.1), 3.0, 0.3), Vector3(cx2, GROUND_Y + 1.95, 19.2), Vector3.ONE)
	var cl := OmniLight3D.new()
	cl.light_color = Color(1.0, 0.5, 0.15)
	cl.light_energy = 0.6
	cl.omni_range = 5.0
	cl.position = Vector3(38, GROUND_Y + 2.1, 19.0)
	add_child(cl)
	# Кровля, карниз, окна
	var nave_roof := PrismMesh.new()
	nave_roof.size = Vector3(8.6, 3.2, 14.6)
	_mi(nave_roof, mat_roof, Vector3(38, GROUND_Y + 7.6, 14), Vector3.ONE)
	_mi(box_mesh, mat_wall, Vector3(38, GROUND_Y + 6.2, 14), Vector3(9.2, 0.35, 15.2))
	_mi(box_mesh, mat_snowcap, Vector3(38, GROUND_Y + 9.05, 14), Vector3(0.5, 0.12, 14.4))
	for wy in [2.5, 4.5]:
		for z in [10.0, 14.0, 18.0]:
			_mi(box_mesh, mat_win_red, Vector3(33.7, GROUND_Y + wy, z), Vector3(0.12, 1.8, 0.55))
			_mi(box_mesh, mat_win_red, Vector3(42.3, GROUND_Y + wy, z), Vector3(0.12, 1.8, 0.55))
	# Колокольня
	_wall(Vector3(36, 0, 3), Vector3(37.2, 0, 3), 10.0, t, mat_wall)
	_wall(Vector3(38.8, 0, 3), Vector3(40, 0, 3), 10.0, t, mat_wall)
	_wall(Vector3(37.2, 2.6, 3), Vector3(38.8, 2.6, 3), 7.4, t, mat_wall)
	_wall(Vector3(36, 0, 3), Vector3(36, 0, 7), 10.0, t, mat_wall)
	_wall(Vector3(40, 0, 3), Vector3(40, 0, 7), 10.0, t, mat_wall)
	var tower_roof := PrismMesh.new()
	tower_roof.size = Vector3(4.6, 2.0, 4.6)
	_mi(tower_roof, mat_roof, Vector3(38, GROUND_Y + 11.0, 5), Vector3.ONE)
	var spire := CylinderMesh.new()
	spire.top_radius = 0.05
	spire.bottom_radius = 1.5
	spire.height = 4.0
	spire.radial_segments = 32
	_mi(spire, mat_roof, Vector3(38, GROUND_Y + 14.0, 5), Vector3.ONE)
	_mi(box_mesh, mat_post, Vector3(38, GROUND_Y + 16.4, 5), Vector3(0.14, 1.7, 0.14))
	_mi(box_mesh, mat_post, Vector3(38, GROUND_Y + 16.7, 5), Vector3(0.9, 0.14, 0.14))
	var rose := CylinderMesh.new()
	rose.top_radius = 0.8
	rose.bottom_radius = 0.8
	rose.height = 0.14
	rose.radial_segments = 32
	var rose_mi := _mi(rose, mat_win_red, Vector3(38, GROUND_Y + 8.0, 2.7), Vector3.ONE)
	rose_mi.rotation_degrees.x = 90.0
	var gl := OmniLight3D.new()
	gl.light_color = Color(1.0, 0.1, 0.04)
	gl.light_energy = 0.8
	gl.omni_range = 6.0
	gl.position = Vector3(38, GROUND_Y + 4.0, 4.5)
	add_child(gl)

# ---------- Кладбище ----------

func _build_cemetery() -> void:
	_rects.append({"x0": 26.0, "x1": 52.0, "z0": 24.0, "z1": 46.0})
	for z in [24.0, 46.0]:
		var x := 26.0
		while x <= 52.0:
			if z < 25.0 and absf(x - 38.0) < 2.0:
				x += 1.0
				continue
			_mi(box_mesh, mat_post, Vector3(x, GROUND_Y + 0.8, z), Vector3(0.18, 1.6, 0.18))
			x += 3.0
	for x in [26.0, 52.0]:
		var z := 24.0
		while z <= 46.0:
			_mi(box_mesh, mat_post, Vector3(x, GROUND_Y + 0.8, z), Vector3(0.18, 1.6, 0.18))
			z += 3.0
	for z in [24.0, 46.0]:
		_mi(box_mesh, mat_post, Vector3(39, GROUND_Y + 1.3, z), Vector3(26, 0.12, 0.1))
	for i in range(34):
		var gx := rng.randf_range(27.0, 51.0)
		var gz := rng.randf_range(26.0, 45.0)
		var p := Vector3(gx, 0, gz)
		var skip := false
		for seg in _paths:
			if _seg_dist(p, seg["a"], seg["b"]) < seg["w"] * 0.5 + 1.2:
				skip = true
				break
		if skip:
			continue
		_grave(p)
	_streetlamp(Vector3(40.5, 0, 33))

func _grave(p: Vector3) -> void:
	if rng.randf() < 0.7:
		var s := rng.randf_range(0.7, 1.2)
		var g := _mi(box_mesh, mat_grave, Vector3(p.x, GROUND_Y + 0.45 * s, p.z), Vector3(0.7 * s, 0.9 * s, 0.14 * s))
		g.rotation_degrees.y = rng.randf_range(-25.0, 25.0)
		if rng.randf() < 0.35:
			g.rotation_degrees.x = rng.randf_range(55.0, 80.0)
		else:
			# Снежная шапка на стоящей плите
			_mi(box_mesh, mat_snowcap, Vector3(p.x, GROUND_Y + 0.92 * s, p.z), Vector3(0.6 * s, 0.08, 0.12 * s))
		_col(Vector3(p.x, GROUND_Y + 0.5, p.z), Vector3(0.9, 1.0, 0.4))
	else:
		_mi(box_mesh, mat_grave, Vector3(p.x, GROUND_Y + 1.0, p.z), Vector3(0.14, 2.0, 0.14))
		_mi(box_mesh, mat_grave, Vector3(p.x, GROUND_Y + 1.4, p.z), Vector3(0.8, 0.14, 0.14))
		_mi(box_mesh, mat_snowcap, Vector3(p.x, GROUND_Y + 2.02, p.z), Vector3(0.14, 0.08, 0.14))
		_col(Vector3(p.x, GROUND_Y + 1.0, p.z), Vector3(0.3, 2.0, 0.3))

# ---------- Снегопад ----------

func _build_snowfall() -> void:
	var snow := CPUParticles3D.new()
	snow.amount = 1600
	snow.lifetime = 9.0
	snow.preprocess = 9.0
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(R + 10.0, 25.0, R + 10.0)
	snow.position = Vector3(0, 24.0, 0)
	snow.direction = Vector3(0.15, -1.0, 0.1)
	snow.spread = 12.0
	snow.gravity = Vector3(0.1, -0.6, 0.05)
	snow.initial_velocity_min = 0.8
	snow.initial_velocity_max = 2.2
	snow.scale_amount_min = 0.25
	snow.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.09)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.9, 0.93, 1.0)
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = smat
	snow.mesh = q
	add_child(snow)

# ---------- Генераторы и крюки ----------

func _spawn_props() -> void:
	# Четыре генератора внутри зданий: три в комнатах хрущёвок, один в нефе церкви
	var gens := [Vector3(-37.4, 0, -34), Vector3(9.4, 0, -44), Vector3(18.6, 0, -34), Vector3(38, 0, 16), Vector3(-52, 0, -22), Vector3(-12, 0, 36)]
	var hooks := [Vector3(-20, 0, 10), Vector3(16, 0, 14), Vector3(-8, 0, -20), Vector3(44, 0, 0), Vector3(-38, 0, 14), Vector3(6, 0, 38), Vector3(-26, 0, 32)]
	if get_tree().get_nodes_in_group("generator").is_empty() and ResourceLoader.exists("res://props/generator.gd"):
		var gs: Script = load("res://props/generator.gd")
		for p in gens:
			var g: Node3D = gs.new()
			g.position = p
			add_child(g)
	if get_tree().get_nodes_in_group("generator").is_empty():
		for p in gens:
			_decor_gen(p)
	if get_tree().get_nodes_in_group("hook").is_empty() and ResourceLoader.exists("res://props/hook.gd"):
		var hs: Script = load("res://props/hook.gd")
		for p in hooks:
			var h: Node3D = hs.new()
			h.position = p
			add_child(h)
	if get_tree().get_nodes_in_group("hook").is_empty():
		for p in hooks:
			_decor_hook(p)

func _decor_gen(p: Vector3) -> void:
	var g := Node3D.new()
	g.position = p
	add_child(g)
	_mi(box_mesh, mat_gravel, Vector3(0, GROUND_Y + 0.08, 0), Vector3(4, 0.12, 4), g)
	_mi(box_mesh, mat_truck, Vector3(0, GROUND_Y + 1.1, 0), Vector3(1.6, 1.8, 1.6), g)
	_mi(box_mesh, _mat(Color(0.9, 0.35, 0.1), Color(1.0, 0.4, 0.1), 1.4), Vector3(0, GROUND_Y + 2.2, 0), Vector3(0.6, 0.4, 0.6), g)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.45, 0.15)
	l.light_energy = 1.2
	l.omni_range = 7.0
	l.position = Vector3(0, GROUND_Y + 2.6, 0)
	g.add_child(l)

func _decor_hook(p: Vector3) -> void:
	var h := Node3D.new()
	h.position = p
	add_child(h)
	var pole := _mi(trunk_mesh, mat_post, Vector3(0, GROUND_Y + 2.2, 0), Vector3(1, 1.1, 1), h)
	pole.rotation_degrees.z = 4.0
	_mi(box_mesh, mat_post, Vector3(0, GROUND_Y + 4.1, 0.9), Vector3(0.25, 0.25, 2.0), h)
	_mi(box_mesh, _mat(Color(0.8, 0.1, 0.05), Color(1.0, 0.1, 0.05), 1.5), Vector3(0, GROUND_Y + 4.1, 1.9), Vector3(0.4, 0.4, 0.4), h)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.15, 0.1)
	l.light_energy = 1.4
	l.omni_range = 8.0
	l.position = Vector3(0, GROUND_Y + 4.1, 1.9)
	h.add_child(l)

# ---------- Свободное место ----------

func _free(p: Vector3) -> bool:
	if absf(p.z) < 6.0:
		return false
	if absf(p.x) < 22.0 and p.z > -28.0 and p.z < 8.0:
		return false
	for r in _rects:
		if p.x > r["x0"] and p.x < r["x1"] and p.z > r["z0"] and p.z < r["z1"]:
			return false
	for c in _circles:
		if Vector2(p.x, p.z).distance_to(Vector2(c["c"].x, c["c"].z)) < float(c["r"]):
			return false
	for seg in _paths:
		if _seg_dist(p, seg["a"], seg["b"]) < float(seg["w"]) * 0.5 + 2.0:
			return false
	for g in get_tree().get_nodes_in_group("generator"):
		if g.global_position.distance_to(p) < 6.0:
			return false
	for h in get_tree().get_nodes_in_group("hook"):
		if h.global_position.distance_to(p) < 4.0:
			return false
	return true

func _tree(p: Vector3) -> void:
	var t := Node3D.new()
	t.position = p
	t.rotation.y = rng.randf() * TAU
	add_child(t)
	var s := rng.randf_range(0.8, 1.6)
	# Ствол с рёбрами жёсткости по бокам — визуально «толстая» кора
	_mi(trunk_mesh, mat_barks[rng.randi() % mat_barks.size()], Vector3(0, GROUND_Y + 2.0 * s, 0), Vector3(s, s, s), t)
	for rib in range(3):
		var rib_mi := _mi(trunk_mesh, mat_barks[0], Vector3(0, GROUND_Y + 1.9 * s, 0), Vector3(s * 0.55, s * 1.02, s * 0.55), t)
		rib_mi.rotation.y = TAU * float(rib) / 3.0
		rib_mi.position = Vector3(cos(rib_mi.rotation.y) * 0.18 * s, GROUND_Y + 1.9 * s, sin(rib_mi.rotation.y) * 0.18 * s)
	# Сугроб у основания ствола
	_mi(bush_mesh, mat_snowcap, Vector3(0, GROUND_Y + 0.16, 0), Vector3(0.75 * s, 0.22, 0.75 * s), t)
	if rng.randf() < 0.35:
		# Сухостой: голый ствол с обломанными ветками и снегом на ветках
		for b in range(3):
			var br := _mi(box_mesh, mat_barks[0], Vector3(0, GROUND_Y + 3.2 * s + float(b) * 0.8, 0), Vector3(0.1, 1.6, 0.1), t)
			br.rotation_degrees.z = rng.randf_range(30.0, 70.0) * (1.0 if b % 2 == 0 else -1.0)
			br.rotation_degrees.y = rng.randf() * TAU
			_mi(box_mesh, mat_snowcap, Vector3(0.06, GROUND_Y + 3.9 * s + float(b) * 0.8, 0.12), Vector3(0.08, 0.35, 0.09), br)
	else:
		# Живая ёлка: три яруса кроны, каждый со своей снежной шапкой
		var nm: StandardMaterial3D = mat_needles[rng.randi() % mat_needles.size()]
		_mi(crown_mesh, nm, Vector3(0, GROUND_Y + 4.6 * s, 0), Vector3(s, s, s), t)
		_mi(crown_mesh, nm, Vector3(0, GROUND_Y + 6.8 * s, 0), Vector3(s * 0.7, s * 0.8, s * 0.7), t)
		_mi(crown_mesh, nm, Vector3(0, GROUND_Y + 8.6 * s, 0), Vector3(s * 0.45, s * 0.6, s * 0.45), t)
		_mi(snowcap_mesh, mat_snowcap, Vector3(0, GROUND_Y + 5.35 * s, 0), Vector3(2.05 * s, 0.5, 2.05 * s), t)
		_mi(snowcap_mesh, mat_snowcap, Vector3(0, GROUND_Y + 7.45 * s, 0), Vector3(1.42 * s, 0.45, 1.42 * s), t)
		_mi(snowcap_mesh, mat_snowcap, Vector3(0, GROUND_Y + 9.2 * s, 0), Vector3(0.92 * s, 0.4, 0.92 * s), t)
	var b2 := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = tree_shape
	b2.position = Vector3(0, GROUND_Y + 3.0 * s, 0)
	b2.add_child(cs)
	t.add_child(b2)

func _bush(p: Vector3) -> void:
	var t := Node3D.new()
	t.position = p
	t.rotation.y = rng.randf() * TAU
	add_child(t)
	var s := rng.randf_range(0.5, 0.95)
	var nm: StandardMaterial3D = mat_needles[rng.randi() % mat_needles.size()]
	_mi(bush_mesh, nm, Vector3(0, GROUND_Y + 0.6 * s, 0), Vector3(s, s * 0.8, s), t)
	_mi(bush_mesh, nm, Vector3(0.45 * s, GROUND_Y + 0.45 * s, 0.3 * s), Vector3(s * 0.6, s * 0.5, s * 0.6), t)
	_mi(bush_mesh, nm, Vector3(-0.35 * s, GROUND_Y + 0.45 * s, -0.3 * s), Vector3(s * 0.55, s * 0.45, s * 0.55), t)
	# Снежные шапки на макушках куста
	_mi(snowcap_mesh, mat_snowcap, Vector3(0, GROUND_Y + 1.35 * s, 0), Vector3(0.75 * s, 0.3, 0.75 * s), t)
	_mi(snowcap_mesh, mat_snowcap, Vector3(0.45 * s, GROUND_Y + 0.9 * s, 0.3 * s), Vector3(0.5 * s, 0.22, 0.5 * s), t)

func _build_forest() -> void:
	var placed := 0
	var guard := 0
	while placed < 420 and guard < 9000:
		guard += 1
		var a1 := rng.randf() * TAU
		var r := rng.randf_range(16.0, R - 4.0)
		var p := Vector3(cos(a1) * r, 0, sin(a1) * r)
		if not _free(p):
			continue
		placed += 1
		_tree(p)
		# Кусты гуще вдоль троп
	var placed_b := 0
	var guard_b := 0
	while placed_b < 90 and guard_b < 3000:
		guard_b += 1
		var seg: Dictionary = _paths[rng.randi() % _paths.size()]
		var t := rng.randf()
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var seg_w := float(seg["w"])
		var a_v := seg["a"] as Vector3
		var b_v := seg["b"] as Vector3
		var dir := (b_v - a_v).normalized()
		var perp: Vector3 = Vector3(-dir.z, 0, dir.x) * (seg_w * 0.5 + rng.randf_range(0.8, 2.2)) * side
		var bp := a_v.lerp(b_v, t) + perp
		if not _free(bp):
			continue
		placed_b += 1
		_bush(bp)

	# Валуны среди деревьев
	for i in range(55):
		var a2 := rng.randf() * TAU
		var r2 := rng.randf_range(18.0, R - 6.0)
		var p2 := Vector3(cos(a2) * r2, 0, sin(a2) * r2)
		if not _free(p2):
			continue
		var s := rng.randf_range(0.6, 2.2)
		_mi(rock_mesh, mat_stone, Vector3(p2.x, GROUND_Y + 0.4 * s, p2.z), Vector3(s, s * 0.7, s))
		_mi(snowcap_mesh, mat_snowcap, Vector3(p2.x, GROUND_Y + 0.72 * s, p2.z), Vector3(s * 0.7, 0.3, s * 0.7))
		_col(Vector3(p2.x, GROUND_Y + 0.5 * s, p2.z), Vector3(1.6 * s, 1.0 * s, 1.6 * s))

# ---------- Граница: высокий сплошной забор ----------

func _fence_panel(pos: Vector3, rot_y: float) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = rot_y
	add_child(body)
	var mi := MeshInstance3D.new()
	mi.mesh = box_mesh
	mi.material_override = mat_fence
	mi.scale = Vector3(8.0, 5.0, 0.16)
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(8.0, 5.0, 0.4)
	cs.shape = sh
	body.add_child(cs)

func _build_border() -> void:
	var n := 72
	var chord := 2.0 * R * sin(PI / float(n))
	for i in range(n):
		var a := TAU * float(i) / float(n)
		var p := Vector3(cos(a) * R, 0, sin(a) * R)
		_mi(box_mesh, mat_post, p + Vector3(0, GROUND_Y + 2.6, 0), Vector3(0.4, 5.2, 0.4))
		_col(p + Vector3(0, GROUND_Y + 2.6, 0), Vector3(0.6, 5.2, 0.6))
		var amid := a + TAU / float(n) / 2.0
		var pm := Vector3(cos(amid) * R, GROUND_Y + 2.5, sin(amid) * R)
		_fence_panel(pm, -(amid + PI / 2.0))
		var rail_top := _mi(box_mesh, mat_post, Vector3(cos(amid) * R, GROUND_Y + 5.3, sin(amid) * R), Vector3(chord + 0.4, 0.12, 0.12))
		rail_top.rotation.y = -(amid + PI / 2.0)
