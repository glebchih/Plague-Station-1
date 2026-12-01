extends CanvasLayer
## HUD: HP-сегменты, каналы, кулдауны, таймеры крюков, виньетки, тосты.
## Слушает EventBus, читает match_node (cool, players, gens, power).

var match_node: Node = null
var local_id := 1
var channels := {}
var hook_timers := {}
var _over := false

var _hp_boxes: Array = []
var _ch_bar: ColorRect
var _ch_label: Label
var _prompt: Label
var _toast_label: Label
var _toast_t := 0.0
var _gen_label: Label
var _board_label: Label
var _danger: Label
var _vignette: ColorRect
var _mor: ColorRect
var _suppress: Label
var _cool_row: HBoxContainer
var _over_label: Label
var _hook_label: Label

func _ready() -> void:
	local_id = multiplayer.get_unique_id()
	_build()
	EventBus.toast.connect(_on_toast)
	EventBus.hp_changed.connect(func(_id, _hp): _refresh_hp())
	EventBus.generator_done.connect(func(_id): _refresh_counters())
	EventBus.match_over.connect(_on_over)
	EventBus.cloud_changed.connect(func(on): _vignette.visible = on)
	EventBus.mor_changed.connect(func(on): _mor.visible = on)
	EventBus.danger_changed.connect(func(on): _danger.visible = on)
	EventBus.player_state.connect(func(_id, _st): _refresh_hp())
	EventBus.boarded_changed.connect(func(_n): _refresh_counters())

func set_channel(id: int, label: String, prog: float) -> void:
	channels[id] = {"label": label, "prog": prog}

func _build() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.color = Color(0.2, 0.6, 0.2, 0.25)
	_vignette.visible = false
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_vignette)

	_mor = ColorRect.new()
	_mor.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mor.color = Color(0.5, 0.0, 0.0, 0.3)
	_mor.visible = false
	_mor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_mor)

	# HP
	var hb := HBoxContainer.new()
	hb.position = Vector2(24, 24)
	root.add_child(hb)
	for i in 10:
		var r := ColorRect.new()
		r.custom_minimum_size = Vector2(22, 26)
		r.color = Color(0.4, 0.9, 0.4)
		hb.add_child(r)
		_hp_boxes.append(r)

	_gen_label = Label.new()
	_gen_label.position = Vector2(24, 58)
	root.add_child(_gen_label)

	_board_label = Label.new()
	_board_label.position = Vector2(24, 84)
	root.add_child(_board_label)

	_danger = Label.new()
	_danger.text = "ОПАСНОСТЬ"
	_danger.add_theme_font_size_override("font_size", 28)
	_danger.modulate = Color(1.0, 0.2, 0.2)
	_danger.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_danger.position = Vector2(400, 20)
	_danger.visible = false
	root.add_child(_danger)

	_suppress = Label.new()
	_suppress.text = "Способности подавлены сингулярностью"
	_suppress.modulate = Color(0.8, 0.4, 1.0)
	_suppress.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_suppress.position = Vector2(330, 60)
	_suppress.visible = false
	root.add_child(_suppress)

	_hook_label = Label.new()
	_hook_label.position = Vector2(24, 110)
	_hook_label.modulate = Color(1.0, 0.5, 0.4)
	root.add_child(_hook_label)

	_prompt = Label.new()
	_prompt.set_anchors_preset(Control.PRESET_CENTER)
	_prompt.position = Vector2(340, 300)
	_prompt.add_theme_font_size_override("font_size", 20)
	root.add_child(_prompt)

	_ch_bar = ColorRect.new()
	_ch_bar.custom_minimum_size = Vector2(0, 14)
	_ch_bar.color = Color(0.3, 0.9, 0.5)
	_ch_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_ch_bar.position = Vector2(300, 470)
	_ch_bar.size = Vector2(320, 14)
	_ch_bar.visible = false
	root.add_child(_ch_bar)

	_ch_label = Label.new()
	_ch_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_ch_label.position = Vector2(300, 440)
	root.add_child(_ch_label)

	_cool_row = HBoxContainer.new()
	_cool_row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_cool_row.position = Vector2(300, 500)
	_cool_row.add_theme_constant_override("separation", 12)
	root.add_child(_cool_row)
	for ab in Characters.get_abilities(GameState.local_character):
		var vb := VBoxContainer.new()
		var key := Label.new()
		key.text = ["", "1", "2", "3", "Q"][ab["slot"]]
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(key)
		var cd := Label.new()
		cd.name = "cd"
		cd.text = ab["name"]
		cd.add_theme_font_size_override("font_size", 12)
		cd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(cd)
		_cool_row.add_child(vb)

	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.position = Vector2(240, 100)
	_toast_label.add_theme_font_size_override("font_size", 20)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.visible = false
	root.add_child(_toast_label)

	_over_label = Label.new()
	_over_label.set_anchors_preset(Control.PRESET_CENTER)
	_over_label.position = Vector2(300, 250)
	_over_label.add_theme_font_size_override("font_size", 44)
	_over_label.visible = false
	root.add_child(_over_label)

	_refresh_hp()
	_refresh_counters()

