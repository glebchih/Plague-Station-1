extends Node3D
var debug_solo := true
## Ядро матча. СЕРВЕР — единственный авторитет: урон, каналы, крюки, способности, победа.
## Клиенты только двигают своих персонажей и шлют намерения (удар/E/способность).

const MAX_HP := 10.0
const HIT_DMG := 4.0
const ATTACK_RANGE := 2.3
const HOOK_TIME := 60.0
const HEAL_TIME := 18.0
const RESCUE_TIME := 1.0
const BOARD_TIME := 15.0
const GEN_COUNT := 5
const WIN_BOARD := 3

const ST_ALIVE := 0
const ST_DOWNED := 1
const ST_HOOKED := 2
const ST_DEAD := 3
const ST_ESCAPED := 4

const GEN_POS := [
	Vector3(-14, 0, -14), Vector3(14, 0, -14), Vector3(-14, 0, 14),
	Vector3(14, 0, 14), Vector3(0, 0, 0),
]
const HOOK_POS := [
	Vector3(-12, 0, 6), Vector3(12, 0, 6),
	Vector3(-26, 0, -16), Vector3(26, 0, -16),
	Vector3(-26, 0, 18), Vector3(26, 0, 18),
	Vector3(6, 0, -34), Vector3(0, 0, 34),
]
const TRAIN_POS := [Vector3(0, 0, -22), Vector3(0, 0, 22)]
const SPAWN_POS := [Vector3(-20, 0, 20), Vector3(-16, 0, 20), Vector3(-12, 0, 20), Vector3(-8, 0, 20), Vector3(-4, 0, 20)]
const ARENA := 38.0

var players := {}   # net_id -> PlayerBody
var st := {}        # net_id -> {hp, state, hooks, char, effects, decay}
var channels := {}  # net_id (кто каналы держит) -> {type, prog, target}
var hooks: Array = []
var gens: Array = []
var trains: Array = []
var gens_done := 0
var power := false
var boarded := 0
var cool := {}          # net_id -> {ability_id: time_left}
var carry_id := -1
var zones := []         # {kind, node, r, t}
var barriers: Array = []
var mor_left := 0.0
var chase := {"target": -1, "t": 0.0, "lost": 0.0, "used": false}
var adapt := {}         # net_id -> sec без урона
var syringe_pending := {} # net_id -> sec до отложенного урона
var danger_acc := 0.0
var match_over := false
var hud: CanvasLayer = null

func _ready() -> void:
	if multiplayer.multiplayer_peer == null:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
		return
	_build_world()
	if multiplayer.is_server():
		var list := _serialize_spawn()
		rpc_spawn_all.rpc(list) # call_local: сервер тоже заспавнит
		rpc("rpc_cool_all", _serialize_cool())
	_ensure_hud()

# ================= МИР =================

func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.03, 0.03)
	e.fog_enabled = true
	e.fog_light_color = Color(0.08, 0.12, 0.11)
	e.fog_density = 0.045
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.15, 0.2, 0.2)
	e.ambient_light_energy = 0.25
	env.environment = e
	add_child(env)

	var floor_node := MeshInstance3D.new()
	var fm := PlaneMesh.new()
	fm.size = Vector2(96, 96)
	floor_node.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.13, 0.14, 0.13)
	floor_node.material_override = fmat
	add_child(floor_node)

	var fcol := StaticBody3D.new()
	var fshape := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(96, 0.5, 96)
	fshape.shape = fbox
	fshape.position.y = -0.25
	fcol.collision_layer = 1
	fcol.add_child(fshape)
	add_child(fcol)

	for i in 4:
		var w := StaticBody3D.new()
		var ws := CollisionShape3D.new()
		var wb := BoxShape3D.new()
		var size := Vector3(96, 6, 1) if i % 2 == 0 else Vector3(1, 6, 96)
		wb.size = size
		ws.shape = wb
		w.collision_layer = 128 # слой 8: граница карты — не проходима даже рывком
		ws.position = [Vector3(0, 3, -48), Vector3(0, 3, 48), Vector3(-48, 3, 0), Vector3(48, 3, 0)][i]
		w.add_child(ws)
		var wm := MeshInstance3D.new()
		var wbm := BoxMesh.new()
		wbm.size = size
		wm.mesh = wbm
		var wmat := StandardMaterial3D.new()
		wmat.albedo_color = Color(0.16, 0.17, 0.16)
		wm.material_override = wmat
		wm.position = ws.position
		w.add_child(wm)
		add_child(w)

	# препятствия: вагоны-контейнеры и ящики (слой 3 — сквозь них идёт рывок Ньютона)
	var obst := [
		Vector3(-10, 0, -6), Vector3(10, 0, -6), Vector3(-10, 0, 6), Vector3(10, 0, 6),
		Vector3(-6, 0, -16), Vector3(6, 0, -16), Vector3(-6, 0, 16), Vector3(6, 0, 16),
		Vector3(-20, 0, 0), Vector3(20, 0, 0), Vector3(0, 0, -14), Vector3(0, 0, 14),
		Vector3(-18, 0, -10), Vector3(18, 0, -10), Vector3(-18, 0, 10), Vector3(18, 0, 10),
	]
	for pos in obst:
		var box := StaticBody3D.new()
		var bs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(3, 2.6, 2)
		bs.shape = sh
		bs.position.y = 1.3
		box.collision_layer = 4
		box.add_child(bs)
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3, 2.6, 2)
		m.mesh = bm
		var om := StandardMaterial3D.new()
		om.albedo_color = Color(0.2, 0.18, 0.15)
		m.material_override = om
		m.position.y = 1.3
		box.add_child(m)
		box.position = pos
		add_child(box)

	for i in GEN_COUNT:
		var g := preload("res://scripts/props/generator.gd").new()
		g.gen_id = i
		g.position = GEN_POS[i]
		add_child(g)
		gens.append(g)

	for pos in HOOK_POS:
		var h := preload("res://scripts/props/hook.gd").new()
		h.position = pos
		
		add_child(h)
		hooks.append(h)
		_dress_hook(h)

	for pos in TRAIN_POS:
		var t := preload("res://scripts/props/train.gd").new()
		t.position = pos
		add_child(t)
		t.boarded.connect(_on_train_boarded)
		trains.append(t)

	var dir_light := DirectionalLight3D.new()
	dir_light.light_energy = 0.15
	dir_light.light_color = Color(0.5, 0.6, 0.7)
	dir_light.rotation_degrees = Vector3(-40, 30, 0)
	add_child(dir_light)

