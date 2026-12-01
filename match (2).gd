extends Node

# Корень матча. Авторитетный сервер (хост = Охотник, peer 1).
# Сервер считает: урон, состояния, прогресс генераторов/спасений/лечения/посадки.

const PLAYER_SCRIPT := preload("res://scripts/player.gd")

const S_ALIVE := 0
const S_DOWNED := 1
const S_HOOKED := 2
const S_DEAD := 3
const S_CARRIED := 4
const S_ESCAPED := 5

const HOOK_TIME := 60.0
const RESCUE_TIME := 1.0
const HEAL_TIME := 18.0
const BOARD_TIME := 15.0
const REPAIR_RATE := 100.0 / 60.0   # базовая починка: полный генератор за 60 секунд
const ATTACK_DMG := 4.0
const ATTACK_CD := 3.0
const ATTACK_RANGE := 2.2
const DETECT_RADIUS := 26.0

const GEN_POS := [Vector3(-14, 0, -10), Vector3(14, 0, -10), Vector3(-14, 0, 10), Vector3(14, 0, 10), Vector3(0, 0, -14)]
const HOOK_POS := [Vector3(-8, 0, 0), Vector3(8, 0, 0), Vector3(0, 0, 8), Vector3(-4, 0, -12), Vector3(4, 0, 12)]
const TRAIN_POS := [Vector3(-24, 0, 0), Vector3(24, 0, 0)]
const SPAWNS := [Vector3(0, 0, 4), Vector3(-2, 0, 6), Vector3(2, 0, 6), Vector3(0, 0, 8), Vector3(0, 0, 0)]

var players := {}
var picks := {}
var hunter_id := 1

var gen_progress := [0.0, 0.0, 0.0, 0.0, 0.0]
var gen_done := [false, false, false, false, false]
var gen_bonus := {}
var gen_lights := []
var power_on := false

var train_progress := [0.0, 0.0]
var boarded := []

var interactions := {}
var attack_cd := 0.0
var cooldowns := {}
var shield_left := {}
var decay_pending := {}
var hit_counts := {}
var last_dmg := {}
var next_adapt := {}
var counter_cd := {}
var gorilla_until := {}

var cloud_left := 0.0
var cloud_inside := {}
var great_left := 0.0
var sing_left := 0.0
var sing_pos := Vector3.ZERO
var barrier_left := 0.0
var barrier_pos := Vector3.ZERO
var barrier_yaw := 0.0
var barrier_pulse := 0.0
var hook_left := {}
var delayed := []

var chase_target := 0
var chase_time := 0.0
var chase_lost := 0.0
var chase_used := false

var effects := {}
var over := false
var danger_acc := 0.0
var throttle_acc := 0.0

func _ready() -> void:
    if multiplayer.multiplayer_peer == null:
        get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
        return
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    _build_world()
    multiplayer.peer_connected.connect(func(_id): _ensure_players())
    multiplayer.peer_disconnected.connect(_on_peer_left)
    multiplayer.connected_to_server.connect(_ensure_players)
    multiplayer.server_disconnected.connect(_back_to_menu)
    _ensure_players()
    var hud := CanvasLayer.new()
    hud.set_script(load("res://scripts/hud.gd"))
    add_child(hud)
    call_deferred("_submit_my_pick")

func _submit_my_pick() -> void:
    submit_pick(GameState.local_character)

func _back_to_menu() -> void:
    Matchmaker.stop()
    get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
        if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        else:
            _back_to_menu()

# ---------- Спавн игроков и выбор персонажей ----------

func _ensure_players() -> void:
    var ids := [1]
    ids.append_array(multiplayer.get_peers())
    for id in ids:
        if players.has(id):
            continue
        var p := CharacterBody3D.new()
        p.name = "P_%d" % id
        p.set_script(PLAYER_SCRIPT)
        add_child(p)
        p.setup(id, id == 1, self)
        players[id] = p
        var spawn: Vector3 = SPAWNS[0] if id == 1 else SPAWNS[1 + (id % 4)]
        p.global_position = spawn
        if picks.has(id):
            p.apply_char(picks[id])
        if multiplayer.get_unique_id() == 1:
            p.hp = 10.0
    submit_pick(GameState.local_character)

func _on_peer_left(id: int) -> void:
    if players.has(id):
        players[id].queue_free()
        players.erase(id)
    if multiplayer.get_unique_id() == 1:
        for other in players:
            if players[other].carried_by_id == id:
                rpc_state.rpc(other, S_DOWNED)
                rpc_carried.rpc(other, 0)
        _check_win()

func submit_pick(idx: int) -> void:
    if multiplayer.get_unique_id() == 1:
        register_pick(idx)
    else:
        rpc_id(1, "register_pick", idx)

@rpc("any_peer")
func register_pick(idx: int) -> void:
    if multiplayer.get_unique_id() != 1:
        return
    picks[multiplayer.get_remote_sender_id()] = idx
    rpc_picks.rpc(picks.duplicate())

@rpc("authority", "call_local")
func rpc_picks(d: Dictionary) -> void:
    picks = d
    for id in players:
        if d.has(id):
            players[id].apply_char(d[id])

# ---------- Мир ----------

func _mat(c: Color, emiss := 0.0) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    if emiss > 0.0:
        m.emission_enabled = true
        m.emission = c
        m.emission_energy_multiplier = emiss
    return m

func _box(parent: Node, size: Vector3, pos: Vector3, c: Color, emiss := 0.0, solid := true, layer := 1) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    mi.mesh = bm
    mi.position = pos
    mi.material_override = _mat(c, emiss)
    parent.add_child(mi)
    if solid:
        var body := StaticBody3D.new()
        body.collision_layer = layer
        body.collision_mask = 0
        var col := CollisionShape3D.new()
        var sh := BoxShape3D.new()
        sh.size = size
        col.shape = sh
        body.add_child(col)
        mi.add_child(body)
    return mi

