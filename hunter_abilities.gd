extends Node
## hunter_abilities.gd — способности Чумного доктора.
## F — «Чумная решётка»: лазерная стена в 15 м перед охотником.
## Прикрепите этот скрипт к узлу-ребёнку игрока с именем HunterAbilities.

const GRID_CD := 20.0        # кулдаун решётки, сек
const GRID_DISTANCE := 15.0  # на каком расстоянии ставится

var _grid_cd := 0.0
var _f_was := false
var _player: Node3D


func _ready() -> void:
	_player = get_parent() as Node3D


func _process(delta: float) -> void:
	_grid_cd = maxf(_grid_cd - delta, 0.0)
	if _player == null or not _player.get("is_hunter"):
		return
	if not _player.is_multiplayer_authority():
		return
	var pressed := Input.is_physical_key_pressed(KEY_F)
	if pressed and not _f_was and _grid_cd <= 0.0:
		_grid_cd = GRID_CD
		_cast_grid.rpc()
	_f_was = pressed


@rpc("authority", "call_local", "reliable")
func _cast_grid() -> void:
	if get_tree().get_first_node_in_group("plague_grid"):
		return   # решётка уже стоит — вторую не ставим
	var dir: Vector3 = -_player.global_transform.basis.z
	dir.y = 0.0
	dir = dir.normalized()
	var grid := PlagueGrid.new()
	get_tree().current_scene.add_child(grid)
	grid.global_position = _player.global_position + dir * GRID_DISTANCE
	grid.global_position.y = 0.0
	grid.rotation.y = atan2(dir.x, dir.z)


