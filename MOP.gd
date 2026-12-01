extends Node
## hunter_abilities.gd — способности Чумного доктора.
## F — «Чумная решётка»: лазерная стена в 15 м перед охотником.
## G — «Великая мор»: 10 сек генераторы теряют 3%/сек,
##     выжившие не могут НАЧИНАТЬ новую починку (продолжать — можно).
## Визуал: красная сетка над всей картой, затемнение экрана, нарастающий гул.
## Кулдаун: 60 сек.

const GRID_CD := 20.0        # кулдаун решётки, сек
const GRID_DISTANCE := 15.0  # на каком расстоянии ставится решётка
const MOR_CD := 60.0         # кулдаун Великой мор, сек
const MOR_TIME := 10.0       # длительность Великой мор, сек
const MOR_DECAY := 3.0       # потеря прогресса генераторов, %/сек

var _grid_cd := 0.0
var _mor_cd := 0.0
var _f_was := false
var _g_was := false
var _player: Node3D


func _ready() -> void:
	_player = get_parent() as Node3D


func _process(delta: float) -> void:
	_grid_cd = maxf(_grid_cd - delta, 0.0)
	_mor_cd = maxf(_mor_cd - delta, 0.0)
	if _player == null or not _player.get("is_hunter"):
		return
	if not _player.is_multiplayer_authority():
		return

	# --- F: решётка ---
	var f := Input.is_physical_key_pressed(KEY_F)
	if f and not _f_was and _grid_cd <= 0.0:
		_grid_cd = GRID_CD
		_cast_grid.rpc()
	_f_was = f

	# --- G: Великая мор ---
	var g := Input.is_physical_key_pressed(KEY_G)
	if g and not _g_was and _mor_cd <= 0.0:
		_mor_cd = MOR_CD
		_cast_mor.rpc()
	_g_was = g


# ============================================================
#  Чумная решётка
# ============================================================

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
#  Великая мор
# ============================================================

@rpc("any_peer", "call_local", "reliable")
func _cast_mor() -> void:
	if GameState.mor_active:
		return   # мор уже идёт — второй раз не включаем
	GameState.mor_active = true
	get_tree().call_group("players", "show_msg",
		"ВЕЛИКАЯ МОР! Генераторы теряют прогресс, чинку не начать!")
	var fx := MorFx.new()
	get_tree().current_scene.add_child(fx)
	get_tree().create_timer(MOR_TIME).timeout.connect(_end_mor.rpc)


@rpc("any_peer", "call_local", "reliable")
func _end_mor() -> void:
	GameState.mor_active = false
	for fx in get_tree().get_nodes_in_group("mor_fx"):
		fx.fade_out()


# ============================================================
#  Внутренний класс: решётка. Живёт 10 секунд.
# ============================================================
class PlagueGrid extends Node3D:

	const LIFETIME := 10.0
	const WIDTH := 16.0
	const HEIGHT := 20.0
	const RAGE_TIME := 6.0

	var _age := 0.0
	var _mats: Array[StandardMaterial3D] = []
	var _lights: Array[OmniLight3D] = []


	func _ready() -> void:
		add_to_group("plague_grid")
		_build_visuals()
		_build_wall()
		_build_trigger()
		for m in _mats:
			m.emission_energy_multiplier = 0.0


	func _process(delta: float) -> void:
		_age += delta
		var k := 1.0
		if _age < 0.5:
			k = _age / 0.5
		elif _age > LIFETIME - 1.0:
			k = maxf((LIFETIME - _age) / 1.0, 0.0)
		var pulse := 1.0 + 0.25 * sin(_age * 6.0)
		for m in _mats:
			m.emission_energy_multiplier = m.get_meta("base_e", 1.0) * k * pulse
		for l in _lights:
			l.light_energy = 1.4 * k * pulse
		if _age >= LIFETIME:
			queue_free()


	func _build_visuals() -> void:
		var red := Color(1.0, 0.08, 0.05)
		var x := -WIDTH / 2.0
		while x <= WIDTH / 2.0 + 0.01:
			_beam(Vector3(x, HEIGHT / 2.0, 0.0), Vector3(0.07, HEIGHT, 0.07), red, 1.6)
			x += 0.8
		var y := 0.0
		while y <= HEIGHT + 0.01:
			_beam(Vector3(0.0, y, 0.0), Vector3(WIDTH, 0.07, 0.07), red, 1.6)
			y += 1.0
		x = -WIDTH / 2.0
		while x <= WIDTH / 2.0 + 0.01:
			_beam(Vector3(x, HEIGHT / 2.0, 1.4), Vector3(0.05, HEIGHT, 0.05), red, 0.8)
			x += 1.6
		y = 0.0
		while y <= HEIGHT + 0.01:
			_beam(Vector3(0.0, y, 1.4), Vector3(WIDTH, 0.05, 0.05), red, 0.8)
			y += 2.0
		_pylon(Vector3(-WIDTH / 2.0, 0.0, 0.0))
		_pylon(Vector3(WIDTH / 2.0, 0.0, 0.0))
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


	func _build_wall() -> void:
		var body := StaticBody3D.new()
		body.collision_layer = 4
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(WIDTH, HEIGHT, 0.4)
		col.shape = shape
		col.position = Vector3(0, HEIGHT / 2.0, 0)
		body.add_child(col)
		add_child(body)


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
			return
		_apply_rage(body)


	func _apply_rage(h: CharacterBody3D) -> void:
		var now := Time.get_ticks_msec() / 1000.0
		h.set_meta("rage_mult", 1.06)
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
			rect.color = Color(0.45, 0.01, 0.0)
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
			var low := sin(TAU * (18.0 + 30.0 * t) * t)
			var noise := randf() * 2.0 - 1.0
			var v := (low * 0.7 + noise * 0.4) * env * 0.9
			bytes[i] = int(clampf(v, -1.0, 1.0) * 120.0)
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_8_BITS
		wav.mix_rate = rate
		wav.stereo = false
		wav.data = bytes
		return wav