func _build_world() -> void:
    var env := WorldEnvironment.new()
    var e := Environment.new()
    e.background_mode = Environment.BG_COLOR
    e.background_color = Color(0.02, 0.03, 0.04)
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color = Color(0.3, 0.35, 0.4)
    e.ambient_light_energy = 0.25
    e.fog_enabled = true
    e.fog_light_color = Color(0.1, 0.12, 0.12)
    e.fog_density = 0.04
    env.environment = e
    add_child(env)

    var floor_body := StaticBody3D.new()
    floor_body.collision_layer = 1
    var fcol := CollisionShape3D.new()
    var fsh := BoxShape3D.new()
    fsh.size = Vector3(60, 1, 44)
    fcol.shape = fsh
    floor_body.add_child(fcol)
    floor_body.position = Vector3(0, -0.5, 0)
    add_child(floor_body)
    _box(self, Vector3(60, 0.1, 44), Vector3(0, -0.05, 0), Color(0.12, 0.12, 0.13), 0.0, false)

    var wall_c := Color(0.16, 0.15, 0.14)
    _box(self, Vector3(60, 4, 1), Vector3(0, 2, -22), wall_c)
    _box(self, Vector3(60, 4, 1), Vector3(0, 2, 22), wall_c)
    _box(self, Vector3(1, 4, 44), Vector3(-30, 2, 0), wall_c)
    _box(self, Vector3(1, 4, 44), Vector3(30, 2, 0), wall_c)

    # невидимые границы карты (слой 8): их не пробивает рывок Ньютона
    _box(self, Vector3(64, 6, 2), Vector3(0, 3, -23), Color(0, 0, 0), 0.0, true, 8)
    _box(self, Vector3(64, 6, 2), Vector3(0, 3, 23), Color(0, 0, 0), 0.0, true, 8)
    _box(self, Vector3(2, 6, 48), Vector3(-31, 3, 0), Color(0, 0, 0), 0.0, true, 8)
    _box(self, Vector3(2, 6, 48), Vector3(31, 3, 0), Color(0, 0, 0), 0.0, true, 8)

    for i in GEN_POS.size():
        var g := Node3D.new()
        g.name = "Gen_%d" % i
        g.position = GEN_POS[i]
        add_child(g)
        _box(g, Vector3(1.4, 1.4, 1.4), Vector3(0, 0.7, 0), Color(0.35, 0.2, 0.1), 0.4)
        var light := OmniLight3D.new()
        light.position = Vector3(0, 2.2, 0)
        light.light_color = Color(1.0, 0.6, 0.2)
        light.omni_range = 8.0
        light.light_energy = 1.6
        g.add_child(light)
        gen_lights.append(light)
        g.add_to_group("gen")
        g.set_meta("index", i)

    for i in HOOK_POS.size():
        var h := Node3D.new()
        h.name = "Hook_%d" % i
        h.position = HOOK_POS[i]
        add_child(h)
        _box(h, Vector3(0.2, 3.0, 0.2), Vector3(0, 1.5, 0), Color(0.3, 0.15, 0.1))
        var hl := OmniLight3D.new()
        hl.position = Vector3(0, 2.6, 0)
        hl.light_color = Color(0.8, 0.1, 0.1)
        hl.omni_range = 5.0
        hl.light_energy = 0.8
        h.add_child(hl)
        h.add_to_group("hook")
        h.set_meta("index", i)

    for i in TRAIN_POS.size():
        var t := Node3D.new()
        t.name = "Train_%d" % i
        t.position = TRAIN_POS[i]
        add_child(t)
        _box(t, Vector3(3, 4, 14), Vector3(0, 2, 0), Color(0.25, 0.28, 0.3))
        var marker := Label3D.new()
        marker.text = "ПОЕЗД ГОТОВ"
        marker.position = Vector3(0, 5.2, 0)
        marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        marker.modulate = Color(0.4, 1.0, 0.4)
        marker.font_size = 96
        marker.visible = false
        t.add_child(marker)
        t.set_meta("index", i)
        t.set_meta("marker", marker)
        t.add_to_group("train")

    EventBus.power_on.connect(_on_power_on_visual)

func _on_power_on_visual() -> void:
    for l in gen_lights:
        l.light_color = Color(1.0, 0.95, 0.8)
        l.light_energy = 2.4
    for t in get_tree().get_nodes_in_group("train"):
        t.get_meta("marker").visible = true

# ---------- Сетевые обёртки ----------

func try_attack() -> void:
    if multiplayer.get_unique_id() == 1:
        _request_attack()
    else:
        rpc_id(1, "request_attack")

func try_interact(kind: String, target: int, on: bool) -> void:
    if multiplayer.get_unique_id() == 1:
        _request_interact(kind, target, on)
    else:
        rpc_id(1, "request_interact", kind, target, on)

func try_ability(slot: int) -> void:
    if multiplayer.get_unique_id() == 1:
        _request_ability(slot)
    else:
        rpc_id(1, "request_ability", slot)

# ---------- Заявки от клиентов (сервер) ----------