# ============================================================
#  Внутренний класс: сама решётка. Живёт 10 секунд.
# ============================================================
class PlagueGrid extends Node3D:

	const LIFETIME := 10.0   # сколько секунд держится
	const WIDTH := 16.0      # ширина, м
	const HEIGHT := 20.0     # высота, м
	const RAGE_TIME := 6.0   # длительность ярости, сек

	var _age := 0.0
	var _mats: Array[StandardMaterial3D] = []
	var _lights: Array[OmniLight3D] = []


	func _ready() -> void:
		add_to_group("plague_grid")
		_build_visuals()
		_build_wall()
		_build_trigger()
		for m in _mats:
			m.emission_energy_multiplier = 0.0   # появляется с эффектом разгорания


	func _process(delta: float) -> void:
		_age += delta
		var k := 1.0
		if _age < 0.5:
			k = _age / 0.5                              # разгорание
		elif _age > LIFETIME - 1.0:
			k = maxf((LIFETIME - _age) / 1.0, 0.0)      # затухание перед исчезновением
		var pulse := 1.0 + 0.25 * sin(_age * 6.0)
		for m in _mats:
			m.emission_energy_multiplier = m.get_meta("base_e", 1.0) * k * pulse
		for l in _lights:
			l.light_energy = 1.4 * k * pulse
		if _age >= LIFETIME:
			queue_free()


	# ---------- Внешний вид (как на референсе: двойная красная сетка) ----------

	func _build_visuals() -> void:
		var red := Color(1.0, 0.08, 0.05)
		# основной слой: вертикальные балки каждые 0.8 м
		var x := -WIDTH / 2.0
		while x <= WIDTH / 2.0 + 0.01:
			_beam(Vector3(x, HEIGHT / 2.0, 0.0), Vector3(0.07, HEIGHT, 0.07), red, 1.6)
			x += 0.8
		# основной слой: горизонтальные балки каждый 1 м
		var y := 0.0
		while y <= HEIGHT + 0.01:
			_beam(Vector3(0.0, y, 0.0), Vector3(WIDTH, 0.07, 0.07), red, 1.6)
			y += 1.0
		# второй слой глубже — эффект многогранности
		x = -WIDTH / 2.0
		while x <= WIDTH / 2.0 + 0.01:
			_beam(Vector3(x, HEIGHT / 2.0, 1.4), Vector3(0.05, HEIGHT, 0.05), red, 0.8)
			x += 1.6
		y = 0.0
		while y <= HEIGHT + 0.01:
			_beam(Vector3(0.0, y, 1.4), Vector3(WIDTH, 0.05, 0.05), red, 0.8)
			y += 2.0
		# пилоны по краям
		_pylon(Vector3(-WIDTH / 2.0, 0.0, 0.0))
		_pylon(Vector3(WIDTH / 2.0, 0.0, 0.0))
		# пульсирующий свет
		for i in 3:
			var l := OmniLight3D.new()
			l.light_color = red
			l.light_energy = 1.4
			l.omni_range = 14.0
			l.position = Vector3(randf_range(-6.0, 6.0), randf_range(4.0, 16.0), 0.7)
			add_child(l)
			_lights.append(l)


	func _beam(pos: Vector3, size: Vector3, color: Color, energy: float) -> void:
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		mi.mesh = mesh
		mi.position = pos
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = color
		m.emission_enabled = true
		m.emission = color
		m.set_meta("base_e", energy)
		mi.material_override = m
		add_child(mi)
		_mats.append(m)


	func _pylon(pos: Vector3) -> void:
		var mi := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.25
		mesh.bottom_radius = 0.35
		mesh.height = HEIGHT + 1.0
		mi.mesh = mesh
		mi.position = pos + Vector3(0, (HEIGHT + 1.0) / 2.0, 0)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.8, 0.05, 0.03)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.1, 0.05)
		m.set_meta("base_e", 2.2)
		mi.material_override = m
		add_child(mi)
		_mats.append(m)


	# ---------- Стена: не пускает выживших, пропускает охотника ----------

	func _build_wall() -> void:
		var body := StaticBody3D.new()
		body.collision_layer = 4   # слой изоляции: маска выживших (7) учитывает, охотника (3) — нет
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(WIDTH, HEIGHT, 0.4)
		col.shape = shape
		col.position = Vector3(0, HEIGHT / 2.0, 0)
		body.add_child(col)
		add_child(body)


	# ---------- Ярость при проходе охотника ----------

	func _build_trigger() -> void:
		var area := Area3D.new()
		area.position = Vector3(0, HEIGHT / 2.0, 0)
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(WIDTH, HEIGHT, 1.2)
		col.shape = shape
		area.add_child(col)
		area.body_entered.connect(_on_body)
		add_child(area)


	func _on_body(body: Node3D) -> void:
		if not body is CharacterBody3D:
			return
		if not body.get("is_hunter"):
			return
		if not body.is_multiplayer_authority():
			return   # ярость видит только сам охотник
		_apply_rage(body)


	func _apply_rage(h: CharacterBody3D) -> void:
		var now := Time.get_ticks_msec() / 1000.0
		h.set_meta("rage_mult", 1.06)              # +6% к скорости
		h.set_meta("rage_until", now + RAGE_TIME)
		_start_rage_visual(h)
		_ensure_roar(h)
		h.get_node("RageRoar").play()


	func _start_rage_visual(h: CharacterBody3D) -> void:
		if not h.has_node("RageOverlay"):
			var layer := CanvasLayer.new()
			layer.name = "RageOverlay"
			layer.layer = 20
			var rect := ColorRect.new()
			rect.name = "Rect"
			rect.color = Color(0.45, 0.01, 0.0)    # кровь на весь экран
			rect.set_anchors_preset(Control.PRESET_FULL_RECT)
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rect.modulate.a = 0.0
			layer.add_child(rect)
			h.add_child(layer)
		var rect: ColorRect = h.get_node("RageOverlay/Rect")
		if h.has_meta("rage_tween"):
			var old: Tween = h.get_meta("rage_tween")
			if old and old.is_valid():
				old.kill()
		var tw := h.create_tween()
		h.set_meta("rage_tween", tw)
		tw.tween_property(rect, "modulate:a", 0.55, 0.4)
		tw.tween_interval(RAGE_TIME - 1.2)
		tw.tween_property(rect, "modulate:a", 0.0, 0.8)
		tw.tween_callback(_rage_end.bind(h))


	func _rage_end(h: CharacterBody3D) -> void:
		var now := Time.get_ticks_msec() / 1000.0
		if h.get_meta("rage_until", 0.0) <= now + 0.05:
			h.remove_meta("rage_mult")
			if h.has_node("RageOverlay"):
				h.get_node("RageOverlay").queue_free()


	# ---------- Рёв (звук генерируется кодом, файлы не нужны) ----------

	func _ensure_roar(h: CharacterBody3D) -> void:
		if not h.has_node("RageRoar"):
			var p := AudioStreamPlayer.new()
			p.name = "RageRoar"
			p.stream = _make_roar()
			p.volume_db = 4.0
			h.add_child(p)


	func _make_roar() -> AudioStreamWAV:
		var rate := 22050
		var n := int(rate * 1.4)
		var bytes := PackedByteArray()
		bytes.resize(n)
		for i in n:
			var t := float(i) / float(rate)
			var env := pow(sin(PI * t / 1.4), 0.6)
			var low := sin(TAU * (18.0 + 30.0 * t) * t)   # низкий гул с нарастанием тона
			var noise := randf() * 2.0 - 1.0
			var v := (low * 0.7 + noise * 0.4) * env * 0.9
			bytes[i] = int(clampf(v, -1.0, 1.0) * 120.0)
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_8_BITS
		wav.mix_rate = rate
		wav.stereo = false
		wav.data = bytes
		return wav