# ============================================================
#  Внутренний класс: эффекты Великой мор (сетка, затемнение, гул)
# ============================================================
class MorFx extends Node3D:

	var _age := 0.0
	var _mat: ShaderMaterial
	var _fade := 0.0     # 0..1 яркость эффектов
	var _fading_out := false
	var _hum: AudioStreamPlayer
	var _rect: ColorRect


	func _ready() -> void:
		add_to_group("mor_fx")
		_build_world_grid()
		_build_overlay()
		_build_hum()


	func _build_world_grid() -> void:
		# Огромная красная сетка-плоскость над всей картой
		var mi := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(400.0, 400.0)
		mi.mesh = plane
		mi.position = Vector3(0, 0.6, 0)
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled;
void fragment() {
	vec2 uv = UV * 50.0;
	vec2 g = abs(fract(uv) - 0.5);
	float line = smoothstep(0.42, 0.5, max(g.x, g.y));
	float glow = 1.2 + 0.6 * sin(TIME * 3.0);
	ALBEDO = vec3(1.0, 0.05, 0.02);
	EMISSION = vec3(1.0, 0.08, 0.03) * line * glow;
}
"""
		_mat = ShaderMaterial.new()
		_mat.shader = sh
		mi.material_override = _mat
		add_child(mi)


	func _build_overlay() -> void:
		# Затемнение интерфейса у всех игроков
		var layer := CanvasLayer.new()
		layer.layer = 15
		_rect = ColorRect.new()
		_rect.color = Color(0.12, 0.0, 0.0)
		_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_rect.modulate.a = 0.0
		layer.add_child(_rect)
		add_child(layer)


	func _build_hum() -> void:
		# Нарастающий низкий гул, 10 секунд, генерируется кодом
		var rate := 22050
		var n := int(rate * 10.0)
		var bytes := PackedByteArray()
		bytes.resize(n)
		for i in n:
			var t := float(i) / float(rate)
			var env := clampf(t / 1.0, 0.0, 1.0)                       # нарастание
			if t > 8.5:
				env = clampf((10.0 - t) / 1.5, 0.0, 1.0)               # затухание
			var drone := sin(TAU * 55.0 * t) * 0.5
			var beat := sin(TAU * 4.0 * t) * 0.25                      # «пульс»
			var v := (drone + beat) * env
			bytes[i] = int(clampf(v, -1.0, 1.0) * 100.0)
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_8_BITS
		wav.mix_rate = rate
		wav.stereo = false
		wav.data = bytes
		_hum = AudioStreamPlayer.new()
		_hum.stream = wav
		_hum.volume_db = 6.0
		add_child(_hum)
		_hum.play()


	func _process(delta: float) -> void:
		_age += delta
		if not _fading_out:
			_fade = clampf(_fade + delta / 1.5, 0.0, 1.0)              # проявление 1.5 сек
		_rect.modulate.a = _fade * 0.45
		if _mat != null:
			_mat.set_shader_parameter("grid_strength", 1.0)            # шейдер пульсирует сам по TIME


	func fade_out() -> void:
		_fading_out = true
		var tw := create_tween()
		tw.tween_property(_rect, "modulate:a", 0.0, 0.8)
		tw.tween_callback(queue_free)
