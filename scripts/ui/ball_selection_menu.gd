extends CanvasLayer

const BALL_VARIANTS: Array[Dictionary] = [
	{
		"id": &"cobalt",
		"name": "Cobalt Pearl",
		"subtitle": "Perłowy granat",
		"description": "Głęboki kobaltowy lakier z subtelnym perłowym połyskiem.",
		"path": "res://assets/models/bowling_ball.glb",
		"accent": Color("#2365d8")
	},
	{
		"id": &"crimson",
		"name": "Crimson Strike",
		"subtitle": "Czerwień i srebro",
		"description": "Czarno-czerwona żywica z dynamicznymi srebrnymi smugami.",
		"path": "res://assets/models/bowling_ball_crimson.glb",
		"accent": Color("#b52b3a")
	},
	{
		"id": &"nebula",
		"name": "Nebula",
		"subtitle": "Kosmiczny wir",
		"description": "Turkus, błękit i fiolet połączone w płynny marmurkowy wzór.",
		"path": "res://assets/models/bowling_ball_nebula.glb",
		"accent": Color("#23c1d9")
	},
	{
		"id": &"copper",
		"name": "Copper Strike",
		"subtitle": "Grafit i miedź",
		"description": "Elegancki grafit przełamany ciepłymi miedziano-złotymi żyłkami.",
		"path": "res://assets/models/bowling_ball_copper.glb",
		"accent": Color("#bd783c")
	},
	{
		"id": &"emerald",
		"name": "Emerald Wave",
		"subtitle": "Szmaragdowa fala",
		"description": "Głęboka zieleń z jasnymi, perłowymi pasmami.",
		"path": "res://assets/models/bowling_ball_emerald.glb",
		"accent": Color("#269a69")
	}
]

const COLOR_PANEL := Color("#281d19")
const COLOR_PANEL_LIGHT := Color("#352720")
const COLOR_TEXT := Color("#f2e4c9")
const COLOR_MUTED := Color("#c1aa8e")
const COLOR_GOLD := Color("#d0a06f")
const COLOR_BURGUNDY := Color("#681f29")

var _controller: Node
var _ball: Node3D
var _is_open: bool = false
var _tree_was_paused_before_menu: bool = false
var _current_index: int = 0
var _selected_index: int = 0

var _overlay: Control
var _preview_viewport: SubViewport
var _preview_root: Node3D
var _preview_instance: Node3D
var _selected_name_label: Label
var _description_label: Label
var _cards: Array[Button] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 30

	_controller = get_node("../BowlingController")
	_ball = get_node("../BowlingBall") as Node3D

	_controller.connect("ball_selection_toggle_requested", Callable(self, "_toggle_menu"))
	_controller.connect("ball_selection_move_requested", Callable(self, "_move_selection"))
	_controller.connect("ball_selection_confirm_requested", Callable(self, "_confirm_selection"))
	_controller.connect("ball_selection_cancel_requested", Callable(self, "_cancel_selection"))
	_controller.connect("controller_disconnected", Callable(self, "_on_controller_disconnected"))


func _process(delta: float) -> void:
	if _is_open and _preview_instance != null and is_instance_valid(_preview_instance):
		_preview_instance.rotate_y(delta * 0.24)


func _unhandled_key_input(event: InputEvent) -> void:
	if not _is_open or not (event is InputEventKey):
		return

	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	match key_event.keycode:
		KEY_LEFT:
			_move_selection(-1)
			get_viewport().set_input_as_handled()
		KEY_RIGHT:
			_move_selection(1)
			get_viewport().set_input_as_handled()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_confirm_selection()
			get_viewport().set_input_as_handled()
		KEY_ESCAPE, KEY_BACKSPACE:
			_cancel_selection()
			get_viewport().set_input_as_handled()


func _toggle_menu() -> void:
	if _is_open:
		_close_menu()
	else:
		_open_menu()


func _open_menu() -> void:
	if not GameSessionData.is_started:
		return

	_selected_index = _current_index
	_tree_was_paused_before_menu = get_tree().paused
	_is_open = true
	_build_overlay()
	_controller.call("set_ball_selection_mode", true)
	get_tree().paused = true
	_update_selection_display()
	print("BALL SELECTION OPENED")


func _close_menu() -> void:
	if not _is_open:
		return

	_is_open = false
	_controller.call("set_ball_selection_mode", false)
	get_tree().paused = _tree_was_paused_before_menu
	_tree_was_paused_before_menu = false

	if _overlay != null and is_instance_valid(_overlay):
		_overlay.queue_free()

	_overlay = null
	_preview_viewport = null
	_preview_root = null
	_preview_instance = null
	_selected_name_label = null
	_description_label = null
	_cards.clear()
	print("BALL SELECTION CLOSED")


