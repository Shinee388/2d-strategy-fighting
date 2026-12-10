extends Control
# Компьютерийн үндсэн selection дэлгэц. ЗӨВХӨН нийтлэг ability-ийн хүснэгт болон
# тоглогчдын төлөв (Thinking / Ready / Disconnected) харуулна.
# Тоглогчийн loadout, сонголт, Ready товч бүгд утсан дээр (privacy).
# Энд тоглогчдын хувийн loadout болон ready төлөв удирдагдана, хүчинтэй эсэхийг шалгана.

signal finished(result: Dictionary)
signal back_to_menu   # game.gd холбодог (Esc-ийг Game өөрөө боловсруулдаг)

var player_count: int = 2
var swap_mode: bool = false
var max_swaps: int = 2
var loadouts: Dictionary = {}   # өмнөх match-ийн loadout: утсанд урьдчилан тавина, swap тооцоход ашиглана

const BG := Color("#101010")
const ROW_BG := Color("#171717")
const DIVIDER := Color("#303030")
const TEXT := Color("#EEEEEE")
const TEXT_DIM := Color("#AAAAAA")

const STATUS_THINKING := Color("#9A9A9A")
const STATUS_READY := Color("#6FA876")
const STATUS_DISCONNECTED := Color("#B46A6A")

# Хүснэгтийн баганууд: [гарчиг, хамгийн бага өргөн]
const COLUMNS := [
	["Ability", 260], ["Type", 110], ["Damage", 120],
	["Mana", 80], ["Cooldown", 110], ["Additional effects", 320],
]

var _final: Dictionary = {}            # {player_id: {slot: path}} баталгаажсан loadout
var _ready_players: Dictionary = {}    # {player_id: true}
var _status_labels: Dictionary = {}    # {player_id: Label}
var _done: bool = false


func _ready() -> void:
	_build_ui()

	PhoneServer.selection_message.connect(_on_selection_message)
	PhoneServer.player_connected.connect(_on_player_changed)
	PhoneServer.player_disconnected.connect(_on_player_changed)

	PhoneServer.clear_selection_states()
	PhoneServer.set_mode("selection")
	for id in range(1, player_count + 1):
		_send_state(id, false)
	_update_statuses()


func _exit_tree() -> void:
	# Selection-оос Ready-гүйгээр гарвал (жишээ нь цэс рүү) утас lobby болно
	if not _done:
		PhoneServer.set_mode("lobby")


# ---------------- Утастай харилцах ----------------

func _send_state(player_id: int, locked: bool) -> void:
	var source: Dictionary = _final.get(player_id, loadouts.get(player_id, {}))
	PhoneServer.send_selection_state(player_id, {
		"t": "selection",
		"loadout": SkillCatalog.to_ids(source),
		"locked": locked,
		"rules": SkillCatalog.rules(),
	})


func _on_selection_message(player_id: int, msg: Dictionary) -> void:
	if msg.get("t") != "ready":
		return
	if player_id < 1 or player_id > player_count or _ready_players.has(player_id):
		return

	var loadout := SkillCatalog.paths_from_ids(msg.get("loadout", {}))
	var previous: Dictionary = loadouts.get(player_id, {})
	var error := SkillCatalog.validate(loadout, previous, swap_mode, max_swaps)
	if not error.is_empty():
		PhoneServer.send_to_player(player_id, {"t": "ready_error", "message": error})
		return

	_final[player_id] = loadout
	_ready_players[player_id] = true
	_send_state(player_id, true)
	PhoneServer.send_to_player(player_id, {"t": "ready_ok"})

	_update_statuses()
	_check_start()


func _on_player_changed(_player_id: int) -> void:
	_update_statuses()
	_check_start()


# Хоёр тоглогч Ready бөгөөд холбогдсон бол Arena эхэлнэ
func _check_start() -> void:
	if _done:
		return
	for id in range(1, player_count + 1):
		if not _ready_players.has(id) or not PhoneServer.is_player_connected(id):
			return

	_done = true
	await get_tree().create_timer(0.6).timeout   # "Ready" төлөв харагдах богино саатал
	PhoneServer.set_mode("battle")
	finished.emit(_final.duplicate(true))


# ---------------- Тоглогчдын төлөв ----------------

