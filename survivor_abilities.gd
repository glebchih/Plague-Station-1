extends Node
## ============================================================
##  Способности выживших (Эйнштейн, Ньютон, Тесла, Дарвин)
##  Прикрепите скрипт к дочернему узлу "Abilities" сцены игрока.
##  Управление: F — первая способность, R — вторая,
##  T — третья, G — четвёртая.
## ============================================================

signal ability_activated(id: String)

## Индекс персонажа: 0 — Эйнштейн, 1 — Ньютон, 2 — Тесла, 3 — Дарвин
@export var character_index := 0

## Скрипт игрока ставит true, когда персонаж лежит на земле или на крюке.
var disabled := false

const BASE_SPEED := 4.0
const DASH_SPEED := 8.0

# Порядок в списке = порядок кнопок: [0]=F, [1]=R, [2]=T, [3]=G
const CHAR_SKILLS := [
	["grav_impulse", "local_gravity", "singularity", "relativity"], # Эйнштейн
	["dash", "center_mass"],                                        # Ньютон
	["electro_impulse", "overload", "shield"],                      # Тесла
	["gorilla", "monkey"],                                          # Дарвин
]

const SKILLS := {
	# ---------- Эйнштейн ----------
	"grav_impulse":    {"key": KEY_F, "cd": 50.0, "title": "Гравитационный импульс"},
	"local_gravity":   {"key": KEY_R, "cd": 40.0, "title": "Локальная гравитация"},
	"singularity":     {"key": KEY_T, "cd": 80.0, "title": "Сингулярность"},
	"relativity":      {"key": KEY_G, "cd": 60.0, "title": "Теория относительности"},
	# ---------- Ньютон ----------
	"dash":            {"key": KEY_F, "cd": 50.0, "title": "Неудержимый рывок"},
	"center_mass":     {"key": KEY_R, "cd": 60.0, "title": "Центр масс"},
	# ---------- Тесла ----------
	"electro_impulse": {"key": KEY_F, "cd": 45.0, "title": "Электроимпульс"},
	"overload":        {"key": KEY_R, "cd": 70.0, "title": "Перегрузка генератора"},
	"shield":          {"key": KEY_T, "cd": 55.0, "title": "Электрощит"},
	# ---------- Дарвин ----------
	"gorilla":         {"key": KEY_F, "cd": 60.0, "title": "Эволюция: Горилла"},
	"monkey":          {"key": KEY_R, "cd": 70.0, "title": "Эволюция: Обезьянка"},
}

var _cooldowns := {}          # id навыка -> время готовности
var _effects := {}            # id эффекта -> время окончания
var _shield_used := false
var _newton_counter_ready := 0.0
var _darwin_last_hit := -1e12


func _ready() -> void:
	if owner:
		owner.add_to_group("survivors")


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _apply(effect_id: String, duration: float) -> void:
	_effects[effect_id] = _now() + duration


func _has(effect_id: String) -> bool:
	return _effects.has(effect_id) and _effects[effect_id] > _now()


func _cleanup() -> void:
	for id in _effects.keys():
		if _effects[id] <= _now():
			_effects.erase(id)


func _process(_delta: float) -> void:
	_cleanup()
	# Пассивка Дарвина: 40 сек без урона — +2 HP.
	# Проверку "не в прямой видимости охотника" добавите позже, когда появится логика видимости.
	if character_index == 3 and _now() - _darwin_last_hit >= 40.0:
		_darwin_last_hit = _now()
		if "hp" in owner and owner.hp < 10.0:
			owner.hp = minf(owner.hp + 2.0, 10.0)


func _unhandled_input(event: InputEvent) -> void:
	if disabled:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		for id in SKILLS:
			if SKILLS[id]["key"] == event.keycode and _owned(id):
				_try_use(id)


func _owned(id: String) -> bool:
	return character_index >= 0 and id in CHAR_SKILLS[character_index]


func _hunter() -> Node:
	return get_tree().get_first_node_in_group("hunter")


func _dir_to_hunter() -> Vector3:
	var h := _hunter()
	if h == null:
		return Vector3.ZERO
	return (h.global_position - owner.global_position).normalized()


func _buff_allies(radius: float, buff_id: String, duration: float) -> void:
	for node in get_tree().get_nodes_in_group("survivors"):
		if not is_instance_valid(node) or node == owner:
			continue
		if owner.global_position.distance_to(node.global_position) <= radius:
			var ab = node.get_node_or_null("Abilities")
			if ab:
				ab._apply(buff_id, duration)


# ---------------- Использование способностей ----------------

func _try_use(id: String) -> void:
	if _cooldowns.get(id, 0.0) > _now():
		return  # ещё на перезарядке
	_cooldowns[id] = _now() + SKILLS[id]["cd"]
	ability_activated.emit(id)

	match id:
		# ---------- Эйнштейн ----------
		"grav_impulse":
			hunter_knockback(_dir_to_hunter(), 3.0)
			hunter_stun(2.0)  # +1 сек, если охотник ударится о стену — см. hunter.gd
		"local_gravity":
			_apply("local_gravity", 10.0)
			_buff_allies(4.0, "ally_repair", 10.0)
		"singularity":
			_apply("singularity", 5.0)
			hunter_lock(5.0)
			hunter_pull(owner.global_position, 3.0, 5.0, 1.2)
		"relativity":
			_apply("relativity", 6.0)
			_buff_allies(7.0, "ally_speed", 6.0)
		# ---------- Ньютон ----------
		"dash":
			_apply("dash_active", 5.0)
			get_tree().create_timer(5.0).timeout.connect(
				func(): _apply("dash_after", 3.0))
		"center_mass":
			_apply("center_mass_self", 7.0)
			_buff_allies(4.0, "ally_resist", 7.0)
		# ---------- Тесла ----------
		"electro_impulse":
			_apply("electro_impulse", 6.0)
			var h := _hunter()
			if h and owner.global_position.distance_to(h.global_position) <= 6.0:
				hunter_stun(1.0)
				_apply("isolation_blocked", 5.0)  # охотник не может ставить "Изоляцию"
		"overload":
			_apply("overload", 10.0)
			if randf() < 0.3:  # искровой взрыв
				explosion_happened.emit()
				_buff_allies(5.0, "ally_slow", 6.0)
		"shield":
			_shield_used = false
			_apply("shield", 8.0)
			_buff_allies(4.0, "ally_resist", 8.0)
		# ---------- Дарвин ----------
		"gorilla":
			_apply("gorilla", 8.0)
			get_tree().create_timer(8.0).timeout.connect(
				func(): _apply("gorilla_penalty", 80.0))
		"monkey":
			_apply("monkey", 10.0)