func _on_controller_disconnected() -> void:
	_close_menu()


func _move_selection(direction: int) -> void:
	if not _is_open or direction == 0:
		return

	_selected_index = posmod(_selected_index + signi(direction), BALL_VARIANTS.size())
	_update_selection_display()


func _on_variant_card_pressed(index: int) -> void:
	if not _is_open:
		return

	_selected_index = clampi(index, 0, BALL_VARIANTS.size() - 1)
	_update_selection_display()


func _confirm_selection() -> void:
	if not _is_open or _ball == null:
		return

	var variant: Dictionary = BALL_VARIANTS[_selected_index]
	var model_path := String(variant["path"])
	var model_changed := bool(_ball.call("set_visual_model", model_path))
	if not model_changed:
		return

	_current_index = _selected_index
	print("Selected ball: ", variant["name"])
	_close_menu()


func _cancel_selection() -> void:
	_close_menu()


func _build_overlay() -> void:
	_overlay = Control.new()
	_overlay.name = "BallSelectionOverlay"
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_overlay)

	var shade := ColorRect.new()
	shade.color = Color(0.012, 0.008, 0.007, 0.78)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(940.0, 600.0)
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(COLOR_PANEL, COLOR_GOLD, 16, 2)
	)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 9)
	margin.add_child(content)

	var title := _make_label("WYBIERZ KULĘ", 27, COLOR_TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	var subtitle := _make_label(
		"Wskaż wzór, obejrzyj go w podglądzie i zatwierdź wybór.",
		12,
		COLOR_MUTED
	)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(subtitle)

	var preview_panel := PanelContainer.new()
	preview_panel.custom_minimum_size = Vector2(0.0, 270.0)
	preview_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color("#1e1714"), Color("#70543f"), 10, 1)
	)
	content.add_child(preview_panel)

	var preview_margin := MarginContainer.new()
	preview_margin.add_theme_constant_override("margin_left", 8)
	preview_margin.add_theme_constant_override("margin_right", 8)
	preview_margin.add_theme_constant_override("margin_top", 7)
	preview_margin.add_theme_constant_override("margin_bottom", 7)
	preview_panel.add_child(preview_margin)

	var viewport_container := SubViewportContainer.new()
	viewport_container.custom_minimum_size = Vector2(860.0, 250.0)
	viewport_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewport_container.stretch = true
	viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_margin.add_child(viewport_container)

	_preview_viewport = SubViewport.new()
	_preview_viewport.size = Vector2i(860, 250)
	_preview_viewport.own_world_3d = true
	_preview_viewport.transparent_bg = false
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport_container.add_child(_preview_viewport)

	_create_preview_world()

	_selected_name_label = _make_label("", 21, COLOR_GOLD)
	_selected_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_selected_name_label)

	_description_label = _make_label("", 12, COLOR_MUTED)
	_description_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_description_label)

	var cards_row := HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 8)
	cards_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(cards_row)

	_cards.clear()
	for index in range(BALL_VARIANTS.size()):
		var card := _make_variant_card(index)
		cards_row.add_child(card)
		_cards.append(card)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(footer)

	var hint := _make_label("D-PAD  ZMIANA     A  WYBIERZ     B  ANULUJ", 11, COLOR_MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(hint)

	var cancel_button := _make_action_button("ANULUJ  [B]", false)
	cancel_button.pressed.connect(_cancel_selection)
	footer.add_child(cancel_button)

	var confirm_button := _make_action_button("WYBIERZ  [A]", true)
	confirm_button.pressed.connect(_confirm_selection)
	footer.add_child(confirm_button)


func _create_preview_world() -> void:
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#1e1714")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#cbb89c")
	environment.ambient_light_energy = 0.78
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_environment.environment = environment
	_preview_viewport.add_child(world_environment)

	_preview_root = Node3D.new()
	_preview_root.name = "PreviewRoot"
	_preview_viewport.add_child(_preview_root)

	var camera := Camera3D.new()
	camera.name = "PreviewCamera"
	camera.position = Vector3(0.0, 0.19, 0.68)
	camera.fov = 39.0
	_preview_root.add_child(camera)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	camera.current = true

	var key_light := DirectionalLight3D.new()
	key_light.name = "PreviewKeyLight"
	key_light.rotation_degrees = Vector3(-32.0, -26.0, -18.0)
	key_light.light_color = Color("#fff0d9")
	key_light.light_energy = 2.1
	key_light.shadow_enabled = true
	_preview_root.add_child(key_light)

	var fill_light := OmniLight3D.new()
	fill_light.name = "PreviewFillLight"
	fill_light.position = Vector3(0.34, 0.08, 0.28)
	fill_light.light_color = Color("#9fc9f4")
	fill_light.light_energy = 0.65
	fill_light.omni_range = 1.6
	fill_light.shadow_enabled = false
	_preview_root.add_child(fill_light)

	var rim_light := OmniLight3D.new()
	rim_light.name = "PreviewRimLight"
	rim_light.position = Vector3(-0.32, 0.25, -0.22)
	rim_light.light_color = Color("#efb66f")
	rim_light.light_energy = 1.0
	rim_light.omni_range = 1.4
	rim_light.shadow_enabled = false
	_preview_root.add_child(rim_light)


func _make_variant_card(index: int) -> Button:
	var variant: Dictionary = BALL_VARIANTS[index]
	var button := Button.new()
	button.custom_minimum_size = Vector2(160.0, 66.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.pressed.connect(_on_variant_card_pressed.bind(index))

	var inner := VBoxContainer.new()
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.alignment = BoxContainer.ALIGNMENT_CENTER
	inner.add_theme_constant_override("separation", 4)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(inner)

	var swatch := ColorRect.new()
	swatch.color = variant["accent"]
	swatch.custom_minimum_size = Vector2(34.0, 5.0)
	swatch.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(swatch)

	var title := _make_label(String(variant["name"]), 11, COLOR_TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inner.add_child(title)

	_style_variant_card(button, index)
	return button


func _style_variant_card(button: Button, index: int) -> void:
	var is_selected := index == _selected_index
	var variant: Dictionary = BALL_VARIANTS[index]
	var accent: Color = variant["accent"]
	var background := Color("#4b3027") if is_selected else Color("#352720")
	var border := COLOR_GOLD if is_selected else Color("#634936")

	button.add_theme_stylebox_override(
		"normal",
		_make_panel_style(background, border, 8, 2 if is_selected else 1)
	)
	button.add_theme_stylebox_override(
		"hover",
		_make_panel_style(Color("#57352b"), accent, 8, 2)
	)
	button.add_theme_stylebox_override(
		"pressed",
		_make_panel_style(Color("#211815"), COLOR_GOLD, 8, 2)
	)
	button.add_theme_stylebox_override(
		"focus",
		_make_panel_style(background, COLOR_GOLD, 8, 2)
	)


func _update_selection_display() -> void:
	if not _is_open:
		return

	var variant: Dictionary = BALL_VARIANTS[_selected_index]
	_selected_name_label.text = String(variant["name"]).to_upper() + "  ·  " + String(variant["subtitle"])
	_description_label.text = String(variant["description"])

	for index in range(_cards.size()):
		_style_variant_card(_cards[index], index)

	_load_preview_model(String(variant["path"]))


func _load_preview_model(model_path: String) -> void:
	if _preview_instance != null and is_instance_valid(_preview_instance):
		_preview_instance.queue_free()
		_preview_instance = null

	var packed_scene := load(model_path) as PackedScene
	if packed_scene == null:
		_description_label.text = "Nie udało się załadować podglądu modelu."
		push_error("Could not load bowling ball preview: " + model_path)
		return

	_preview_instance = packed_scene.instantiate() as Node3D
	if _preview_instance == null:
		_description_label.text = "Nieprawidłowy model kuli."
		push_error("Bowling ball preview root must be Node3D: " + model_path)
		return

	_preview_instance.scale = Vector3.ONE * 2.0
	_preview_root.add_child(_preview_instance)


func _make_action_button(text_value: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(142.0, 42.0)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_color", COLOR_TEXT)
	button.add_theme_stylebox_override(
		"normal",
		_make_panel_style(COLOR_BURGUNDY if primary else COLOR_PANEL_LIGHT, COLOR_GOLD if primary else Color("#80624a"), 7, 1)
	)
	button.add_theme_stylebox_override(
		"hover",
		_make_panel_style(Color("#87313d") if primary else Color("#49352b"), COLOR_GOLD, 7, 2)
	)
	button.add_theme_stylebox_override(
		"pressed",
		_make_panel_style(Color("#45151d"), COLOR_GOLD, 7, 2)
	)
	return button


func _make_label(text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_panel_style(background: Color, border: Color, radius: int, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	return style
