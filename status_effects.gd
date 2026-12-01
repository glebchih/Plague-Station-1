class_name StatusEffects
extends RefCounted
## Компонент баффов/дебаффов. Живёт на сервере для каждого игрока.
## add(id, dur, params) — перезаписывает эффект с тем же id; tick() удаляет истёкшие.

var speed_mult := 1.0
var repair_mult := 1.0
var damage_taken_mult := 1.0
var detect_mult := 1.0
var shield_block := 0
var stun_left := 0.0
var no_repair := false
var no_heal := false

var _mods: Array = []
var _flags: Array = []

func add(id: String, dur: float, params: Dictionary = {}) -> void:
	for m in _mods.duplicate():
		if m["id"] == id:
			_mods.erase(m)
	for f in _flags.duplicate():
		if f["id"] == id:
			_flags.erase(f)
	params["id"] = id
	params["dur"] = dur
	if params.get("flag", "") != "":
		_flags.append(params)
	else:
		_mods.append(params)
	recalc()

func tick(delta: float) -> void:
	for m in _mods.duplicate():
		m["dur"] -= delta
		if m["dur"] <= 0.0:
			_mods.erase(m)
	for f in _flags.duplicate():
		f["dur"] -= delta
		if f["dur"] <= 0.0:
			_flags.erase(f)
	recalc()

func recalc() -> void:
	speed_mult = 1.0
	repair_mult = 1.0
	damage_taken_mult = 1.0
	detect_mult = 1.0
	for m in _mods:
		speed_mult *= m.get("speed", 1.0)
		repair_mult *= m.get("repair", 1.0)
		damage_taken_mult *= m.get("dmg", 1.0)
		detect_mult *= m.get("detect", 1.0)
	shield_block = 0
	no_repair = false
	no_heal = false
	stun_left = 0.0
	for f in _flags:
		match f.get("flag", ""):
			"shield":
				shield_block += 1
			"no_repair":
				no_repair = true
			"no_heal":
				no_heal = true
			"stun":
				stun_left = maxf(stun_left, f.get("dur", 0.0))

func consume_shield() -> bool:
	for f in _flags.duplicate():
		if f.get("flag", "") == "shield":
			_flags.erase(f)
			recalc()
			return true
	return false