# ---------- Вызовы к охотнику (он должен иметь эти методы) ----------

func hunter_stun(duration: float) -> void:
	var h := _hunter()
	if h and h.has_method("stun"):
		h.stun(duration)

func hunter_knockback(direction: Vector3, distance: float) -> void:
	var h := _hunter()
	if h and h.has_method("knockback"):
		h.knockback(direction, distance)

func hunter_lock(duration: float) -> void:
	var h := _hunter()
	if h and h.has_method("lock_abilities"):
		h.lock_abilities(duration)

func hunter_pull(center: Vector3, radius: float, duration: float, speed: float) -> void:
	var h := _hunter()
	if h and h.has_method("pull_to") and owner.global_position.distance_to(h.global_position) <= radius:
		h.pull_to(center, duration, speed)

signal explosion_happened


# ---------------- Публичный API для остальных скриптов ----------------

## Скорость игрока — используйте в движении: velocity = dir * abilities.move_speed()
func move_speed() -> float:
	if _has("gorilla"):
		return 3.2  # горилла медленнее
	if _has("center_mass_self"):
		return 0.0  # "Центр масс" — неподвижен
	var s := BASE_SPEED
	if _has("monkey"):
		s *= 1.4    # обезьянка: 5.6 м/с
	if _has("relativity") or _has("ally_speed"):
		s *= 1.2
	if _has("dash_active"):
		s = DASH_SPEED
	elif _has("dash_after"):
		s *= 1.3
	if _has("ally_slow"):
		s *= 0.9
	return s


## Рывок игнорирует стены — в движении отключайте коллизии, если true
func ignores_collisions() -> bool:
	return _has("dash_active")


## Может ли чинить генераторы
func can_repair() -> bool:
	if disabled:
		return false
	return not _has("monkey")   # обезьянка чинить не может


## Множитель скорости починки — progress += rate * abilities.repair_multiplier() * delta
func repair_multiplier() -> float:
	var m := 1.0
	if _has("local_gravity"):
		m *= 1.5        # +50% себе
	if _has("ally_repair"):
		m *= 1.15       # +15% от баффа союзника
	if _has("overload"):
		m *= 1.7        # +70% от перегрузки
	if _has("gorilla_penalty"):
		m *= 0.8        # штраф после гориллы
	if character_index == 2:
		m *= 1.3        # пассивка Теслы (+30% к работе с электричеством)
	return m


## Пассивка Теслы: 15% шанс вернуть 5% прогресса за тик починки
func repair_bonus() -> float:
	if character_index == 2 and randf() < 0.15:
		return 0.05
	return 0.0


## Фактический урон при ударе охотника — вызывайте ВМЕСТО прямого вычитания HP:
##   hp -= abilities.on_hit(4.0)
func on_hit(raw_damage: float) -> float:
	if disabled:
		return raw_damage
	# Тесла: щит блокирует первый удар
	if _has("shield") and not _shield_used:
		_shield_used = true
		_effects.erase("shield")
		return 0.0
	var dmg := raw_damage
	if character_index == 1:
		dmg *= 0.8                      # пассивка Ньютона: -20% урона
	if _has("gorilla"):
		dmg *= 0.5                      # горилла: удар = 2 HP
		hunter_stun(1.5)                # автоконтрудар гориллы
		hunter_knockback(_dir_to_hunter(), 2.0)
	if _has("center_mass_self"):
		dmg *= 0.7                      # -30% урона в "Центре масс"
	if _has("ally_resist"):
		dmg *= 0.85                     # бафф союзников снижает урон
	if character_index == 0:
		_apply("grav_bubble", 4.0)      # пузырь Эйнштейна замедляет охотника
	if character_index == 1 and _now() >= _newton_counter_ready:
		_newton_counter_ready = _now() + 50.0
		hunter_stun(6.0)                # автоконтрудар Ньютона
	return dmg


## Радиус обнаружения охотником (обезьянка: -50%)
func detection_multiplier() -> float:
	return 0.5 if _has("monkey") else 1.0


## Насколько охотник замедлен рядом с этим выжившим
func hunter_speed_multiplier(distance_to_me: float) -> float:
	var m := 1.0
	if _has("grav_bubble") and distance_to_me <= 3.0:
		m *= 0.6                        # пузырь: -40%
	if _has("relativity") and distance_to_me <= 7.0:
		m *= 0.8                        # поле: -20%
	return m


## Подсказка для интерфейса: какой навык на какой кнопке
## Подсказка для интерфейса: какой навык на какой кнопке
func get_key_hint(skill_id: String) -> String:
	var keys: Array[String] = ["F", "R", "T", "G"]
	var skills: Array = CHAR_SKILLS[character_index]
	var idx: int = skills.find(skill_id)
	if idx >= 0:
		return keys[idx]
	return ""
