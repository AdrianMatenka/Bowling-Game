extends Control

const MIN_WINDOW_SIZE := Vector2i(1050, 650)

const COLOR_BACKGROUND := Color("#241917")
const COLOR_PANEL := Color("#f2e4c9")
const COLOR_CARD := Color("#f8efdf")
const COLOR_CARD_HOVER := Color("#ead7b7")
const COLOR_ACCENT := Color("#96313a")
const COLOR_ACCENT_DARK := Color("#681f29")
const COLOR_TEXT := Color("#492f29")
const COLOR_MUTED := Color("#80695b")
const COLOR_WARNING := Color("#9d252d")
const COLOR_BORDER := Color("#673037")
const COLOR_FIELD := Color("#fff9ee")

var _player_count: int = 1
var _selected_mode: StringName = &"classic_bowling"

var _screen_content: VBoxContainer
var _footer: HBoxContainer
var _step_label: Label
var _message_label: Label

var _name_fields: Array[LineEdit] = []
var _ip_fields: Array[LineEdit] = []
var _player_names: Array[String] = []
var _player_ips: Array[String] = []
var _display_font: SystemFont


func _ready() -> void:
	_display_font = SystemFont.new()
	_display_font.font_names = PackedStringArray(["Georgia", "Times New Roman"])
	var classic_theme := Theme.new()
	classic_theme.default_font = _display_font
	theme = classic_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_shell()
	_show_player_count()


func _build_shell() -> void:
	var background := ColorRect.new()
	background.color = Color(0.055, 0.025, 0.025, 0.68)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_theme_constant_override("margin_left", 24)
	center.add_theme_constant_override("margin_right", 24)
	center.add_theme_constant_override("margin_top", 20)
	center.add_theme_constant_override("margin_bottom", 20)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 560)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", _panel_style(COLOR_PANEL, COLOR_BORDER, 18))
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 13)
	margin.add_child(layout)

	var brand := Label.new()
	brand.text = "STRIKE  /  ZONE   •   BOWLING"
	brand.add_theme_font_size_override("font_size", 14)
	brand.add_theme_color_override("font_color", COLOR_ACCENT_DARK)
	brand.add_theme_constant_override("outline_size", 0)
	layout.add_child(brand)

	var title := Label.new()
	title.text = "Przygotuj rozgrywkę"
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", COLOR_TEXT)
	layout.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Skonfiguruj graczy, kontrolery i wybierz tryb gry."
	subtitle.add_theme_font_size_override("font_size", 15)
	subtitle.add_theme_color_override("font_color", COLOR_MUTED)
	layout.add_child(subtitle)

	_step_label = Label.new()
	_step_label.add_theme_font_size_override("font_size", 12)
	_step_label.add_theme_color_override("font_color", COLOR_ACCENT)
	layout.add_child(_step_label)

	var separator := HSeparator.new()
	separator.add_theme_color_override("color", Color("#b99d7b"))
	layout.add_child(separator)

	_screen_content = VBoxContainer.new()
	_screen_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_screen_content.add_theme_constant_override("separation", 12)
	layout.add_child(_screen_content)

	_message_label = Label.new()
	_message_label.add_theme_font_size_override("font_size", 13)
	_message_label.add_theme_color_override("font_color", COLOR_WARNING)
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(_message_label)

	_footer = HBoxContainer.new()
	_footer.alignment = BoxContainer.ALIGNMENT_END
	_footer.add_theme_constant_override("separation", 12)
	layout.add_child(_footer)


func _show_player_count() -> void:
	_clear_screen()
	_step_label.text = "KROK 1 Z 3  ·  LICZBA GRACZY"

	var prompt := _make_label("Ile osób gra?", 21, COLOR_TEXT)
	_screen_content.add_child(prompt)

	var description := _make_label(
		"Każdy gracz będzie korzystał z własnego telefonu jako kontrolera.",
		14,
		COLOR_MUTED
	)
	_screen_content.add_child(description)

	var spacer := Control.new()
	spacer.custom_minimum_size.y = 12
	_screen_content.add_child(spacer)

	var options := GridContainer.new()
	options.columns = 4
	options.add_theme_constant_override("h_separation", 12)
	options.add_theme_constant_override("v_separation", 12)
	_screen_content.add_child(options)

	for count in range(1, 5):
		var button := Button.new()
		button.custom_minimum_size = Vector2(145, 104)
		button.text = "%d\n%s" % [count, "GRACZ" if count == 1 else "GRACZY"]
		button.add_theme_font_size_override("font_size", 21)
		button.add_theme_color_override(
			"font_color",
			Color("#fff2df") if count == _player_count else COLOR_TEXT
		)
		button.add_theme_stylebox_override(
			"normal",
			_panel_style(COLOR_ACCENT_DARK if count == _player_count else COLOR_CARD, COLOR_BORDER, 9)
		)
		button.add_theme_stylebox_override("hover", _panel_style(COLOR_CARD_HOVER, COLOR_ACCENT, 9))
		button.add_theme_stylebox_override("pressed", _panel_style(COLOR_ACCENT_DARK, COLOR_ACCENT, 9))
		button.pressed.connect(_on_player_count_selected.bind(count))
		options.add_child(button)

	var note := _make_label(
		"Możesz skonfigurować od 1 do 4 graczy. Każdy musi mieć unikalny adres IP.",
		13,
		COLOR_MUTED
	)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_screen_content.add_child(note)

	var next := _make_button("Dalej  →", true)
	next.pressed.connect(_show_player_details)
	_footer.add_child(next)


