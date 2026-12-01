extends Node
## Все персонажи и способности из док-плана — как данные.

const CHARACTERS := {
	"einstein": {
		"name": "Альберт Эйнштейн", "role": "survivor", "speed": 4.0, "max_hp": 10.0,
		"abilities": [
			{"id": "impulse", "name": "Гравитационный импульс", "slot": 1, "cd": 50.0},
			{"id": "local_gravity", "name": "Локальная гравитация", "slot": 2, "cd": 45.0, "dur": 10.0},
			{"id": "relativity", "name": "Теория относительности", "slot": 3, "cd": 60.0, "dur": 6.0},
			{"id": "singularity", "name": "Сингулярность", "slot": 4, "cd": 80.0, "dur": 5.0},
		],
	},
	"newton": {
		"name": "Исаак Ньютон", "role": "survivor", "speed": 4.0, "max_hp": 10.0,
		"abilities": [
			{"id": "dash", "name": "Неудержимый рывок", "slot": 1, "cd": 50.0, "dur": 5.0},
			{"id": "center", "name": "Центр масс", "slot": 2, "cd": 60.0, "dur": 7.0},
		],
	},
	"tesla": {
		"name": "Никола Тесла", "role": "survivor", "speed": 4.0, "max_hp": 10.0,
		"abilities": [
			{"id": "pulse", "name": "Электроимпульс", "slot": 1, "cd": 45.0, "dur": 6.0},
			{"id": "overload", "name": "Перегрузка генератора", "slot": 2, "cd": 70.0, "dur": 10.0},
			{"id": "shield", "name": "Электрощит", "slot": 3, "cd": 55.0, "dur": 8.0},
		],
	},
	"darwin": {
		"name": "Чарльз Дарвин", "role": "survivor", "speed": 4.0, "max_hp": 10.0,
		"abilities": [
			{"id": "gorilla", "name": "Эволюция: Горилла", "slot": 1, "cd": 60.0, "dur": 8.0},
			{"id": "monkey", "name": "Эволюция: Обезьянка", "slot": 2, "cd": 70.0, "dur": 10.0},
		],
	},
	"doctor": {
		"name": "Чумной доктор", "role": "hunter", "speed": 5.6, "max_hp": 100.0,
		"abilities": [
			{"id": "cloud", "name": "Облако чумы", "slot": 1, "cd": 20.0, "dur": 12.0},
			{"id": "isolation", "name": "Изоляция", "slot": 2, "cd": 16.0, "dur": 15.0},
			{"id": "syringe", "name": "Метание шприцев", "slot": 3, "cd": 15.0},
			{"id": "great_mor", "name": "Великая мор", "slot": 4, "cd": 60.0, "dur": 10.0},
		],
	},
}

func get_char(id: String) -> Dictionary:
	return CHARACTERS.get(id, CHARACTERS["einstein"])

func get_abilities(id: String) -> Array:
	return get_char(id).get("abilities", [])
	
	const CHARACTERS := [
	{"name": "Альберт Эйнштейн", "hp": 10.0, "speed": 4.0},
	{"name": "Исаак Ньютон",     "hp": 10.0, "speed": 4.0},
	{"name": "Никола Тесла",     "hp": 10.0, "speed": 4.0},
	{"name": "Чарльз Дарвин",    "hp": 10.0, "speed": 4.0},
]