# ================= СПАВН =================

func _serialize_spawn() -> Array:
	var list := []
	print("[SPAWN] solo_mode=", Matchmaker.solo_mode, ", solo_role=", Matchmaker.solo_role, ", персонаж в меню: ", GameState.local_character)
	if Matchmaker.solo_mode:
		if Matchmaker.solo_role == "hunter":
			list.append([1, "doctor"])
		else:
			var cid: String = GameState.local_character
			if cid == "doctor":
				cid = "einstein"
			list.append([1, cid])
		return list
	list.append([1, "doctor"])
	for id in multiplayer.get_peers():
		var sid: String = GameState.local_character
		if sid == "doctor":
			sid = "einstein"
		list.append([id, sid])
	return list

@rpc("authority", "call_local", "reliable")
func rpc_spawn_all(list: Array) -> void:
	for e in list:
		_spawn_player(e[0], e[1])

func _spawn_player(id: int, char_id: String) -> void:
	if players.has(id):
		return
	var hunter := char_id == "doctor"
	var p := preload("res://scripts/player.gd").new()
	p.net_id = id
	p.char_id = char_id
	p.is_hunter = hunter
	p.match_node = self
	p.position = 	Vector3(0, 1.0, 3) #SPAWN_POS[len(players) % SPAWN_POS.size()]
	p.name = "P%d" % id
	add_child(p)
	players[id] = p
	var effects := StatusEffects.new()
	var hp := 100.0 if hunter else MAX_HP
	st[id] = {"hp": hp, "state": ST_ALIVE, "hooks": 0, "char": char_id, "effects": effects, "decay": 0}
	cool[id] = {}
	adapt[id] = 0.0
	sync_state_one(id)

func sync_state_one(id: int) -> void:
	rpc_state.rpc(id, st[id]["hp"], st[id]["state"])

@rpc("authority", "call_local", "reliable")
func rpc_state(id: int, hp: float, state_v: int) -> void:
	if st.has(id):
		st[id]["hp"] = hp
		st[id]["state"] = state_v
	if players.has(id):
		players[id].rpc_set_state(state_v)
	if EventBus.has_signal("hp_changed"):
		EventBus.hp_changed.emit(id, hp)
	if EventBus.has_signal("player_state"):
		EventBus.player_state.emit(id, state_v)

@rpc("authority", "call_remote", "reliable")
func rpc_cool_all(data: Dictionary) -> void:
	cool = data

# ================= СЕРВЕРНЫЙ ЦИКЛ =================

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or match_over:
		return
	_tick_cool(delta)
	_tick_channels(delta)
	_tick_hooks(delta)
	_tick_zones(delta)
	_tick_chase(delta)
	_tick_adapt(delta)
	_tick_syringe_pending(delta)
	_tick_barriers(delta)
	_tick_danger(delta)
	_check_gens()
	_check_victory()

func _tick_cool(delta: float) -> void:
	for id in cool:
		for aid in cool[id].keys():
			cool[id][aid] = maxf(0.0, cool[id][aid] - delta)

func _can_act(id: int) -> bool:
	if not st.has(id):
		return false
	return st[id]["state"] == ST_ALIVE and st[id]["effects"].stun_left <= 0.0

# ================= КАНАЛЫ =================

@rpc("any_peer", "call_local", "reliable")
func rpc_interact() -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = 1
	_try_interact(id)

@rpc("any_peer", "call_local", "reliable")
func rpc_stop_interact() -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = 1
	if channels.has(id):
		channels.erase(id)
		rpc_channel.rpc(id, "", 0.0)

