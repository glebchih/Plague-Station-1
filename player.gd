class_name PlayerBody
extends CharacterBody3D
## Игрок: движение, камера от первого лица, ввод, синхронизация.
## Сервер (match.gd) управляет состоянием через RPC: rpc_state, rpc_set_pos, rpc_apply_impulse,
## rpc_set_effect (множитель скорости/стан). Локальный игрок шлёт позицию сам.

const GRAV := 18.0
const ST_ALIVE := 0
const ST_DOWNED := 1
const ST_HOOKED := 2
const ST_DEAD := 3
const ST_ESCAPED := 4

var net_id := 1
var char_id := "einstein"
var is_hunter := false
var state := ST_ALIVE
var net_speed_mult := 1.0
var net_stun := 0.0
var attack_cd := 0.0
var prompt_text := ""
var match_node: Node = null

var _cam: Camera3D
var _pitch := 0.0
var _shake := 0.0
var _base_mask := 0
var _in_cloud := false
var throw_cd := 0.0

func _ready() -> void:
	collision_layer = 2
	_base_mask = 1 | 4 | 16 | 128 # мир, препятствия, барьеры, граница карты
	if is_hunter:
		_base_mask = 1 | 4 | 128 # охотник проходит сквозь барьеры «Изоляции»
	collision_mask = _base_mask
	set_multiplayer_authority(net_id)
	_build_body()
	if EventBus.has_signal("danger_changed"):
		EventBus.danger_changed.connect(_on_danger)