@rpc("any_peer")
func request_attack() -> void:
    if multiplayer.get_unique_id() != 1 or over:
        return
    var pid := multiplayer.get_remote_sender_id()
    if pid != hunter_id or attack_cd > 0.0:
        return
    var hunter: CharacterBody3D = players.get(hunter_id)
    if hunter == null:
        return
    attack_cd = ATTACK_CD
    var fwd: Vector3 = -hunter.global_transform.basis.z
    for vid in players:
        if vid == hunter_id:
            continue
        var v: CharacterBody3D = players[vid]
        if v.state != S_ALIVE:
            continue
        var to: Vector3 = v.global_position - hunter.global_position
        if to.length() <= ATTACK_RANGE and fwd.dot(to.normalized()) > 0.4:
            _hit(vid)
            break

@rpc("any_peer")
func request_interact(kind: String, target: int, on: bool) -> void:
    if multiplayer.get_unique_id() != 1 or over:
        return
    var pid := multiplayer.get_remote_sender_id()
    if not players.has(pid):
        return
    if on:
        if not _validate_interact(pid, kind, target):
            return
        interactions[pid] = {"kind": kind, "target": target, "last": _now()}
        if kind == "pickup":
            _do_pickup(pid, target)
            interactions.erase(pid)
        elif kind == "hook_place":
            _do_hook(pid, target)
            interactions.erase(pid)
    else:
        interactions.erase(pid)

func _now() -> float:
    return Time.get_ticks_msec() / 1000.0

func _dist(a: CharacterBody3D, b: Node3D) -> float:
    return a.global_position.distance_to(b.global_position)

func _validate_interact(pid: int, kind: String, target: int, allow_plague := false) -> bool:
    var p: CharacterBody3D = players[pid]
    if p == null or p.state != S_ALIVE:
        return false
    match kind:
        "gen":
            if target < 0 or target >= GEN_POS.size() or gen_done[target]:
                return false
            if great_left > 0.0 and not allow_plague:
                return false
            return _dist(p, get_tree().get_nodes_in_group("gen")[target]) <= 2.5
        "rescue":
            if not players.has(target) or players[target].state != S_HOOKED:
                return false
            return _dist(p, players[target]) <= 2.5
        "heal":
            if not players.has(target) or target == pid:
                return false
            var t: CharacterBody3D = players[target]
            if t.state != S_ALIVE or t.hp >= 10.0:
                return false
            if p.status.mult_of("heal") <= 0.0:
                return false
            return _dist(p, t) <= 2.5
        "pickup":
            if pid != hunter_id or not players.has(target):
                return false
            return players[target].state == S_DOWNED and _dist(p, players[target]) <= 2.5
        "hook_place":
            if pid != hunter_id:
                return false
            for v in players:
                if v != hunter_id and players[v].carried_by_id == hunter_id:
                    if _dist(p, get_tree().get_nodes_in_group("hook")[target]) <= 2.5:
                        return true
            return false
        "train":
            if not power_on or target < 0 or target >= TRAIN_POS.size():
                return false
            return _dist(p, get_tree().get_nodes_in_group("train")[target]) <= 4.0
    return false

func _do_pickup(hunter: int, victim: int) -> void:
    rpc_carried.rpc(victim, hunter)
    rpc_state.rpc(victim, S_CARRIED)
    rpc_message.rpc("Охотник схватил жертву! Отнесите её на крюк.")

func _do_hook(hunter: int, hook_idx: int) -> void:
    var victim := -1
    for v in players:
        if v != hunter_id and players[v].carried_by_id == hunter_id:
            victim = v
            break
    if victim == -1:
        return
    var pos: Vector3 = HOOK_POS[hook_idx] + Vector3(0, 0.1, 0)
    rpc_carried.rpc(victim, 0)
    rpc_teleport.rpc(victim, pos)
    var stage: int = 0
    stage = int(players[victim].get_meta("hook_stage", 0)) + 1
    players[victim].set_meta("hook_stage", stage)
    if stage >= 2:
        rpc_message.rpc("Повторное повешение — выживший погиб!")
        _set_state(victim, S_DEAD)
        _check_win()
        return
    hook_left[victim] = HOOK_TIME
    rpc_state.rpc(victim, S_HOOKED)
    rpc_hook.rpc(victim, HOOK_TIME)
    rpc_message.rpc("Союзник на крюке! Спасение — 1 секунда.")

# ---------- Урон и состояния ----------

func _hit(vid: int) -> void:
    var v: CharacterBody3D = players[vid]
    if v.state != S_ALIVE:
        return
    var dmg := ATTACK_DMG
    if shield_left.has(vid) and shield_left[vid] > _now():
        shield_left.erase(vid)
        dmg = 0.0
        rpc_message.rpc("Электрощит поглотил удар!")
    else:
        dmg = v.status.apply_hit(ATTACK_DMG)
    if dmg > 0.0:
        _damage(vid, dmg)
    # Контр-эффекты
    if dmg > 0.0:
        if v.char_id == "einstein":
            if _dist(players[hunter_id], v) <= 3.0:
                rpc_status.rpc(hunter_id, "speed", 0.6, 4.0)
        if v.char_id == "newton" and _now() >= counter_cd.get(vid, -1000.0):
            counter_cd[vid] = _now() + 50.0
            rpc_stun.rpc(hunter_id, 6.0)
            for i in GEN_POS.size():
                if _dist(v, get_tree().get_nodes_in_group("gen")[i]) <= 6.0 and not gen_done[i]:
                    gen_progress[i] = minf(100.0, gen_progress[i] + 5.0)
                    rpc_gen.rpc(i, gen_progress[i])
        if gorilla_until.has(vid) and gorilla_until[vid] > _now():
            var push: Vector3 = (players[hunter_id].global_position - v.global_position).normalized() * 3.0
            rpc_pull.rpc(hunter_id, push)
            rpc_stun.rpc(hunter_id, 1.5)
    if dmg > 0.0:
        decay_pending[vid] = true
        hit_counts[vid] = int(hit_counts.get(vid, 0)) + 1
        if hit_counts[vid] == 2:
            rpc_status.rpc(vid, "speed", 0.95, 30.0)