# ---------- ОБНОВЛЕНИЕ ----------

func _refresh_hp() -> void:
	if not match_node or not match_node.st.has(local_id):
		return
	var hp: float = match_node.st[local_id]["hp"]
	for i in 10:
		var on := hp > float(i)
		_hp_boxes[i].color = Color(0.4, 0.9, 0.4) if on else Color(0.25, 0.1, 0.1)
		if on and hp <= 3.0:
			_hp_boxes[i].color = Color(0.9, 0.4, 0.3)

func _refresh_counters() -> void:
	if not match_node:
		return
	var done := 0
	for g in match_node.gens:
		if g.finished:
			done += 1
	_gen_label.text = "Генераторы: %d/%d %s" % [done, match_node.GEN_COUNT, "| ПОЕЗД АКТИВЕН" if match_node.power else ""]
	_board_label.text = "Уехали: %d/3" % match_node.boarded

func _on_toast(msg: String) -> void:
	_toast_label.text = msg
	_toast_label.visible = true
	_toast_t = 4.0

func _on_over(win: bool) -> void:
	_over = true
	_over_label.text = "ПОБЕДА ВЫЖИВШИХ!" if win else "ОХОТНИК ПОБЕДИЛ"
	_over_label.modulate = Color(0.4, 0.9, 0.4) if win else Color(0.9, 0.3, 0.3)
	_over_label.visible = true

func _process(delta: float) -> void:
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0:
			_toast_label.visible = false
	if _over or not match_node:
		return
	# канал
	if channels.has(local_id):
		_ch_bar.visible = true
		_ch_label.text = "%s  %d%%" % [channels[local_id]["label"], int(channels[local_id]["prog"] * 100)]
		_ch_bar.size.x = 320.0 * clampf(channels[local_id]["prog"], 0.0, 1.0)
	else:
		_ch_bar.visible = false
		_ch_label.text = ""
	# кулдауны
	var idx := 0
	for ab in Characters.get_abilities(GameState.local_character):
		if idx >= _cool_row.get_child_count():
			break
		var cd_label: Label = _cool_row.get_child(idx).get_node("cd")
		var left: float = match_node.cool.get(local_id, {}).get(ab["id"], 0.0)
		cd_label.text = ab["name"] + ("  %ds" % int(ceil(left))) if left > 0.0 else ab["name"]
		idx += 1
	# крюки команды
	var txt := ""
	for h in match_node.hooks:
		if h.occupant_net_id >= 0:
			txt += "Крюк: %d сек   " % int(ceil(h.time_left))
	_hook_label.text = txt
	# подсказка
	if match_node.players.has(local_id):
		_prompt.text = match_node.players[local_id].prompt_text
		_vignette.visible = match_node.players[local_id]._in_cloud
