extends Control

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.07, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.custom_minimum_size = Vector2(420, 0)
	center.add_child(vb)

	var title := Label.new()
	title.text = "ВЫБОР ПЕРСОНАЖА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	vb.add_child(title)

	for id in Characters.CHARACTERS:
		var data: Dictionary = Characters.CHARACTERS[id]
		var btn := Button.new()
		btn.text = "%s — %s" % [data["name"], _role_text(data)]
		btn.pressed.connect(_on_pick.bind(id))
		btn.name = "btn_" + id
		vb.add_child(btn)
		if GameState.local_character == id:
			btn.modulate = Color(0.6, 1.0, 0.6)

	var back := Button.new()
	back.text = "Назад"
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	vb.add_child(back)

func _role_text(data: Dictionary) -> String:
	return "Охотник" if data["role"] == "hunter" else "Выживший"

func _on_pick(id: String) -> void:
	GameState.local_character = id
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