func _damage(vid: int, dmg: float) -> void:
    var v: CharacterBody3D = players.get(vid)
    if v == null or v.state != S_ALIVE:
        return
    v.apply_hp(maxf(0.0, v.hp - dmg))
    rpc_hp.rpc(vid, v.hp)
    last_dmg[vid] = _now()
    _interrupt_around(vid)
    if v.hp <= 0.0:
        _set_state(vid, S_DOWNED)

func _set_state(vid: int, s: int) -> void:
    rpc_state.rpc(vid, s)
    if s == S_DEAD:
        for other in players:
            if players[other].carried_by_id == vid:
                pass
        hook_left.erase(vid)
        rpc_hook.rpc(vid, -1.0)
        _check_win()

func _interrupt_around(vid: int) -> void:
    # Прерываем все взаимодействия, связанные с жертвой урона
    for pid in interactions.keys().duplicate():
        var it: Dictionary = interactions[pid]
        if pid == vid or (it.has("target") and it["target"] == vid):
            if it["kind"] == "train":
                train_progress[it["target"]] = 0.0
                rpc_train.rpc(it["target"], 0.0)
            interactions.erase(pid)
            rpc_event.rpc("interrupt", pid, 0.0, 0.0)

# ---------- Способности ----------

@rpc("any_peer")
func request_ability(slot: int) -> void:
    if multiplayer.get_unique_id() != 1 or over:
        return
    var pid := multiplayer.get_remote_sender_id()
    if not players.has(pid):
        return
    var p: CharacterBody3D = players[pid]
    if p.state != S_ALIVE or not p.status.can_use_ability():
        return
    var abil_list: Array = Characters.CHARACTERS[Characters.get_char_index_by_id("doctor")]["abilities"] if p.is_hunter else Characters.CHARACTERS[Characters.get_char_index_by_id(p.char_id)]["abilities"]
    if slot < 0 or slot >= abil_list.size():
        return
    var abil: String = abil_list[slot]
    if abil == "none":
        return
    var data: Dictionary = Characters.ABILITIES[abil]
    var cds: Dictionary = cooldowns.get(pid, {})
    if cds.has(abil) and cds[abil] > 0.0:
        return
    cds[abil] = data["cd"]
    cooldowns[pid] = cds
    rpc_event.rpc("cd", pid, float(slot), data["cd"])
    _cast(pid, abil)

func _cast(pid: int, abil: String) -> void:
    var p: CharacterBody3D = players[pid]
    var pos: Vector3 = p.global_position
    match abil:
        "gravity_pulse":
            var h: CharacterBody3D = players[hunter_id]
            if h != null and _dist(h, p) <= 5.0:
                rpc_pull.rpc(hunter_id, (h.global_position - pos).normalized() * 3.0)
                rpc_stun.rpc(hunter_id, 2.0)
                rpc_message.rpc("Гравитационный импульс! Охотник отброшен.")
        "local_gravity":
            var best := -1
            var best_d := 6.0
            for i in GEN_POS.size():
                var d: float = _dist(p, get_tree().get_nodes_in_group("gen")[i])
                if d < best_d and not gen_done[i]:
                    best_d = d
                    best = i
            if best >= 0:
                gen_bonus[best] = {"mult": 1.5, "t": 10.0}
            for other in players:
                if other != pid and not players[other].is_hunter and _dist(players[other], p) <= 4.0:
                    rpc_status.rpc(other, "repair", 1.15, 10.0)
        "relativity":
            for other in players:
                if players[other].state != S_ALIVE:
                    continue
                if _dist(players[other], p) <= 7.0:
                    if players[other].is_hunter:
                        rpc_status.rpc(other, "speed", 0.8, 6.0)
                    else:
                        rpc_status.rpc(other, "speed", 1.2, 6.0)
        "singularity":
            sing_left = 5.0
            sing_pos = pos
            rpc_effect.rpc("spawn", "singularity", pos, 0.0)
        "unstoppable_dash":
            rpc_no_clip.rpc(pid, 5.0)
            _post(5.0, {"type": "dash_bonus", "peer": pid})
        "center_of_mass":
            rpc_status.rpc(pid, "speed", 0.0, 7.0)
            rpc_status.rpc(pid, "damage_taken", 0.7, 7.0)
            for other in players:
                if other != pid and not players[other].is_hunter and _dist(players[other], p) <= 4.0:
                    rpc_status.rpc(other, "damage_taken", 0.85, 7.0)
        "electro_pulse":
            var h2: CharacterBody3D = players[hunter_id]
            if h2 != null:
                if _dist(h2, p) <= 6.0:
                    rpc_stun.rpc(hunter_id, 1.0)
                    rpc_no_ability.rpc(hunter_id, 5.0)
                if cloud_left > 0.0 and _dist(h2, p) <= 7.0:
                    cloud_left = 0.0
                    rpc_effect.rpc("remove", "plague_cloud", Vector3.ZERO, 0.0)
            rpc_message.rpc("Электроимпульс!")
        "overload":
            rpc_status.rpc(pid, "repair", 1.7, 10.0)
            if randf() < 0.3:
                var gi := _nearest_gen(pos)
                rpc_event.rpc("spark", gi, 0.0, 0.0)
                rpc_message.rpc("Искровой взрыв! Охотник услышал генератор.")
                for other in players:
                    if other != pid and not players[other].is_hunter and _dist(players[other], p) <= 5.0:
                        rpc_status.rpc(other, "repair", 0.9, 6.0)
        "electric_shield":
            shield_left[pid] = _now() + 8.0
            for other in players:
                if other != pid and not players[other].is_hunter and _dist(players[other], p) <= 4.0:
                    rpc_status.rpc(other, "damage_taken", 0.8, 8.0)
        "gorilla":
            gorilla_until[pid] = _now() + 8.0
            rpc_status.rpc(pid, "damage_taken", 0.5, 8.0)
            rpc_status.rpc(pid, "speed", 0.8, 8.0)
            rpc_status.rpc(pid, "heal", 0.0, 8.0)
            _post(8.0, {"type": "post_gorilla", "peer": pid})
        "monkey":
            rpc_status.rpc(pid, "speed", 1.4, 10.0)
            rpc_status.rpc(pid, "repair", 0.0, 10.0)
            rpc_status.rpc(pid, "heal", 0.0, 10.0)
            rpc_detect.rpc(pid, 0.5, 10.0)
            _post(10.0, {"type": "detect_reset", "peer": pid})
        "plague_cloud":
            cloud_left = 12.0
            rpc_effect.rpc("spawn", "plague_cloud", players[hunter_id].global_position, 0.0)
        "isolation":
            barrier_left = 15.0
            barrier_pos = players[hunter_id].global_position + -players[hunter_id].global_transform.basis.z * 2.0
            barrier_yaw = players[hunter_id].rotation.y
            barrier_pulse = 3.0
            rpc_effect.rpc("spawn", "isolation", barrier_pos, barrier_yaw)
        "syringe_throw":
            var fwd: Vector3 = -p.global_transform.basis.z
            for vid in players:
                if vid == pid or players[vid].state != S_ALIVE:
                    continue
                var to: Vector3 = players[vid].global_position - pos
                if to.length() <= 6.0 and fwd.dot(to.normalized()) > 0.7:
                    rpc_status.rpc(vid, "speed", 0.88, 10.0)
                    delayed.append({"peer": vid, "t": _now() + 30.0, "dmg": 2.5})
                    rpc_event.rpc("syringe", vid, 0.0, 0.0)
                    break
        "great_plague":
            great_left = 10.0
            rpc_event.rpc("red_grid", 1, 0.0, 0.0)
            rpc_message.rpc("ВЕЛИКАЯ МОР! Генераторы разрушаются!")