func _try_interact(id: int) -> void:
	if not _can_act(id) or channels.has(id):
		return
	var p: PlayerBody = players[id]
	if st[id]["char"] == "doctor":
		# охотник: поднять лежащего или повесить на крюк
		if carry_id < 0:
			for vid in players:
				if vid == id or st[vid]["state"] != ST_DOWNED:
					continue
				if p.global_position.distance_to(players[vid].global_position) < 2.2:
					carry_id = vid
					rpc_channel.rpc(vid, "несёт доктор", 0.0)
					return
		else:
			for h in hooks:
				if p.global_position.distance_to(h.global_position) < 2.5:
					_hang(carry_id, h)
					return
		return
	# выживший
	if power:
		for t in trains:
			if p.global_position.distance_to(t.global_position) < 4.0:
				channels[id] = {"type": "board", "prog": 0.0, "train": trains.find(t)}
				rpc_channel.rpc(id, "Посадка в поезд", 0.0)
				return
	for g in gens:
		if not g.finished and p.global_position.distance_to(g.global_position) < 3.0:
			if mor_left > 0.0:
				_toast_one(id, "Великая мор: новая починка невозможна")
				return
			if st[id]["effects"].no_repair:
				_toast_one(id, "Сейчас нельзя чинить")
				return
			_decay_roll(g)
			channels[id] = {"type": "repair", "prog": 0.0, "gen": g.gen_id}
			rpc_channel.rpc(id, "Починка генератора", g.progress)
			return
	for vid in players:
		if vid == id:
			continue
		var vs: Dictionary = st[vid]
		if vs["state"] == ST_HOOKED:
			for h in hooks:
				if h.occupant_net_id == vid and p.global_position.distance_to(h.global_position) < 3.0:
					channels[id] = {"type": "rescue", "prog": 0.0, "target": vid}
					rpc_channel.rpc(id, "Спасение с крюка!", 0.0)
					return
		if vs["state"] == ST_DOWNED and p.global_position.distance_to(players[vid].global_position) < 2.5:
			if st[id]["effects"].no_heal:
				_toast_one(id, "Обезьянка не может лечить")
				return
			channels[id] = {"type": "heal", "prog": 0.0, "target": vid}
			rpc_channel.rpc(id, "Лечение", 0.0)
			return

func _decay_roll(g) -> void:
	for id in st:
		if st[id]["decay"] > 0 and st[id]["state"] == ST_ALIVE:
			if randf() < 0.3:
				g.regress(0.10)
				_toast_all("«Касание разложения»: прогресс откатился")

func _tick_channels(delta: float) -> void:
	for id in channels.keys().duplicate():
		var ch: Dictionary = channels[id]
		var helper_alive := st.has(id) and _can_act(id)
		var ok := helper_alive
		if ok and ch["type"] == "heal":
			var tgt: int = ch["target"]
			ok = st.has(tgt) and st[tgt]["state"] in [ST_DOWNED, ST_ALIVE]
		if ok and ch["type"] == "rescue":
			var tgt2: int = ch["target"]
			ok = st.has(tgt2) and st[tgt2]["state"] == ST_HOOKED
		if ok and ch["type"] in ["repair", "heal", "rescue"]:
			var near := global_pos_of(id).distance_to(global_pos_of(ch.get("target", id))) < 4.0
			if ch["type"] == "repair":
				near = global_pos_of(id).distance_to(GEN_POS[ch["gen"]]) < 4.0
			if ch["type"] == "board":
				near = global_pos_of(id).distance_to(TRAIN_POS[ch["train"]]) < 5.0
			ok = ok and near
		if not ok:
			channels.erase(id)
			rpc_channel.rpc(id, "", 0.0)
			continue
		match ch["type"]:
			"repair":
				var g = gens[ch["gen"]]
				var mult = st[id]["effects"].repair_mult
				if st[id]["char"] == "tesla":
					mult *= 1.3
					if randf() < 0.15:
						g.regress(-0.05)
				if zones_has("singularity", g.position):
					mult *= 1.3
				g.add_repair(delta, mult)
				ch["prog"] = g.progress
				rpc_channel.rpc(id, "Починка генератора", g.progress)
				if g.finished:
					channels.erase(id)
					rpc_channel.rpc(id, "", 0.0)
			"heal":
				ch["prog"] += delta / HEAL_TIME
				rpc_channel.rpc(id, "Лечение", ch["prog"])
				if ch["prog"] >= 1.0:
					channels.erase(id)
					rpc_channel.rpc(id, "", 0.0)
					_heal_done(ch["target"])
			"rescue":
				ch["prog"] += delta / RESCUE_TIME
				rpc_channel.rpc(id, "СПАСЕНИЕ", ch["prog"])
				if ch["prog"] >= 1.0:
					channels.erase(id)
					rpc_channel.rpc(id, "", 0.0)
					_rescue_done(ch["target"])
			"board":
				var t2 = trains[ch["train"]]
				t2.add_boarding(delta)
				ch["prog"] = t2.boarding_progress
				rpc_channel.rpc(id, "Посадка в поезд", ch["prog"])
				if t2.boarder_net_id != id:
					channels.erase(id)
					rpc_channel.rpc(id, "", 0.0)

func global_pos_of(id: int) -> Vector3:
	return players[id].global_position if players.has(id) else Vector3.ZERO

@rpc("authority", "call_local", "unreliable")
func rpc_channel(id: int, label: String, prog: float) -> void:
	if hud and hud.has_method("set_channel"):
		hud.set_channel(id, label, prog)

# ================= КРЮКИ =================

func _hang(vid: int, h) -> void:
	carry_id = -1
	var s: Dictionary = st[vid]
	s["hooks"] += 1
	if s["hooks"] >= 2:
		_die(vid)
		return
	s["state"] = ST_HOOKED
	h.occupy(vid)
	players[vid].global_position = h.global_position + Vector3(0, 1.2, 0)
	sync_state_one(vid)
	_toast_all("%s повешен на крюк! У команды 60 секунд" % _pname(vid))