func _build_body() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.9
	add_child(col)

	var mesh := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.35
	cm.height = 1.7
	mesh.mesh = cm
	var mat := StandardMaterial3D.new()
	if is_hunter:
		mat.albedo_color = Color(0.08, 0.10, 0.09)
		mat.emission_enabled = true
		mat.emission = Color(0.10, 0.35, 0.20)
		mat.emission_energy_multiplier = 0.5
	else:
		mat.albedo_color = Color(0.35, 0.42, 0.45)
	mesh.material_override = mat
	mesh.position.y = 0.9
	add_child(mesh)

	var label := Label3D.new()
	label.text = Characters.get_char(char_id)["name"]
	label.font_size = 40
	label.pixel_size = 0.004
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.15
	label.modulate = Color(0.9, 0.3, 0.3) if is_hunter else Color(0.6, 0.9, 0.6)
	add_child(label)

	if net_id == multiplayer.get_unique_id():
		_cam = Camera3D.new()
		_cam.position = Vector3(0, 1.6, 0)
		add_child(_cam)
		_cam.current = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_try_throw()
	if net_id != multiplayer.get_unique_id():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * 0.0025)
		_pitch = clampf(_pitch - event.relative.y * 0.0025, -1.3, 1.3)
		if _cam:
			_cam.rotation.x = _pitch
	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
	attack_cd = maxf(0.0, attack_cd - delta)
	net_stun = maxf(0.0, net_stun - delta)
	if net_id != multiplayer.get_unique_id():
		return
	if state == ST_HOOKED or state == ST_DEAD or state == ST_ESCAPED:
		return # висит/мёртв: позицию ведут крюк и сервер
	velocity.x = 0.0
	velocity.z = 0.0
	_apply_gravity(delta)
	move_and_slide()
	if _shake > 0.0 and _cam:
		_shake -= delta
		_cam.position = Vector3(randf_range(-0.05, 0.05), 1.6 + randf_range(-0.05, 0.05), 0)
	elif _cam:
		_cam.position = Vector3(0, 1.6, 0)
	if state != ST_ALIVE:
		return
	if match_node:
		_update_prompt()
	var input := Vector2.ZERO
	if net_stun <= 0.0:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := transform.basis * Vector3(input.x, 0.0, input.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var base_speed := 5.6 if is_hunter else 4.0
	velocity.x = dir.x * base_speed * net_speed_mult
	velocity.z = dir.z * base_speed * net_speed_mult
	_apply_gravity(delta)
	move_and_slide()
	rpc_net_pos.rpc(global_position, rotation.y)
	_local_actions()

func _on_danger(on: bool) -> void:
	if on:
		_shake = 0.35

func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAV * delta
	else:
		velocity.y = 0.0

func _local_actions() -> void:
	if not match_node:
		return
	if Input.is_action_just_pressed("attack") and is_hunter and attack_cd <= 0.0:
		attack_cd = 3.0
		match_node.rpc_attack.rpc()
	if Input.is_action_just_pressed("interact"):
		match_node.rpc_interact.rpc()
	if Input.is_action_just_released("interact"):
		match_node.rpc_stop_interact.rpc()
	var acts := ["", "ability1", "ability2", "ability3", "ability4"]
	for slot in range(1, 5):
		if Input.is_action_just_pressed(acts[slot]):
			match_node.rpc_use_ability.rpc(slot, _aim_point())

func _aim_point() -> Vector3:
	var from := _cam.global_position if _cam else global_position + Vector3(0, 1.6, 0)
	var fwd := -_cam.global_transform.basis.z if _cam else -global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(from, from + fwd * 10.0, 1 | 4)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		return hit["position"]
	return from + fwd * 10.0

# ---------- СЕРВЕР -> ЭТОТ ИГРОК ----------

@rpc("any_peer", "call_remote", "unreliable")
func rpc_net_pos(p: Vector3, yaw: float) -> void:
	if net_id == multiplayer.get_unique_id():
		return # свою позицию не перебиваем
	global_position = p
	rotation.y = yaw

@rpc("any_peer", "call_remote", "reliable")
func rpc_set_state(s: int) -> void:
	state = s
	visible = s != ST_DEAD and s != ST_ESCAPED

@rpc("any_peer", "call_local", "unreliable")
func rpc_apply_impulse(v: Vector3) -> void:
	velocity += v

@rpc("any_peer", "call_local", "unreliable")
func rpc_set_effect(eff_speed: float, stun: float, in_cloud: bool) -> void:
	net_speed_mult = eff_speed
	net_stun = maxf(net_stun, stun)
	_in_cloud = in_cloud
	collision_mask = _base_mask

@rpc("any_peer", "call_local", "unreliable")
func rpc_set_pos(p: Vector3) -> void:
	if net_id != multiplayer.get_unique_id():
		return
	global_position = p

@rpc("any_peer", "call_local", "reliable")
func rpc_zone_flag(vid: int, flag: String, on: bool) -> void:
	if vid != multiplayer.get_unique_id():
		return
	if flag == "danger" and EventBus.has_signal("danger_changed"):
		EventBus.danger_changed.emit(on)

@rpc("any_peer", "call_local", "reliable")
func rpc_dash(on: bool) -> void:
	if on:
		collision_mask = _base_mask & ~4 # сквозь препятствия, граница остаётся
	else:
		collision_mask = _base_mask

# ---------- ПОДСКАЗКА ВЗАИМОДЕЙСТВИЯ ----------

func _update_prompt() -> void:
	prompt_text = ""
	if state != ST_ALIVE:
		return
	if is_hunter:
		for id in match_node.players:
			if id == net_id:
				continue
			var p: PlayerBody = match_node.players[id]
			if match_node.st[id]["state"] == ST_DOWNED and global_position.distance_to(p.global_position) < 2.2:
				prompt_text = "E — поднять выжившего"
				return
		if match_node.carry_id == net_id:
			for h in match_node.hooks:
				if global_position.distance_to(h.global_position) < 2.5:
					prompt_text = "E — повесить на крюк"
					return
		return
	# выживший
	if match_node.power:
		for t in match_node.trains:
			if global_position.distance_to(t.global_position) < 4.0:
				prompt_text = "E — сесть в поезд (15 сек)"
				return
	for g in match_node.gens:
		if not g.finished and global_position.distance_to(g.global_position) < 3.0:
			prompt_text = "E — чинить генератор"
			return
	for id in match_node.players:
		if id == net_id:
			continue
		var p: PlayerBody = match_node.players[id]
		var s: Dictionary = match_node.st[id]
		if s["state"] == ST_HOOKED:
			for h in match_node.hooks:
				if h.occupant_net_id == id and global_position.distance_to(h.global_position) < 3.0:
					prompt_text = "E — СПАСАТЬ (1 сек!)"
					return
		if s["state"] == ST_DOWNED and global_position.distance_to(p.global_position) < 2.5:
			prompt_text = "E — лечить (18 сек)"
			return
			


func _process(delta: float) -> void:
	if throw_cd > 0.0:
		throw_cd -= delta

func _try_throw() -> void:
	if char_id != "doctor": # если у вас переменная называется иначе — подставьте её
		return
	if throw_cd > 0.0:
		return
	throw_cd = 0.8 # перезарядка, чтобы не превращать доктора в пулемёт

	var script := load("res://scripts/props/syringe_projectile.gd")
	var p := Area3D.new()
	p.set_script(script)
	get_tree().current_scene.add_child(p)

	var dir := -global_transform.basis.z
	if dir.length() < 0.1:
		dir = Vector3.FORWARD
	dir = dir.normalized()
	p.position = global_position + dir * 0.8 + Vector3.UP * 1.4
	p.look_at(p.position + dir, Vector3.UP)
	p.velocity = dir * 22.0
	p.thrower = self
	print("[SYRINGE] Бросок, скорость: ", p.velocity.length())