func _nearest_gen(pos: Vector3) -> int:
    var best := 0
    var best_d := 1e9
    for i in GEN_POS.size():
        var d: float = pos.distance_to(GEN_POS[i])
        if d < best_d:
            best_d = d
            best = i
    return best

func _post(t: float, data: Dictionary) -> void:
    delayed.append({"peer": int(data["peer"]), "t": _now() + t, "dmg": data})

# ---------- Игровой цикл (сервер) ----------

func _process(delta: float) -> void:
    # визуал облака чумы следует за локальным охотником (на всех пирах)
    if effects.has("plague_cloud") and players.has(hunter_id):
        effects["plague_cloud"].global_position = players[hunter_id].global_position

    if over or multiplayer.get_unique_id() != 1:
        return

    attack_cd = maxf(0.0, attack_cd - delta)
    throttle_acc += delta
    danger_acc += delta

    for pid in cooldowns.keys():
        for a in cooldowns[pid].keys():
            cooldowns[pid][a] = maxf(0.0, cooldowns[pid][a] - delta)

    var hunter: CharacterBody3D = players.get(hunter_id)
    var now := _now()

    # ---- взаимодействия ----
    var gen_speed := {}
    for pid in interactions.keys().duplicate():
        var it: Dictionary = interactions[pid]
        if now - it["last"] > 0.6:
            interactions.erase(pid)
            continue
        var p: CharacterBody3D = players.get(pid)
        if p == null or p.state != S_ALIVE:
            interactions.erase(pid)
            continue
        match it["kind"]:
            "gen":
                if not _validate_interact(pid, "gen", it["target"], true):
                    interactions.erase(pid)
                    continue
                if it.get("fresh", false) == false and decay_pending.has(pid):
                    if randf() < 0.3:
                        gen_progress[it["target"]] = maxf(0.0, gen_progress[it["target"]] - 10.0)
                        rpc_gen.rpc(it["target"], gen_progress[it["target"]])
                        rpc_message.rpc("«Разложение» откатывает прогресс генератора!")
                    decay_pending.erase(pid)
                it["fresh"] = false
                gen_speed[it["target"]] = gen_speed.get(it["target"], 0.0) + _repair_mult(pid)
                if p.char_id == "tesla" and randf() < 0.15 * delta:
                    gen_progress[it["target"]] = minf(100.0, gen_progress[it["target"]] + 5.0)
                    rpc_gen.rpc(it["target"], gen_progress[it["target"]])
            "heal":
                if not _validate_interact(pid, "heal", it["target"]):
                    interactions.erase(pid)
                    continue
                it["prog"] = float(it.get("prog", 0.0)) + delta
                if it["prog"] >= HEAL_TIME:
                    var t2: CharacterBody3D = players[it["target"]]
                    t2.apply_hp(minf(10.0, t2.hp + 4.0))
                    rpc_hp.rpc(it["target"], t2.hp)
                    rpc_message.rpc("Союзник исцелён!")
                    interactions.erase(pid)
            "rescue":
                if not _validate_interact(pid, "rescue", it["target"]):
                    interactions.erase(pid)
                    continue
                it["prog"] = float(it.get("prog", 0.0)) + delta
                if it["prog"] >= RESCUE_TIME:
                    var vid2: int = it["target"]
                    players[vid2].apply_hp(maxf(4.0, players[vid2].hp))
                    hook_left.erase(vid2)
                    rpc_hook.rpc(vid2, -1.0)
                    rpc_state.rpc(vid2, S_ALIVE)
                    rpc_message.rpc("Союзник спасён с крюка!")
                    interactions.erase(pid)
            "train":
                if not _validate_interact(pid, "train", it["target"]):
                    interactions.erase(pid)
                    continue
                train_progress[it["target"]] += delta
                rpc_train.rpc(it["target"], train_progress[it["target"]])
                if train_progress[it["target"]] >= BOARD_TIME:
                    rpc_state.rpc(pid, S_ESCAPED)
                    boarded.append(pid)
                    interactions.erase(pid)
                    rpc_message.rpc("Один из выживших сел на поезд!")
                    _check_win()

    # применяем починку генераторов
    for gi in gen_speed:
        var mult: float = gen_speed[gi]
        if gen_bonus.has(gi):
            mult *= gen_bonus[gi]["mult"]
        gen_progress[gi] = minf(100.0, gen_progress[gi] + REPAIR_RATE * delta * mult)
        rpc_gen.rpc(gi, gen_progress[gi])
        if gen_progress[gi] >= 100.0 and not gen_done[gi]:
            gen_done[gi] = true
            rpc_message.rpc("Генератор №%d починен!" % (gi + 1))
            if not gen_done.has(false):
                power_on = true
                rpc_event.rpc("power_on", 1, 0.0, 0.0)
                rpc_message.rpc("ЭЛЕКТРИЧЕСТВО ВКЛЮЧЕНО! Бегите к поездам — 3 человека!")

    for i in gen_bonus.keys().duplicate():
        gen_bonus[i]["t"] -= delta
        if gen_bonus[i]["t"] <= 0.0:
            gen_bonus.erase(i)

    # ---- облако чумы ----
    if cloud_left > 0.0 and hunter != null:
        cloud_left -= delta
        if cloud_left <= 0.0:
            rpc_effect.rpc("remove", "plague_cloud", Vector3.ZERO, 0.0)
        var inside := {}
        var apply_now := throttle_acc >= 0.5
        for vid in players:
            if players[vid].is_hunter or players[vid].state != S_ALIVE:
                continue
            if _dist(players[vid], hunter) <= 10.0:
                inside[vid] = true
                if apply_now:
                    rpc_status.rpc(vid, "speed", 0.75, 0.7)
                for i in GEN_POS.size():
                    if _dist(players[vid], get_tree().get_nodes_in_group("gen")[i]) <= 10.0 and not gen_done[i]:
                        gen_progress[i] = maxf(0.0, gen_progress[i] - 2.0 * delta)
                        rpc_gen.rpc(i, gen_progress[i])
        if apply_now:
            for vid in cloud_inside:
                if not inside.has(vid):
                    rpc_vignette.rpc(vid, false)
            for vid in inside:
                rpc_vignette.rpc(vid, true)
            cloud_inside = inside

    # ---- великая мор ----
    if great_left > 0.0:
        great_left -= delta
        for i in GEN_POS.size():
            if not gen_done[i]:
                gen_progress[i] = maxf(0.0, gen_progress[i] - 3.0 * delta)
                rpc_gen.rpc(i, gen_progress[i])
        if great_left <= 0.0:
            rpc_event.rpc("red_grid", 0, 0.0, 0.0)

    # ---- сингулярность ----
    if sing_left > 0.0:
        sing_left -= delta
        rpc_no_ability.rpc(hunter_id, 0.3)
        for vid in players:
            var v: CharacterBody3D = players[vid]
            if v.state != S_ALIVE:
                continue
            var d: Vector3 = sing_pos - v.global_position
            d.y = 0.0
            if d.length() <= 3.5 and d.length() > 0.1:
                rpc_pull.rpc(vid, d.normalized() * 1.2 * delta)
        for i in GEN_POS.size():
            if GEN_POS[i].distance_to(sing_pos) <= 3.0 and not gen_done[i]:
                gen_bonus[i] = {"mult": 1.3, "t": 0.5}
        if sing_left <= 0.0:
            rpc_effect.rpc("remove", "singularity", Vector3.ZERO, 0.0)

    # ---- барьер изоляции ----
    if barrier_left > 0.0:
        barrier_left -= delta
        barrier_pulse -= delta
        if barrier_pulse <= 0.0:
            barrier_pulse = 3.0
            for vid in players:
                if players[vid].is_hunter or players[vid].state != S_ALIVE:
                    continue
                if players[vid].global_position.distance_to(barrier_pos) <= 2.0:
                    rpc_pull.rpc(vid, (players[vid].global_position - barrier_pos).normalized())
        if barrier_left <= 0.0:
            rpc_effect.rpc("remove", "isolation", Vector3.ZERO, 0.0)

    # ---- таймеры крюков ----
    for vid in hook_left.keys().duplicate():
        hook_left[vid] -= delta
        if int(hook_left[vid] * 2.0) % 2 == 0:
            rpc_hook.rpc(vid, hook_left[vid])
        if hook_left[vid] <= 0.0:
            hook_left.erase(vid)
            rpc_message.rpc("Время истекло — выживший погиб на крюке.")
            _set_state(vid, S_DEAD)
            _check_win()

    # ---- отложенные эффекты ----
    for i in range(delayed.size() - 1, -1, -1):
        if delayed[i]["t"] <= now:
            var d2: Dictionary = delayed[i]
            delayed.remove_at(i)
            if d2.has("type"):
                if d2["type"] == "dash_bonus" and players.has(d2["peer"]):
                    rpc_status.rpc(d2["peer"], "speed", 1.3, 3.0)
                elif d2["type"] == "post_gorilla" and players.has(d2["peer"]):
                    rpc_status.rpc(d2["peer"], "repair", 0.8, 80.0)
                elif d2["type"] == "detect_reset" and players.has(d2["peer"]):
                    rpc_detect.rpc(d2["peer"], 1.0, 0.0)
            elif players.has(d2["peer"]):
                _damage(d2["peer"], d2["dmg"])

    # ---- пассивка Дарвина «Адаптация к среде» ----
    for vid in players:
        var v: CharacterBody3D = players[vid]
        if v.is_hunter or v.char_id != "darwin" or v.state != S_ALIVE:
            continue
        if now - last_dmg.get(vid, -1000.0) >= 40.0 and now >= next_adapt.get(vid, 0.0):
            var hpos: Vector3 = hunter.global_position + Vector3(0, 1.5, 0) if hunter != null else v.global_position
            var visible_to_hunter := false
            if hunter != null and _dist(v, hunter) <= 30.0:
                visible_to_hunter = not _los(hunter.global_position + Vector3(0, 1.5, 0), v.global_position + Vector3(0, 1.0, 0))
            if not visible_to_hunter:
                v.apply_hp(minf(10.0, v.hp + 2.0))
                rpc_hp.rpc(vid, v.hp)
                next_adapt[vid] = now + 40.0
                last_dmg[vid] = now - 0.0

    # ---- погоня «Нарастающая угроза» ----
    if hunter != null and not chase_used:
        var best := 0
        var best_d := 12.0
        for vid in players:
            if players[vid].is_hunter or players[vid].state != S_ALIVE:
                continue
            var d3: float = _dist(hunter, players[vid])
            if d3 <= best_d:
                best_d = d3
                best = vid
        if best != 0 and best == chase_target and not _los(hunter.global_position + Vector3(0, 1.5, 0), players[best].global_position + Vector3(0, 1.0, 0)):
            chase_time += delta
            chase_lost = 0.0
        else:
            chase_lost += delta
            if chase_lost > 3.0:
                chase_time = 0.0
                chase_target = best
                chase_lost = 0.0
        if best != chase_target:
            chase_target = best
            chase_time = 0.0
        if chase_time >= 40.0:
            chase_used = true
            rpc_status.rpc(hunter_id, "speed", 1.12, 15.0)
            rpc_message.rpc("Охотник впадает в ярость погони!")

    # ---- индикатор опасности «Предвестник» ----
    if danger_acc >= 0.25 and hunter != null:
        danger_acc = 0.0
        throttle_acc = 0.0
        for vid in players:
            if players[vid].is_hunter or players[vid].state != S_ALIVE:
                continue
            var radius: float = DETECT_RADIUS * players[vid].detect_mult
            var near: bool = _dist(hunter, players[vid]) <= radius
            if bool(players[vid].get_meta("danger", false)) != near:
                players[vid].set_meta("danger", near)
                rpc_event.rpc("danger_%d" % vid, vid, 1.0 if near else 0.0, 0.0)

    _check_win()