func _on_player_count_selected(count: int) -> void:
	_player_count = clampi(count, 1, 4)
	_show_player_count()


func _show_player_details() -> void:
	var previous_names := _player_names.duplicate()
	var previous_ips := _player_ips.duplicate()

	_clear_screen()
	_name_fields.clear()
	_ip_fields.clear()
	_step_label.text = "KROK 2 Z 3  ·  GRACZE I TELEFONY"

	_screen_content.add_child(_make_label("Dane uczestników", 21, COLOR_TEXT))
	_screen_content.add_child(_make_label(
		"Wpisz nazwę gracza i lokalny adres IPv4 telefonu, na którym działa kontroler.",
		14,
		COLOR_MUTED
	))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_screen_content.add_child(scroll)

	var cards := VBoxContainer.new()
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", 9)
	scroll.add_child(cards)

	for index in range(_player_count):
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _panel_style(COLOR_CARD, Color("#b99d7b"), 7))
		cards.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var number := Label.new()
		number.text = "%02d" % (index + 1)
		number.custom_minimum_size = Vector2(38, 0)
		number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		number.add_theme_font_size_override("font_size", 19)
		number.add_theme_color_override("font_color", COLOR_ACCENT_DARK)
		row.add_child(number)

		var name_column := VBoxContainer.new()
		name_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_column.add_theme_constant_override("separation", 5)
		row.add_child(name_column)
		name_column.add_child(_make_label("NAZWA GRACZA", 11, COLOR_MUTED))

		var name_field := LineEdit.new()
		name_field.placeholder_text = "np. Gracz %d" % (index + 1)
		name_field.text = previous_names[index] if index < previous_names.size() else "Gracz %d" % (index + 1)
		name_field.custom_minimum_size = Vector2(190, 40)
		_style_line_edit(name_field)
		name_column.add_child(name_field)
		_name_fields.append(name_field)

		var ip_column := VBoxContainer.new()
		ip_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ip_column.add_theme_constant_override("separation", 5)
		row.add_child(ip_column)
		ip_column.add_child(_make_label("IP TELEFONU", 11, COLOR_MUTED))

		var ip_field := LineEdit.new()
		ip_field.placeholder_text = "np. 192.168.1.100"
		if index < previous_ips.size():
			ip_field.text = previous_ips[index]
		elif index == 0:
			ip_field.text = "192.168.1.100"
		ip_field.custom_minimum_size = Vector2(220, 40)
		_style_line_edit(ip_field)
		ip_column.add_child(ip_field)
		_ip_fields.append(ip_field)

	var back := _make_button("← Wstecz", false)
	back.pressed.connect(_on_player_details_back)
	_footer.add_child(back)

	var next := _make_button("Dalej  →", true)
	next.pressed.connect(_on_player_details_continue)
	_footer.add_child(next)


func _on_player_details_back() -> void:
	_store_player_fields()
	_show_player_count()


func _store_player_fields() -> void:
	_player_names.clear()
	_player_ips.clear()
	for field in _name_fields:
		_player_names.append(field.text.strip_edges())
	for field in _ip_fields:
		_player_ips.append(field.text.strip_edges())


func _on_player_details_continue() -> void:
	var validation_error := _validate_player_fields()
	if not validation_error.is_empty():
		_message_label.text = validation_error
		return
	_store_player_fields()
	_show_game_mode()


func _validate_player_fields() -> String:
	var names: Array[String] = []
	var addresses: Array[String] = []

	for index in range(_player_count):
		var player_name := _name_fields[index].text.strip_edges()
		var player_ip := _ip_fields[index].text.strip_edges()

		if player_name.is_empty():
			return "Wpisz nazwę gracza %d." % (index + 1)
		if not _is_valid_ipv4(player_ip):
			return "Adres IP gracza %d jest nieprawidłowy. Podaj adres IPv4, np. 192.168.1.100." % (index + 1)
		if names.has(player_name.to_lower()):
			return "Każdy gracz musi mieć inną nazwę."
		if addresses.has(player_ip):
			return "Każdy telefon musi mieć unikalny adres IP."

		names.append(player_name.to_lower())
		addresses.append(player_ip)

	return ""


func _is_valid_ipv4(address: String) -> bool:
	var parts := address.split(".", true)
	if parts.size() != 4:
		return false

	for part in parts:
		if part.is_empty() or not part.is_valid_int():
			return false
		for character in part:
			if not character.is_valid_int():
				return false
		if part.length() > 1 and part.begins_with("0"):
			return false
		var octet := int(part)
		if octet < 0 or octet > 255:
			return false

	return true


