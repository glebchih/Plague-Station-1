extends Control

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.07, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_build_solo_panel()

	var center := CenterContainer.new()
	center.name = "CenterContainer"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vb := VBoxContainer.new()
	vb.name = "VBoxContainer"
	vb.add_theme_constant_override("separation", 16)
	vb.custom_minimum_size = Vector2(380, 0)
	center.add_child(vb)

	var title := Label.new()
	title.text = "СТАНЦИЯ ЧУМЫ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	vb.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Асимметричный хоррор 4 против 1"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.modulate = Color(0.7, 0.8, 0.7)
	vb.add_child(subtitle)

	var chars_btn := Button.new()
	chars_btn.text = "Выбрать персонажа"
	chars_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/characters_menu.tscn"))
	vb.add_child(chars_btn)

	var start := Button.new()
	start.name = "StartGameButton"
	start.text = "Начать игру"
	start.pressed.connect(_on_start)
	vb.add_child(start)

	var hint := Label.new()
	hint.name = "StatusLabel"
	hint.text = "Кто первым начал поиск — становится хостом и Охотником."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.modulate = Color(0.7, 0.7, 0.7)
	vb.add_child(hint)

func _on_start() -> void:
	var start: Button = get_node("CenterContainer/VBoxContainer/StartGameButton")
	start.disabled = true
	start.text = "Поиск игроков..."
	var status: Label = get_node("CenterContainer/VBoxContainer/StatusLabel")
	status.text = "Ищем игроков в локальной сети (3 секунды)..."
	Matchmaker.start_matchmaking()
	Matchmaker.match_found.connect(_on_found, CONNECT_ONE_SHOT)
	Matchmaker.matchmaking_failed.connect(_on_failed, CONNECT_ONE_SHOT)

func _on_found(_port: int) -> void:
	get_tree().change_scene_to_file("res://scenes/match.tscn")

func _on_failed() -> void:
	var start: Button = get_node("CenterContainer/VBoxContainer/StartGameButton")
	start.disabled = false
	start.text = "Начать игру"
	var status: Label = get_node("CenterContainer/VBoxContainer/StatusLabel")
	status.text = "Не удалось начать матч. Попробуйте ещё раз."
	
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		print("[MENU] Нажата клавиша: ", event.physical_keycode)
		if event.physical_keycode == KEY_BRACKETRIGHT: # Ъ — охотник
			Matchmaker.start_solo("hunter")
		elif event.physical_keycode == KEY_APOSTROPHE: # Э — выживший (кто выбран в меню)
			Matchmaker.start_solo("survivor")
		elif event.physical_keycode == KEY_L: # Д — Дарвин
			GameState.local_character = "darwin"
			print("[MENU] Персонаж: darwin")
			Matchmaker.start_solo("survivor")
		elif event.physical_keycode == KEY_P: # З — Тесла
			GameState.local_character = "tesla"
			print("[MENU] Персонаж: tesla")
			Matchmaker.start_solo("survivor")
		elif event.physical_keycode == KEY_N: # Х — Ньютон
			GameState.local_character = "newton"
			print("[MENU] Персонаж: newton")
			Matchmaker.start_solo("survivor")
			
func _build_solo_panel() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(40, 260) # левая половина экрана, под вашим меню
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(200, 0)
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var title := Label.new()
	title.text = "Выбор персонажа"
	box.add_child(title)

	for cid in ["einstein", "tesla", "darwin", "curie", "newton"]:
		var btn := Button.new()
		btn.text = Characters.get_char(cid)["name"]
		btn.pressed.connect(_pick_char.bind(cid))
		box.add_child(btn)

	var b_shoot := Button.new()
	b_shoot.text = "СОЛО: за охотника"
	b_shoot.pressed.connect(func(): Matchmaker.start_solo("hunter"))
	box.add_child(b_shoot)

	var b_surv := Button.new()
	b_surv.text = "СОЛО: за выжившего"
	b_surv.pressed.connect(func(): Matchmaker.start_solo("survivor"))
	box.add_child(b_surv)

func _pick_char(cid: String) -> void:
	GameState.local_character = cid
	print("[MENU] Выбран персонаж: ", cid)