func _update_statuses() -> void:
	for id in _status_labels:
		var label: Label = _status_labels[id]
		var text := "Thinking"
		var color := STATUS_THINKING

		if not PhoneServer.is_player_connected(id):
			text = "Disconnected"
			color = STATUS_DISCONNECTED
		elif _ready_players.has(id):
			text = "Ready"
			color = STATUS_READY

		label.text = "Player %d  %s" % [id, text]
		label.add_theme_color_override("font_color", color)


# ---------------- UI ----------------

func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = BG
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 56)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	margin.add_child(root)

	# Header
	var title := Label.new()
	title.text = "Choose your loadout"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color.WHITE)
	root.add_child(title)

	root.add_child(_divider())

	# Ability хүснэгт
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = COLUMNS.size()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	scroll.add_child(grid)
	_fill_table(grid)

	root.add_child(_divider())

	# Footer
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 64)
	root.add_child(footer)

	for id in range(1, player_count + 1):
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 18)
		footer.add_child(label)
		_status_labels[id] = label


func _divider() -> ColorRect:
	var line := ColorRect.new()
	line.color = DIVIDER
	line.custom_minimum_size = Vector2(0, 1)
	return line


func _fill_table(grid: GridContainer) -> void:
	# Баганы гарчиг
	for i in COLUMNS.size():
		grid.add_child(_cell(COLUMNS[i][0], TEXT_DIM, COLUMNS[i][1], i == COLUMNS.size() - 1, false, 15))

	var all_entries := SkillCatalog.entries()

	# Элемент бүрээр бүлэглэнэ
	for element in SkillCatalog.ELEMENTS:
		var group: Array = []
		for entry in all_entries:
			if entry["element"] == element:
				group.append(entry)
		if group.is_empty():
			continue

		group.sort_custom(_sort_by_type)
		var color := Color(SkillCatalog.color_of(element))

		# Элементийн гарчиг мөр
		var heading := Label.new()
		heading.text = element.to_upper()
		heading.add_theme_font_size_override("font_size", 20)
		heading.add_theme_color_override("font_color", color)
		heading.custom_minimum_size = Vector2(0, 40)
		heading.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		grid.add_child(heading)
		for i in range(1, COLUMNS.size()):
			var spacer := Control.new()
			grid.add_child(spacer)

		for entry in group:
			_add_row(grid, entry, color)


func _sort_by_type(a: Dictionary, b: Dictionary) -> bool:
	var ta := SkillCatalog.TYPE_ORDER.find(a["type"])
	var tb := SkillCatalog.TYPE_ORDER.find(b["type"])
	if ta != tb:
		return ta < tb
	return String(a["name"]) < String(b["name"])


func _add_row(grid: GridContainer, entry: Dictionary, color: Color) -> void:
	var info := SkillCatalog.info(entry)
	var effects: Array = info["effects"]

	grid.add_child(_ability_cell(entry, color))
	grid.add_child(_cell(SkillCatalog.TYPE_NAMES.get(entry["type"], entry["type"]), TEXT_DIM, COLUMNS[1][1]))
	grid.add_child(_cell(info["damage"], TEXT, COLUMNS[2][1]))
	grid.add_child(_cell(info["mana"], TEXT, COLUMNS[3][1]))
	grid.add_child(_cell(info["cooldown"], TEXT, COLUMNS[4][1]))
	grid.add_child(_cell("  ·  ".join(effects) if not effects.is_empty() else "—",
		TEXT_DIM, COLUMNS[5][1], true, true))


# Ability: profile зураг (байвал) + нэр. Зураг байхгүй бол нэр дангаараа
func _ability_cell(entry: Dictionary, color: Color) -> Control:
	var panel := _panel(COLUMNS[0][1])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)

	var icon_path: String = entry.get("icon", "")
	if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
		var icon := TextureRect.new()
		icon.texture = load(icon_path)
		icon.custom_minimum_size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)

	var name_label := Label.new()
	name_label.text = entry["name"]
	name_label.add_theme_font_size_override("font_size", 18)
	name_label.add_theme_color_override("font_color", color)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name_label)
	return panel


func _panel(min_width: float, expand: bool = false) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = ROW_BG
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(min_width, 0)
	if expand:
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return panel


func _cell(text: String, color: Color, min_width: float, expand: bool = false,
		wrap: bool = false, font_size: int = 17) -> Control:
	var panel := _panel(min_width, expand)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_child(label)
	return panel
