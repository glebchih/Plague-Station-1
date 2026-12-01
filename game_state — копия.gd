extends Node
## Выбор персонажа + сборка InputMap кодом (редактор настраивать не нужно).

var local_character: String = "einstein"
var server_port: int = 8912
var is_host: bool = false

func _ready() -> void:
	_setup_input()

func _setup_input() -> void:
	var keys := {
		"move_forward": [KEY_W], "move_back": [KEY_S],
		"move_left": [KEY_A], "move_right": [KEY_D],
		"interact": [KEY_E],
		"ability1": [KEY_1], "ability2": [KEY_2],
		"ability3": [KEY_3], "ability4": [KEY_Q],
	}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("attack", mb)