func _show_game_mode() -> void:
	_clear_screen()
	_step_label.text = "KROK 3 Z 3  ·  TRYB GRY"
	_screen_content.add_child(_make_label("Wybierz wariant kręgli", 21, COLOR_TEXT))
	_screen_content.add_child(_make_label(
		"Na razie dostępny jest tryb klasyczny. Kolejne warianty dodamy później.",
		14,
		COLOR_MUTED
	))

	var modes := HBoxContainer.new()
	modes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	modes.add_theme_constant_override("separation", 14)
	_screen_content.add_child(modes)

	var classic := _make_mode_card(
		"KLASYCZNE KRĘGLE",
		"10 kręgli · 10 rund · standardowa punktacja",
		"DOSTĘPNY",
		true
	)
	classic.pressed.connect(func() -> void:
		_selected_mode = &"classic_bowling"
		_message_label.text = ""
	)
	modes.add_child(classic)

	var hundred := _make_mode_card(
		"100 KRĘGLI",
		"Duża formacja i zupełnie nowe zasady",
		"WKRÓTCE",
		false
	)
	modes.add_child(hundred)

	var back := _make_button("← Wstecz", false)
	back.pressed.connect(_show_player_details)
	_footer.add_child(back)

	var start := _make_button("Rozpocznij grę  →", true)
	start.pressed.connect(_start_game)
	_footer.add_child(start)


func _make_mode_card(title_text: String, description_text: String, status_text: String, enabled: bool) -> Button:
	var button := Button.new()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(260, 175)
	button.disabled = not enabled
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_stylebox_override(
		"normal",
		_panel_style(COLOR_ACCENT_DARK if enabled else Color("#e6d9c2"), COLOR_BORDER if enabled else Color("#c4b397"), 9)
	)
	button.add_theme_stylebox_override("hover", _panel_style(COLOR_CARD_HOVER, COLOR_ACCENT, 9))
	button.add_theme_stylebox_override(
		"disabled",
		_panel_style(Color("#e6d9c2"), Color("#c4b397"), 9)
	)
	button.add_theme_color_override("font_color", Color("#fff2df") if enabled else Color("#8b8072"))

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var title := _make_label(
		title_text,
		18,
		Color("#fff2df") if enabled else Color("#786f64")
	)
	var description := _make_label(
		description_text,
		13,
		Color("#e4cdb0") if enabled else Color("#8b8072")
	)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var status := _make_label(
		status_text,
		11,
		Color("#e6c58e") if enabled else Color("#8b8072")
	)

	for card_label in [status, title, description]:
		card_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	content.add_child(status)
	content.add_child(title)
	content.add_child(description)
	button.add_child(content)
	return button


func _start_game() -> void:
	if _player_names.size() != _player_count or _player_ips.size() != _player_count:
		_message_label.text = "Wróć do danych graczy i sprawdź konfigurację."
		return

	GameSessionData.reset()
	GameSessionData.game_mode_id = _selected_mode

	for index in range(_player_count):
		var player = GameSessionData.add_player(
			_player_names[index],
			_player_ips[index]
		)
		if player == null:
			_message_label.text = "Nie udało się zapisać danych gracza %d." % (index + 1)
			return

	if not GameSessionData.start():
		_message_label.text = "Nie udało się rozpocząć sesji. Sprawdź dane graczy."
		return

	# The bowling camera and hall are already running behind this overlay.
	# Starting the session wakes the GameManager and connects the first phone.
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	print("Setup complete. Starting game with ", _player_count, " player(s).")


func _clear_screen() -> void:
	for child in _screen_content.get_children():
		child.queue_free()
	for child in _footer.get_children():
		child.queue_free()
	_message_label.text = ""


func _make_label(text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_button(text_value: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(150 if not primary else 205, 46)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", Color("#fff2df") if primary else COLOR_TEXT)
	button.add_theme_stylebox_override(
		"normal",
		_panel_style(COLOR_ACCENT_DARK if primary else COLOR_CARD, COLOR_BORDER, 7)
	)
	button.add_theme_stylebox_override(
		"hover",
		_panel_style(COLOR_ACCENT if primary else COLOR_CARD_HOVER, COLOR_BORDER, 7)
	)
	button.add_theme_stylebox_override("pressed", _panel_style(Color("#511821"), COLOR_ACCENT, 7))
	return button


func _style_line_edit(field: LineEdit) -> void:
	field.add_theme_color_override("font_color", COLOR_TEXT)
	field.add_theme_color_override("font_placeholder_color", COLOR_MUTED)
	field.add_theme_font_size_override("font_size", 14)
	field.add_theme_stylebox_override("normal", _panel_style(COLOR_FIELD, Color("#b99d7b"), 5))
	field.add_theme_stylebox_override("focus", _panel_style(COLOR_FIELD, COLOR_ACCENT, 5))


func _panel_style(background: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	if background == COLOR_PANEL:
		style.shadow_color = Color(0.08, 0.025, 0.025, 0.30)
		style.shadow_size = 8
	return style