func _tick_hooks(delta: float) -> void:
	for h in hooks:
		if h.occupant_net_id >= 0:
			var left = h.tick(delta)
			if left <= 0.0:
				_die(h.occupant_net_id)

func _rescue_done(vid: int) -> void:
	if not st.has(vid) or st[vid]["state"] != ST_HOOKED:
		return
	for h in hooks:
		if h.occupant_net_id == vid:
			h.clear()
	st[vid]["hp"] = 4.0
	st[vid]["state"] = ST_ALIVE
	sync_state_one(vid)
	_toast_all("%s спасён с крюка!" % _pname(vid))

func _heal_done(vid: int) -> void:
	if not st.has(vid) or st[vid]["state"] == ST_DEAD:
		return
	st[vid]["hp"] = minf(st[vid]["hp"] + 4.0, MAX_HP)
	if st[vid]["state"] == ST_DOWNED and st[vid]["hp"] > 0.0:
		st[vid]["state"] = ST_ALIVE
	sync_state_one(vid)

# ================= БОЙ =================

@rpc("any_peer", "call_local", "reliable")
func rpc_attack() -> void:
	if not multiplayer.is_server():
		return
	var hid := multiplayer.get_remote_sender_id()
	if hid == 0:
		hid = 1
	if not _can_act(hid) or carry_id >= 0:
		return
	var hunter: PlayerBody = players[hid]
	for vid in players:
		if vid == hid:
			continue
		var s: Dictionary = st[vid]
		if s["state"] in [ST_DEAD, ST_ESCAPED, ST_HOOKED]:
			continue
		if not players[vid].visible:
			continue
		if hunter.global_position.distance_to(players[vid].global_position) > ATTACK_RANGE:
			continue
		var to_v = (players[vid].global_position - hunter.global_position)
		to_v.y = 0.0
		if to_v.length() > 0.3 and hunter.global_transform.basis.z.dot(-to_v.normalized()) < 0.3:
			continue
		_apply_damage(vid, HIT_DMG)
		_interrupt_channels(vid)
		if channels.has(vid) and channels[vid]["type"] == "board":
			trains[channels[vid]["train"]].reset_boarding()
			_toast_all("Посадка сорвана ударом!")
		break

func _interrupt_channels(vid: int) -> void:
	for id in channels.keys().duplicate():
		var ch: Dictionary = channels[id]
		if id == vid or (ch.get("target", -1) == vid and ch["type"] in ["heal", "rescue"]):
			channels.erase(id)
			rpc_channel.rpc(id, "", 0.0)

func _apply_damage(vid: int, base: float) -> void:
	if not st.has(vid):
		return
	var s: Dictionary = st[vid]
	if s["state"] in [ST_DEAD, ST_HOOKED, ST_ESCAPED]:
		return
	var eff: StatusEffects = s["effects"]
	if eff.consume_shield():
		_toast_all("Электрощит поглотил удар!")
		rpc_state.rpc(vid, s["hp"], s["state"])
		return
	var dmg := base * eff.damage_taken_mult
	s["hp"] = maxf(0.0, s["hp"] - dmg)
	adapt[vid] = 0.0
	s["decay"] += 1
	if s["decay"] >= 2:
		eff.add("decay_slow", 99999.0, {"speed": 0.95})
	_broadcast_effects(vid)
	if s["hp"] <= 0.0:
		_down(vid)
	else:
		rpc_state.rpc(vid, s["hp"], s["state"])
	# контрудары
	var hid := 1
	if st[hid]["state"] != ST_DEAD:
		if s["char"] == "newton" and _cool_left(vid, "counter") <= 0.0:
			cool[vid]["counter"] = 50.0
			_stun(hid, 6.0)
			_toast_all("Закон противодействия: доктор оглушён!")
			for g in gens:
				if g.global_position.distance_to(players[vid].global_position) < 6.0 and not g.finished:
					g.regress(-0.05)
		if s["char"] == "darwin" and _has_effect(vid, "gorilla"):
			var away = (players[hid].global_position - players[vid].global_position).normalized()
			players[hid].rpc_apply_impulse.rpc(away * 6.0)
			_stun(hid, 1.5)

func _down(vid: int) -> void:
	st[vid]["state"] = ST_DOWNED
	st[vid]["hp"] = 0.0
	sync_state_one(vid)
	_toast_all("%s на земле!" % _pname(vid))

func _die(vid: int) -> void:
	st[vid]["state"] = ST_DEAD
	for h in hooks:
		if h.occupant_net_id == vid:
			h.clear()
	sync_state_one(vid)
	_toast_all("%s мёртв" % _pname(vid))

func _stun(id: int, dur: float) -> void:
	st[id]["effects"].add("stun_%d" % randi(), dur, {"flag": "stun"})
	_broadcast_effects(id)

func _broadcast_effects(id: int) -> void:
	var eff: StatusEffects = st[id]["effects"]
	var base := 5.6 if st[id]["char"] == "doctor" else 4.0
	players[id].rpc_set_effect.rpc(eff.speed_mult, eff.stun_left, _in_cloud(id))

# ================= СПОСОБНОСТИ =================