func _repair_mult(pid: int) -> float:
    var m: float = players[pid].status.mult_of("repair")
    if players[pid].char_id == "tesla":
        m *= 1.3
    return m

func _los(from: Vector3, to: Vector3) -> bool:
    var q := PhysicsRayQueryParameters3D.create(from, to, 1)
    return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _check_win() -> void:
    if over:
        return
    if boarded.size() >= 3:
        over = true
        rpc_event.rpc("match_over", 1, 0.0, 0.0)
        rpc_message.rpc("ПОБЕДА ВЫЖИВШИХ! Поезд уходит.")
    else:
        var alive := 0
        for vid in players:
            if not players[vid].is_hunter and players[vid].state != S_DEAD and players[vid].state != S_ESCAPED:
                alive += 1
        if alive == 0 and players.size() > 1:
            over = true
            rpc_event.rpc("match_over", 0, 0.0, 0.0)
            rpc_message.rpc("ПОБЕДА ОХОТНИКА! Никто не ушёл.")

# ---------- Приоритет целей взаимодействия (клиент + сервер) ----------

func find_interact(pid: int) -> Array:
    var p: CharacterBody3D = players.get(pid)
    if p == null or p.state != S_ALIVE:
        return ["", -1]
    if p.is_hunter:
        for v in players:
            if v != pid and players[v].carried_by_id == pid and players[v].state == S_CARRIED:
                for i in HOOK_POS.size():
                    if p.global_position.distance_to(HOOK_POS[i]) <= 2.5:
                        return ["hook_place", i]
                return ["", -1]
        for v in players:
            if v != pid and players[v].state == S_DOWNED and p.global_position.distance_to(players[v].global_position) <= 2.5:
                return ["pickup", v]
        return ["", -1]
    # выживший
    if power_on:
        for i in TRAIN_POS.size():
            if p.global_position.distance_to(TRAIN_POS[i]) <= 4.0:
                return ["train", i]
    for v in players:
        if v != pid and players[v].state == S_HOOKED and p.global_position.distance_to(players[v].global_position) <= 2.5:
            return ["rescue", v]
    for v in players:
        if v != pid and players[v].state == S_ALIVE and players[v].hp < 10.0 and p.global_position.distance_to(players[v].global_position) <= 2.5:
            if p.status.mult_of("heal") > 0.0:
                return ["heal", v]
    for i in GEN_POS.size():
        if not gen_done[i] and p.global_position.distance_to(GEN_POS[i]) <= 2.5:
            if p.status.mult_of("repair") > 0.0:
                return ["gen", i]
    return ["", -1]