@rpc("any_peer", "call_local", "reliable")
func rpc_use_ability(slot: int, aim: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = 1
	_use_ability(id, slot, aim)

func _use_ability(id: int, slot: int, aim: Vector3) -> void:
	if not _can_act(id):
		return
	for ab in Characters.get_abilities(st[id]["char"]):
		if ab["slot"] != slot:
			continue
		if _cool_left(id, ab["id"]) > 0.0:
			return
		# Сингулярность подавляет способности охотника
		if st[id]["char"] == "doctor" and _inside_singularity(players[id].global_position):
			_toast_one(id, "Способности подавлены сингулярностью")
			return
		cool[id][ab["id"]] = ab["cd"]
		_do_ability(id, ab["id"], aim, float(ab.get("dur", 0.0)))
		_sync_cool()

func _cool_left(id: int, aid: String) -> float:
	return cool.get(id, {}).get(aid, 0.0)

func _sync_cool() -> void:
	rpc("rpc_cool_all", _serialize_cool())

func _serialize_cool() -> Dictionary:
	var out := {}
	for id in cool:
		out[id] = cool[id].duplicate()
	return out

func _do_ability(id: int, aid: String, aim: Vector3, dur: float) -> void:
	var p: PlayerBody = players[id]
	match aid:
		"impulse":
			var hid := 1
			if players[hid].global_position.distance_to(p.global_position) < 5.0:
				var dir = (players[hid].global_position - p.global_position).normalized()
				players[hid].rpc_apply_impulse.rpc(dir * 8.0)
				var before: Vector3 = players[hid].global_position
				var after = before + dir * 3.0
				after.x = clampf(after.x, -ARENA, ARENA)
				after.z = clampf(after.z, -ARENA, ARENA)
				players[hid].rpc_set_pos.rpc(after)
				var stun := 2.0
				if after.distance_to(before + dir * 3.0) > 0.05:
					stun += 1.0 # ударился о границу
				_stun(hid, stun)
				_interrupt_channels(hid)
				_toast_all("Гравитационный импульс!")
		"local_gravity":
			var near_g = _nearest_gen(p.global_position)
			st[id]["effects"].add("grav_self", dur, {"repair": 1.5})
			for vid in players:
				if vid != id and st[vid]["char"] != "doctor" and players[vid].global_position.distance_to(p.global_position) < 4.0:
					st[vid]["effects"].add("grav_ally", dur, {"repair": 1.15})
			_broadcast_effects(id)
			if near_g:
				near_g.glow_hint()
		"singularity":
			_spawn_zone("singularity", aim, 3.0, dur)
		"relativity":
			_spawn_zone("relativity", p.global_position, 7.0, dur)
		"dash":
			st[id]["effects"].add("dash_now", dur, {"speed": 1.6})
			players[id].rpc_dash.rpc(true)
			_broadcast_effects(id)
			await get_tree().create_timer(dur).timeout
			if st.has(id) and st[id]["state"] == ST_ALIVE:
				players[id].rpc_dash.rpc(false)
				st[id]["effects"].add("dash_after", 3.0, {"speed": 1.3})
				_broadcast_effects(id)
		"center":
			st[id]["effects"].add("center_self", dur, {"dmg": 0.7, "flag": "stun"})
			for vid in players:
				if vid != id and st[vid]["char"] != "doctor" and players[vid].global_position.distance_to(p.global_position) < 4.0:
					st[vid]["effects"].add("center_ally", dur, {"dmg": 0.85})
			_broadcast_effects(id)
		"pulse":
			var hid2 := 1
			if players[hid2].global_position.distance_to(p.global_position) < 7.0:
				_stun(hid2, 1.0)
				st[hid2]["effects"].add("iso_block", 5.0, {})
				_toast_all("Электроимпульс: доктор оглушён, «Изоляция» заблокирована")
			for z in zones.duplicate():
				if z["kind"] == "cloud" and z["pos"].distance_to(p.global_position) < 7.0:
					_remove_zone(z)
			_spawn_zone("pulse_flash", p.global_position, 7.0, 6.0)
		"overload":
			st[id]["effects"].add("overload", dur, {"repair": 1.7})
			_broadcast_effects(id)
			var g = _nearest_gen(p.global_position)
			if g and randf() < 0.3:
				_spawn_zone("spark", g.global_position, 5.0, 1.0)
				_toast_one(1, "ИСКРОВОЙ ВЗРЫВ! Генератор подсвечен")
				for vid in players:
					if vid != id and st[vid]["char"] != "doctor" and players[vid].global_position.distance_to(g.global_position) < 5.0:
						st[vid]["effects"].add("spark_slow", 6.0, {"speed": 0.9})
						_broadcast_effects(vid)
		"shield":
			st[id]["effects"].add("tesla_shield", dur, {"flag": "shield"})
			for vid in players:
				if vid != id and st[vid]["char"] != "doctor" and players[vid].global_position.distance_to(p.global_position) < 4.0:
					st[vid]["effects"].add("shield_ally", dur, {"dmg": 0.8})
			_broadcast_effects(id)
		"gorilla":
			st[id]["effects"].add("gorilla", dur, {"dmg": 0.5, "speed": 0.8})
			st[id]["effects"].add("gorilla_after", 80.0, {"repair": 0.8})
			_broadcast_effects(id)
		"monkey":
			st[id]["effects"].add("monkey", dur, {"speed": 1.4, "detect": 0.5, "flag": "no_repair"})
			st[id]["effects"].add("monkey_heal", dur, {"flag": "no_heal"})
			_broadcast_effects(id)
		"cloud":
			_spawn_zone("cloud", p.global_position, 10.0, dur, id)
		"isolation":
			_spawn_barrier(aim, p)
		"syringe":
			rpc_spawn_syringe.rpc(p.global_position + Vector3(0, 1.5, 0), aim)
		"great_mor":
			mor_left = dur
			EventBus.mor_changed.emit(true)
			_toast_all("ВЕЛИКАЯ МОР!")

@rpc("authority", "call_local", "reliable")
func rpc_spawn_syringe(from: Vector3, aim: Vector3) -> void:
	var s := preload("res://scripts/fx/syringe.gd").new()
	s.match_node = self
	add_child(s)
	s.launch(from, aim)

# ================= ЗОНЫ =================

func _spawn_zone(kind: String, pos: Vector3, r: float, dur: float, owner_id: int = -1) -> void:
	rpc_spawn_zone_fx.rpc(kind, pos, r, owner_id)
	var z := {"kind": kind, "pos": pos, "r": r, "t": dur, "owner": owner_id}
	if kind == "cloud":
		z["node"] = players[owner_id] # облако движется вместе с охотником
	zones.append(z)
	if kind == "cloud":
		EventBus.cloud_changed.emit(true)
	if kind == "singularity":
		rpc_suppress.rpc(true)

@rpc("authority", "call_local", "reliable")
func rpc_spawn_zone_fx(kind: String, pos: Vector3, r: float, owner_id: int) -> void:
	var scene := {
		"cloud": "res://scripts/fx/plague_cloud.gd",
		"singularity": "res://scripts/fx/singularity.gd",
		"relativity": "res://scripts/fx/relativity_field.gd",
		"pulse_flash": "res://scripts/fx/pulse_flash.gd",
		"spark": "res://scripts/fx/spark.gd",
	}
	var node: Node3D = load(scene[kind]).new()
	node.position = pos
	if owner_id > 0 and players.has(owner_id) and kind in ["cloud", "relativity"]:
		players[owner_id].add_child(node) # следует за владельцем
	else:
		add_child(node)

func _remove_zone(z: Dictionary) -> void:
	zones.erase(z)
	if z["kind"] == "cloud":
		rpc_despawn_zone.rpc("cloud")
		EventBus.cloud_changed.emit(false)
	if z["kind"] == "singularity":
		rpc_despawn_zone.rpc("singularity")
		rpc_suppress.rpc(false)

@rpc("authority", "call_local", "reliable")
func rpc_despawn_zone(kind: String) -> void:
	for c in get_children():
		if c.has_method("despawn") and c.get("kind_name") == kind:
			c.despawn()
	for pc in players.values():
		for c in pc.get_children():
			if c.has_method("despawn") and c.get("kind_name") == kind:
				c.despawn()

@rpc("authority", "call_local", "reliable")
func rpc_suppress(on: bool) -> void:
	if hud and hud.has_method("set_suppress"):
		hud.set_suppress(on)

func _tick_zones(delta: float) -> void:
	for z in zones.duplicate():
		z["t"] -= delta
		if z["kind"] == "cloud" and z.has("node"):
			z["pos"] = players[z["owner"]].global_position
		if z["t"] <= 0.0:
			_remove_zone(z)
	# эффекты зон на каждого игрока
	for vid in players:
		var eff: StatusEffects = st[vid]["effects"]
		var is_doc = st[vid]["char"] == "doctor"
		var pos = players[vid].global_position
		for z in zones:
			if z["kind"] == "cloud" and not is_doc and pos.distance_to(z["pos"]) < z["r"]:
				eff.add("cloud_slow", 0.2, {"speed": 0.75})
			if z["kind"] == "relativity":
				if not is_doc and pos.distance_to(z["pos"]) < z["r"]:
					eff.add("rel_surv", 0.2, {"speed": 1.2})
				if is_doc and pos.distance_to(z["pos"]) < z["r"]:
					eff.add("rel_hunter", 0.2, {"speed": 0.8})
		# отложенные эффекты зон: пересчёт видимости в облаке для локального игрока
		var in_cloud := false
		for z in zones:
			if z["kind"] == "cloud" and not is_doc and pos.distance_to(z["pos"]) < z["r"]:
				in_cloud = true
		players[vid].rpc_set_effect.rpc(eff.speed_mult, eff.stun_left, in_cloud)
	# сингулярность: притяжение всех
	for z in zones:
		if z["kind"] != "singularity":
			continue
		for vid in players:
			var ppos = players[vid].global_position
			var d = z["pos"] - ppos
			d.y = 0.0
			if d.length() < z["r"] and d.length() > 0.3:
				players[vid].rpc_apply_impulse.rpc(d.normalized() * 1.2 * 60.0 * _phys_delta_cache)
	# генераторы в зонах
	for g in gens:
		if g.finished:
			continue
		for z in zones:
			if z["kind"] == "cloud" and g.global_position.distance_to(z["pos"]) < z["r"]:
				g.plague_drain(delta)
			if z["kind"] == "singularity" and g.global_position.distance_to(z["pos"]) < z["r"]:
				g.add_repair(delta * 0.3, 1.0)
	if mor_left > 0.0:
		mor_left -= delta
		for g in gens:
			if not g.finished:
				g.great_mor_drain(delta)
		if mor_left <= 0.0:
			EventBus.mor_changed.emit(false)

var _phys_delta_cache := 0.0167

func _process(delta: float) -> void:
	_phys_delta_cache = delta
	var local := multiplayer.get_unique_id()
	var local_is_hunter = players.has(local) and st.has(local) and st[local]["char"] == "doctor"
	for lbl in get_tree().get_nodes_in_group("hook_label"):
		lbl.visible = local_is_hunter

# ================= ПРЕСЛЕДОВАНИЕ / АДАПТАЦИЯ / ПРОЧЕЕ =================

func _tick_chase(delta: float) -> void:
	var hid := 1
	if st[hid]["state"] == ST_DEAD:
		return
	var best := -1
	for vid in players:
		if vid == hid or st[vid]["state"] != ST_ALIVE:
			continue
		var d = players[hid].global_position.distance_to(players[vid].global_position)
		var det = 12.0 * st[vid]["effects"].detect_mult
		if d < det and _has_los(players[hid].global_position + Vector3(0, 1.6, 0), players[vid].global_position + Vector3(0, 1.0, 0)):
			best = vid
			break
	if best == chase["target"] and best >= 0:
		chase["t"] += delta
		chase["lost"] = 0.0
	else:
		chase["lost"] += delta
		if chase["lost"] > 3.0:
			chase["t"] = 0.0
			chase["target"] = best
	if best >= 0:
		chase["target"] = best
	if chase["t"] >= 40.0 and not chase["used"]:
		chase["used"] = true
		st[hid]["effects"].add("threat_boost", 15.0, {"speed": 1.12})
		_broadcast_effects(hid)
		_toast_all("«Нарастающая угроза»: охотник ускорился!")

func _tick_adapt(delta: float) -> void:
	for vid in players:
		if st[vid]["char"] != "darwin" or st[vid]["state"] != ST_ALIVE:
			continue
		adapt[vid] += delta
		var hid := 1
		var safe = adapt[vid] >= 40.0
		if safe:
			var hidden := true
			for z in zones:
				if z["kind"] == "cloud" and players[vid].global_position.distance_to(z["pos"]) < z["r"]:
					hidden = false
			if not _has_los(players[hid].global_position + Vector3(0, 1.6, 0), players[vid].global_position + Vector3(0, 1.0, 0)) and hidden:
				st[vid]["hp"] = minf(st[vid]["hp"] + 2.0, MAX_HP)
				adapt[vid] = 0.0
				rpc_state.rpc(vid, st[vid]["hp"], st[vid]["state"])
				_toast_one(vid, "«Адаптация к среде»: +2 HP")

func _tick_syringe_pending(delta: float) -> void:
	for vid in syringe_pending.keys().duplicate():
		syringe_pending[vid] -= delta
		if syringe_pending[vid] <= 0.0:
			syringe_pending.erase(vid)
			if st.has(vid) and st[vid]["state"] == ST_ALIVE:
				_apply_damage(vid, 2.5)
				_toast_all("Отложенный урон шприца сработал!")

func _tick_danger(delta: float) -> void:
	danger_acc += delta
	if danger_acc < 0.25:
		return
	danger_acc = 0.0
	var hid := 1
	for vid in players:
		if st[vid]["char"] == "doctor":
			continue
		var on = players[vid].global_position.distance_to(players[hid].global_position) < 8.0
		players[vid].rpc_zone_flag.rpc(vid, "danger", on)

func syringe_hit(vid: int) -> void:
	if not multiplayer.is_server() or not st.has(vid):
		return
	st[vid]["effects"].add("syr_slow", 10.0, {"speed": 0.88})
	_broadcast_effects(vid)
	syringe_pending[vid] = 30.0
	_toast_one(vid, "В вас попали шприцем: −12% скорости, 2.5 HP через 30 сек")

func _in_cloud(id: int) -> bool:
	var is_doc = st[id]["char"] == "doctor"
	if is_doc:
		return false
	for z in zones:
		if z["kind"] == "cloud" and players[id].global_position.distance_to(z["pos"]) < z["r"]:
			return true
	return false

func _check_gens() -> void:
	for g in gens:
		if g.finished and not g.get("counted", false):
			g.set("counted", true)
			gens_done += 1
			EventBus.generator_done.emit(g.gen_id)
			if gens_done >= GEN_COUNT and not power:
				power = true
				EventBus.power_on.emit()
				_toast_all("ЭЛЕКТРИЧЕСТВО ВКЛЮЧЕНО! Поезд готов к отправлению")

func _ensure_hud() -> void:
	if hud == null:
		hud = preload("res://scripts/hud.gd").new()
		hud.match_node = self
		add_child(hud)

# ================= БАРЬЕРЫ =================

func _spawn_barrier(aim: Vector3, hunter: PlayerBody) -> void:
	rpc_spawn_barrier_fx.rpc(aim, hunter.global_position)
	barriers.append({"t": 15.0, "pos": aim, "pulse": 0.0})

@rpc("authority", "call_local", "reliable")
func rpc_spawn_barrier_fx(aim: Vector3, hunter_pos: Vector3) -> void:
	var b := preload("res://scripts/fx/barrier.gd").new()
	add_child(b)
	b.build(aim, hunter_pos)

func _tick_barriers(delta: float) -> void:
	for b in barriers.duplicate():
		b["t"] -= delta
		b["pulse"] += delta
		if b["pulse"] >= 3.0:
			b["pulse"] = 0.0
			for vid in players:
				if st[vid]["char"] == "doctor":
					continue
				if players[vid].global_position.distance_to(b["pos"]) < 3.0:
					var away = (players[vid].global_position - b["pos"]).normalized()
					players[vid].rpc_apply_impulse.rpc(away * 4.0)
		if b["t"] <= 0.0:
			barriers.erase(b)
			rpc_despawn_barrier.rpc()

@rpc("authority", "call_local", "reliable")
func rpc_despawn_barrier() -> void:
	for c in get_children():
		if c.has_method("despawn") and c.get("kind_name") == "barrier":
			c.despawn()

# ================= ПОМОЩНИКИ =================

func _has_los(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 4)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _nearest_gen(pos: Vector3):
	var best = null
	var bd := 1e9
	for g in gens:
		if g.finished:
			continue
		var d = g.global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = g
	return best

func _has_effect(id: int, eid: String) -> bool:
	return _cool_left(id, eid) > 0.0 or st[id]["effects"]._mods.any(func(m): return m["id"] == eid)

func _inside_singularity(pos: Vector3) -> bool:
	for z in zones:
		if z["kind"] == "singularity" and pos.distance_to(z["pos"]) < z["r"]:
			return true
	return false

func zones_has(kind: String, pos: Vector3) -> bool:
	for z in zones:
		if z["kind"] == kind and pos.distance_to(z["pos"]) < z["r"]:
			return true
	return false

func _pname(id: int) -> String:
	return Characters.get_char(st[id]["char"])["name"] if st.has(id) else "???"

func _toast_all(msg: String) -> void:
	rpc_toast.rpc(msg)

func _toast_one(id: int, msg: String) -> void:
	rpc_toast_one.rpc(id, msg)

@rpc("authority", "call_local", "reliable")
func rpc_toast(msg: String) -> void:
	EventBus.toast.emit(msg)

@rpc("authority", "call_remote", "reliable")
func rpc_toast_one(id: int, msg: String) -> void:
	if id == multiplayer.get_unique_id():
		EventBus.toast.emit(msg)

# ================= ПОБЕДА =================

func _on_train_boarded(net_id: int) -> void:
	boarded += 1
	st[net_id]["state"] = ST_ESCAPED
	sync_state_one(net_id)
	_toast_all("%s уехал на поезде! (%d/%d)" % [_pname(net_id), boarded, WIN_BOARD])
	EventBus.boarded_changed.emit(boarded)

func _check_victory() -> void:
	if match_over:
		return
	if boarded >= WIN_BOARD:
		_end(true)
		return
	var all_dead := true
	for vid in players:
		if st[vid]["char"] == "doctor":
			continue
		if st[vid]["state"] != ST_DEAD:
			all_dead = false
	if all_dead:
		_end(false)

func _end(survivors_win: bool) -> void:
	if debug_solo:
		return
	match_over = false
	EventBus.match_over.emit(survivors_win)
	_toast_all("ПОБЕДА ВЫЖИВШИХ!" if survivors_win else "ОХОТНИК ПОБЕДИЛ")
	await get_tree().create_timer(5.0).timeout
	Matchmaker.stop()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _dress_hook(h) -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.2, 0.15, 0.11)

	var body := StaticBody3D.new()
	body.collision_layer = 4
	var col := CollisionShape3D.new()
	var cs := BoxShape3D.new()
	cs.size = Vector3(0.4, 4.0, 0.4)
	col.shape = cs
	col.position.y = 2.0
	body.add_child(col)
	h.add_child(body)

	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.25, 4.0, 0.25)
	mesh.mesh = bm
	mesh.material_override = wood
	mesh.position.y = 2.0
	h.add_child(mesh)

	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(1.2, 0.2, 0.2)
	arm.mesh = am
	arm.material_override = wood
	arm.position = Vector3(0.5, 3.8, 0)
	h.add_child(arm)

	var hm_mat := StandardMaterial3D.new()
	hm_mat.albedo_color = Color(0.7, 0.7, 0.75)
	hm_mat.emission_enabled = true
	hm_mat.emission = Color(1.0, 0.1, 0.05)
	hm_mat.emission_energy_multiplier = 0.8
	var hook := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.1, 0.6, 0.1)
	hook.mesh = hm
	hook.material_override = hm_mat
	hook.position = Vector3(1.0, 3.4, 0)
	h.add_child(hook)

	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.15, 0.1)
	l.light_energy = 1.2
	l.omni_range = 7.0
	l.position = Vector3(1.0, 3.6, 0)
	h.add_child(l)

	var lbl := Label3D.new()
	lbl.text = "E — подвесить"
	lbl.font_size = 48
	lbl.pixel_size = 0.004
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.outline_size = 12
	lbl.modulate = Color(1.0, 0.35, 0.3)
	lbl.position = Vector3(1.0, 4.7, 0)
	lbl.add_to_group("hook_label")
	h.add_child(lbl)

	print("[MapBuilder] Крюк одет: столб + надпись")