# ---------- Синхронизация: сервер -> все ----------

@rpc("authority", "call_local")
func rpc_state(vid: int, s: int) -> void:
    if players.has(vid):
        players[vid].apply_state(s)

@rpc("authority", "call_local")
func rpc_hp(vid: int, h: float) -> void:
    if players.has(vid):
        players[vid].apply_hp(h)

@rpc("authority", "call_local")
func rpc_status(vid: int, stat: String, mult: float, dur: float) -> void:
    if players.has(vid):
        players[vid].add_status(stat, mult, dur)

@rpc("authority", "call_local")
func rpc_stun(vid: int, t: float) -> void:
    if players.has(vid):
        players[vid].apply_stun(t)

@rpc("authority", "call_local")
func rpc_no_ability(vid: int, t: float) -> void:
    if players.has(vid):
        players[vid].apply_no_ability(t)

@rpc("authority", "call_local")
func rpc_no_clip(vid: int, t: float) -> void:
    if players.has(vid):
        players[vid].apply_no_clip(t)

@rpc("authority", "call_local")
func rpc_teleport(vid: int, pos: Vector3) -> void:
    if players.has(vid):
        players[vid].teleport(pos)

@rpc("authority", "call_local")
func rpc_pull(vid: int, dir: Vector3) -> void:
    if players.has(vid):
        players[vid].pull(dir)

@rpc("authority", "call_local")
func rpc_carried(vid: int, carrier: int) -> void:
    if players.has(vid):
        players[vid].set_carried(carrier)

@rpc("authority", "call_local")
func rpc_detect(vid: int, mult: float, dur: float) -> void:
    if players.has(vid):
        players[vid].detect_mult = mult

@rpc("authority", "call_local")
func rpc_vignette(vid: int, on: bool) -> void:
    if players.has(vid) and vid == multiplayer.get_unique_id():
        EventBus.vignette.emit(on)

@rpc("authority", "call_local")
func rpc_hook(vid: int, t: float) -> void:
    EventBus.hook_timer.emit(vid, t)

@rpc("authority", "call_local")
func rpc_gen(i: int, pct: float) -> void:
    gen_progress[i] = pct
    EventBus.generator_progress.emit(i, pct)

@rpc("authority", "call_local")
func rpc_train(i: int, pct: float) -> void:
    train_progress[i] = pct
    EventBus.train_progress.emit(i, pct)

@rpc("authority", "call_local")
func rpc_message(text: String) -> void:
    EventBus.show_message.emit(text)

@rpc("authority", "call_local")
func rpc_event(name: String, a: int, b: float, c: float) -> void:
    match name:
        "power_on":
            power_on = true
            EventBus.power_on.emit()
        "match_over":
            over = true
            EventBus.match_over.emit(a == 1)
        "cd":
            if a == multiplayer.get_unique_id():
                EventBus.ability_cooldown.emit(int(b), c)
        "danger":
            if a == multiplayer.get_unique_id():
                EventBus.danger.emit(b > 0.5)
        "vignette":
            if a == multiplayer.get_unique_id():
                EventBus.vignette.emit(b > 0.5)
        "red_grid":
            EventBus.red_grid.emit(a == 1)
        "syringe":
            EventBus.show_message.emit("В вас попал шприц! Замедление и отложенный урон.")
        "spark":
            if multiplayer.get_unique_id() == hunter_id:
                EventBus.show_message.emit("ИСКРА: генератор №%d" % (a + 1))
        "interrupt":
            EventBus.show_message.emit("Взаимодействие прервано!")
        _:
            if name.begins_with("danger_"):
                var vid := int(name.split("_")[1])
                if vid == multiplayer.get_unique_id():
                    EventBus.danger.emit(b > 0.5)

@rpc("authority", "call_local")
func rpc_effect(action: String, name: String, pos: Vector3, yaw: float) -> void:
    if action == "spawn":
        _spawn_effect_visual(name, pos, yaw)
    else:
        if effects.has(name):
            effects[name].queue_free()
            effects.erase(name)

func _spawn_effect_visual(name: String, pos: Vector3, yaw: float) -> void:
    if effects.has(name):
        return
    var node: Node3D
    match name:
        "plague_cloud":
            var parts := GPUParticles3D.new()
            parts.amount = 60
            parts.lifetime = 2.0
            var pm := ParticleProcessMaterial.new()
            pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
            pm.emission_sphere_radius = 5.0
            pm.direction = Vector3.UP
            pm.spread = 180.0
            pm.initial_velocity_min = 0.5
            pm.initial_velocity_max = 1.5
            pm.scale_min = 1.5
            pm.scale_max = 4.0
            pm.color = Color(0.3, 0.6, 0.2, 0.35)
            parts.process_material = pm
            var cm := MeshInstance3D.new()
            cm.mesh = BoxMesh.new()
            parts.draw_pass_1 = BoxMesh.new()
            node = parts
        "singularity":
            var s := MeshInstance3D.new()
            var sm := SphereMesh.new()
            sm.radius = 1.0
            sm.height = 2.0
            s.mesh = sm
            s.material_override = _mat(Color(0.05, 0.0, 0.1), 0.8)
            node = s
        "isolation":
            var body := StaticBody3D.new()
            body.collision_layer = 4
            body.collision_mask = 0
            var col := CollisionShape3D.new()
            var sh := BoxShape3D.new()
            sh.size = Vector3(5.0, 3.0, 0.3)
            col.shape = sh
            body.add_child(col)
            var mi := MeshInstance3D.new()
            var bm := BoxMesh.new()
            bm.size = Vector3(5.0, 3.0, 0.3)
            mi.mesh = bm
            mi.material_override = _mat(Color(0.4, 0.1, 0.2), 0.5)
            body.add_child(mi)
            node = body
    if node != null:
        node.position = pos
        node.rotation.y = yaw
        add_child(node)
        effects[name] = node
