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

var _setup_background: ColorRect
var _setup_center: CenterContainer
var _main_menu_layer: Control
var _game_camera: Camera3D
var _menu_camera_tour_tween: Tween
var _menu_camera_tour_active: bool = false
var _menu_camera_look_target: Vector3 = Vector3.ZERO
var _bowling_controller: Node
var _in_game_menu_button: Button
var _in_game_menu_open: bool = false
var _confirmation_dialog_open: bool = false
var _settings_return_to_game: bool = false
var _game_overlay_active: bool = false
var _tree_was_paused_before_overlay: bool = false
var _phone_cards_grid: GridContainer
var _ip_edit_overlay: Control
var _connection_notice: PanelContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_display_font = SystemFont.new()
	_display_font.font_names = PackedStringArray(["Georgia", "Times New Roman"])
	var classic_theme := Theme.new()
	classic_theme.default_font = _display_font
	theme = classic_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_game_camera = get_node_or_null("../../MainCamera") as Camera3D
	_bowling_controller = get_node_or_null("../../BowlingController")
	if _bowling_controller != null:
		if _bowling_controller.has_signal("controller_connected") and not _bowling_controller.is_connected("controller_connected", _on_controller_connected):
			_bowling_controller.connect("controller_connected", _on_controller_connected)
		if _bowling_controller.has_signal("controller_disconnected") and not _bowling_controller.is_connected("controller_disconnected", _on_controller_disconnected):
			_bowling_controller.connect("controller_disconnected", _on_controller_disconnected)
		if _bowling_controller.has_signal("connection_state_changed") and not _bowling_controller.is_connected("connection_state_changed", _on_controller_connection_state_changed):
			_bowling_controller.connect("connection_state_changed", _on_controller_connection_state_changed)
	_build_shell()

	if not GameSessionData.session_started.is_connected(_on_game_session_started):
		GameSessionData.session_started.connect(_on_game_session_started)

	_setup_background.visible = false
	_setup_center.visible = false
	if GameSessionData.is_started:
		_on_game_session_started()
		_set_menu_camera(false)
	else:
		_set_menu_camera(true)
		_show_main_menu()


func _build_shell() -> void:
	_setup_background = ColorRect.new()
	_setup_background.color = Color(0.055, 0.025, 0.025, 0.68)
	_setup_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_setup_background)

	_setup_center = CenterContainer.new()
	_setup_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_setup_center.add_theme_constant_override("margin_left", 24)
	_setup_center.add_theme_constant_override("margin_right", 24)
	_setup_center.add_theme_constant_override("margin_top", 20)
	_setup_center.add_theme_constant_override("margin_bottom", 20)
	add_child(_setup_center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 560)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", _panel_style(COLOR_PANEL, COLOR_BORDER, 18))
	_setup_center.add_child(panel)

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


func _set_menu_camera(menu_view: bool) -> void:
	if _game_camera == null:
		return

	if menu_view:
		# The main menu gets a slow, repeating cinematic tour of the bowling hall.
		_game_camera.set_process(false)
		_start_menu_camera_tour()
	else:
		# Stop the menu animation before bowling_camera.gd takes control again.
		_stop_menu_camera_tour()
		_game_camera.fov = 55.0
		_game_camera.set_process(true)

	_game_camera.make_current()


func _process(_delta: float) -> void:
	if _menu_camera_tour_active and is_instance_valid(_game_camera):
		_game_camera.look_at(_menu_camera_look_target, Vector3.UP)


func _get_menu_camera_shots() -> Array[Dictionary]:
	# main.tscn mirrors the imported hall on X/Z. The current room envelope is
	# about X=-6.97..5.45 and Z=-19.2..12.6; the approved Blender update extends
	# the lounge end farther to -24.2. Keep the whole camera path inside the
	# conservative, shorter envelope so it is safe before and after that GLB update.
	# Every shot changes both camera position and look target to reveal a new area.
	return [
		{
			# Wide establishing shot from the player approach, looking toward the pins.
			"position": Vector3(0.0, 3.8, -8.6),
			"target": Vector3(0.0, 1.2, 0.8),
			"fov": 67.0,
			"move": 7.5,
			"hold": 1.6,
		},
		{
			# Low tracking angle along the right half of the lanes.
			"position": Vector3(4.0, 1.9, -4.0),
			"target": Vector3(0.4, 0.9, 4.7),
			"fov": 57.0,
			"move": 6.5,
			"hold": 1.4,
		},
		{
			# Reverse view from behind the pin area, looking back down the lanes.
			"position": Vector3(1.2, 2.9, 10.1),
			"target": Vector3(-0.2, 1.0, 3.2),
			"fov": 60.0,
			"move": 6.0,
			"hold": 1.5,
		},
		{
			# Diagonal side view that exposes the left lanes, gutters and separators.
			"position": Vector3(-4.7, 2.5, 0.0),
			"target": Vector3(-1.2, 1.1, -4.0),
			"fov": 59.0,
			"move": 6.2,
			"hold": 1.5,
		},
		{
			# Ball-return area, with the lounge visible deeper in the room.
			"position": Vector3(2.8, 2.3, -10.5),
			"target": Vector3(2.2, 1.05, -13.4),
			"fov": 55.0,
			"move": 6.8,
			"hold": 1.5,
		},
		{
			# Lounge fly-by from inside the room, not from behind the front wall.
			"position": Vector3(0.2, 3.0, -14.0),
			"target": Vector3(-0.2, 1.2, -17.4),
			"fov": 61.0,
			"move": 7.0,
			"hold": 1.8,
		},
	]

func _start_menu_camera_tour() -> void:
	if _game_camera == null:
		return
	if _menu_camera_tour_tween != null and _menu_camera_tour_tween.is_running():
		return

	var shots := _get_menu_camera_shots()
	if shots.is_empty():
		return

	var first_shot: Dictionary = shots[0]
	_game_camera.global_position = first_shot["position"]
	_game_camera.fov = float(first_shot["fov"])
	_menu_camera_look_target = first_shot["target"]
	_game_camera.look_at(_menu_camera_look_target, Vector3.UP)
	_menu_camera_tour_active = true

	_menu_camera_tour_tween = create_tween()
	_menu_camera_tour_tween.set_loops()
	_menu_camera_tour_tween.tween_interval(float(first_shot["hold"]))

	for shot_index in range(1, shots.size()):
		var shot: Dictionary = shots[shot_index]
		_append_menu_camera_transition(shot)
		_menu_camera_tour_tween.tween_interval(float(shot["hold"]))

	# Return smoothly to the opening wide shot; the loop's first interval holds it.
	_append_menu_camera_transition(first_shot)


func _append_menu_camera_transition(shot: Dictionary) -> void:
	var duration := float(shot["move"])
	var transition := _menu_camera_tour_tween.tween_property(
		_game_camera,
		"global_position",
		shot["position"],
		duration
	)
	transition.set_trans(Tween.TRANS_SINE)
	transition.set_ease(Tween.EASE_IN_OUT)

	var target_transition := _menu_camera_tour_tween.parallel().tween_property(
		self,
		"_menu_camera_look_target",
		shot["target"],
		duration
	)
	target_transition.set_trans(Tween.TRANS_SINE)
	target_transition.set_ease(Tween.EASE_IN_OUT)

	var fov_transition := _menu_camera_tour_tween.parallel().tween_property(
		_game_camera,
		"fov",
		float(shot["fov"]),
		duration
	)
	fov_transition.set_trans(Tween.TRANS_SINE)
	fov_transition.set_ease(Tween.EASE_IN_OUT)


func _stop_menu_camera_tour() -> void:
	_menu_camera_tour_active = false
	if _menu_camera_tour_tween != null:
		_menu_camera_tour_tween.kill()
		_menu_camera_tour_tween = null


func _clear_main_menu() -> void:
	if _main_menu_layer != null and is_instance_valid(_main_menu_layer):
		_main_menu_layer.visible = false
		_main_menu_layer.queue_free()
		_main_menu_layer = null


func _show_main_menu() -> void:
	_clear_main_menu()
	if _in_game_menu_button != null and is_instance_valid(_in_game_menu_button):
		_in_game_menu_button.visible = false
	_setup_background.visible = false
	_setup_center.visible = false

	_main_menu_layer = Control.new()
	_main_menu_layer.name = "MainMenuScreen"
	_main_menu_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_main_menu_layer)

	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.018, 0.016, 0.34)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_main_menu_layer.add_child(shade)

	var logo_area := CenterContainer.new()
	logo_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	logo_area.anchor_top = 0.015
	logo_area.anchor_bottom = 0.37
	_main_menu_layer.add_child(logo_area)

	var logo_stack := VBoxContainer.new()
	logo_stack.alignment = BoxContainer.ALIGNMENT_CENTER
	logo_stack.add_theme_constant_override("separation", 0)
	logo_area.add_child(logo_stack)

	var logo_mark := Label.new()
	logo_mark.text = "🎳"
	logo_mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo_mark.add_theme_font_size_override("font_size", 48)
	logo_stack.add_child(logo_mark)

	var logo_title := Label.new()
	logo_title.text = "Bowling"
	logo_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo_title.add_theme_font_size_override("font_size", 58)
	logo_title.add_theme_color_override("font_color", Color("#f4e7d2"))
	logo_title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	logo_title.add_theme_constant_override("shadow_offset_x", 2)
	logo_title.add_theme_constant_override("shadow_offset_y", 3)
	logo_stack.add_child(logo_title)

	var logo_subtitle := Label.new()
	logo_subtitle.text = "G  A  M  E"
	logo_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo_subtitle.add_theme_font_size_override("font_size", 19)
	logo_subtitle.add_theme_color_override("font_color", Color("#f2e4c9"))
	logo_stack.add_child(logo_subtitle)

	var buttons_area := CenterContainer.new()
	buttons_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	buttons_area.anchor_top = 0.38
	buttons_area.anchor_bottom = 0.94
	_main_menu_layer.add_child(buttons_area)

	var buttons := VBoxContainer.new()
	var menu_width := clampf(get_viewport_rect().size.x * 0.34, 365.0, 620.0)
	buttons.custom_minimum_size = Vector2(menu_width, 0)
	buttons.add_theme_constant_override("separation", 9)
	buttons_area.add_child(buttons)

	var start_button := _make_main_menu_button("▶    Zacznij grę", true)
	start_button.pressed.connect(_open_player_setup)
	buttons.add_child(start_button)

	var settings_button := _make_main_menu_button("⚙    Ustawienia", false)
	settings_button.pressed.connect(_open_settings_from_menu)
	buttons.add_child(settings_button)

	var info_button := _make_main_menu_button("ⓘ    Informacje", false)
	info_button.pressed.connect(_show_info_screen)
	buttons.add_child(info_button)

	var quit_button := _make_main_menu_button("⏻    Wyjście", false)
	quit_button.pressed.connect(_quit_game)
	buttons.add_child(quit_button)

	start_button.grab_focus.call_deferred()


func _quit_game() -> void:
	get_tree().quit()


func _open_player_setup() -> void:
	_clear_main_menu()
	_setup_background.visible = true
	_setup_center.visible = true
	_show_player_count()


func _on_game_session_started() -> void:
	_setup_background.visible = false
	_setup_center.visible = false
	visible = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_create_in_game_menu_button()


func _create_in_game_menu_button() -> void:
	if _in_game_menu_button != null and is_instance_valid(_in_game_menu_button):
		_in_game_menu_button.visible = true
		return

	_in_game_menu_button = Button.new()
	_in_game_menu_button.name = "InGameMenuButton"
	_in_game_menu_button.text = "☰"
	_in_game_menu_button.custom_minimum_size = Vector2(44, 44)
	_in_game_menu_button.position = Vector2(18, 18)
	_in_game_menu_button.z_index = 1000
	_in_game_menu_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_in_game_menu_button.focus_mode = Control.FOCUS_NONE
	_in_game_menu_button.add_theme_font_size_override("font_size", 25)
	_in_game_menu_button.add_theme_color_override("font_color", COLOR_PANEL)
	_in_game_menu_button.add_theme_color_override("font_hover_color", Color("#fff7e9"))
	_in_game_menu_button.add_theme_stylebox_override(
		"normal",
		_main_menu_button_style(Color(0.055, 0.047, 0.043, 0.82), Color("#8d745f"), false)
	)
	_in_game_menu_button.add_theme_stylebox_override(
		"hover",
		_main_menu_button_style(Color("#77242e"), Color("#d0a06f"), true)
	)
	_in_game_menu_button.add_theme_stylebox_override(
		"pressed",
		_main_menu_button_style(Color("#541922"), Color("#d0a06f"), true)
	)
	_in_game_menu_button.pressed.connect(_toggle_in_game_menu)
	add_child(_in_game_menu_button)


func _pause_game_for_overlay() -> void:
	if not _game_overlay_active:
		_tree_was_paused_before_overlay = get_tree().paused
		_game_overlay_active = true
	get_tree().paused = true


func _resume_game_from_overlay() -> void:
	get_tree().paused = _tree_was_paused_before_overlay
	_game_overlay_active = false
	_in_game_menu_open = false
	if _in_game_menu_button != null and is_instance_valid(_in_game_menu_button):
		_in_game_menu_button.visible = GameSessionData.is_started


func _toggle_in_game_menu() -> void:
	if not GameSessionData.is_started or _confirmation_dialog_open or _settings_return_to_game:
		return

	if _in_game_menu_open:
		_clear_main_menu()
		_resume_game_from_overlay()
	else:
		_pause_game_for_overlay()
		_show_in_game_menu()


func _show_in_game_menu() -> void:
	if not GameSessionData.is_started:
		return

	_pause_game_for_overlay()
	_in_game_menu_open = true
	if _in_game_menu_button != null and is_instance_valid(_in_game_menu_button):
		_in_game_menu_button.visible = true

	_clear_main_menu()
	_main_menu_layer = Control.new()
	_main_menu_layer.name = "InGamePauseMenu"
	_main_menu_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_main_menu_layer)

	var shade := ColorRect.new()
	shade.color = Color(0.018, 0.012, 0.010, 0.60)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_main_menu_layer.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_theme_constant_override("margin_left", 24)
	center.add_theme_constant_override("margin_right", 24)
	center.add_theme_constant_override("margin_top", 20)
	center.add_theme_constant_override("margin_bottom", 20)
	_main_menu_layer.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(450, 285)
	panel.add_theme_stylebox_override(
		"panel",
		_panel_style(Color(0.075, 0.060, 0.052, 0.98), Color("#b58c63"), 16)
	)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 13)
	margin.add_child(content)

	var title := _make_label("Menu gry", 29, COLOR_PANEL)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	var subtitle := _make_label("Gra jest wstrzymana.", 13, Color("#dbcab3"))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(subtitle)

	var settings_button := _make_main_menu_button("⚙    Ustawienia", true)
	settings_button.custom_minimum_size = Vector2(340, 52)
	settings_button.pressed.connect(_open_settings_from_game)
	content.add_child(settings_button)

	var exit_button := _make_main_menu_button("↩    Wyjście do menu", false)
	exit_button.custom_minimum_size = Vector2(340, 52)
	exit_button.pressed.connect(_show_exit_confirmation)
	content.add_child(exit_button)

	var hint := _make_label("Kliknij ponownie ☰, aby wrócić do gry.", 11, Color("#bda68f"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(hint)

	# Keep the hamburger above the full-screen dimmer so it remains clickable
	# and can close the pause menu to resume gameplay.
	if _in_game_menu_button != null and is_instance_valid(_in_game_menu_button):
		_in_game_menu_button.visible = true
		_in_game_menu_button.move_to_front()

	settings_button.grab_focus.call_deferred()


func _show_exit_confirmation() -> void:
	if not GameSessionData.is_started or _confirmation_dialog_open:
		return

	if _settings_return_to_game:
		_settings_return_to_game = false

	_pause_game_for_overlay()
	_confirmation_dialog_open = true
	_in_game_menu_open = false
	if _in_game_menu_button != null and is_instance_valid(_in_game_menu_button):
		_in_game_menu_button.visible = false
	_clear_main_menu()

	_main_menu_layer = Control.new()
	_main_menu_layer.name = "ReturnToMenuConfirmation"
	_main_menu_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_main_menu_layer)

	var shade := ColorRect.new()
	shade.color = Color(0.018, 0.012, 0.010, 0.64)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_main_menu_layer.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_theme_constant_override("margin_left", 24)
	center.add_theme_constant_override("margin_right", 24)
	center.add_theme_constant_override("margin_top", 20)
	center.add_theme_constant_override("margin_bottom", 20)
	_main_menu_layer.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 265)
	panel.add_theme_stylebox_override(
		"panel",
		_panel_style(Color(0.075, 0.060, 0.052, 0.98), Color("#b58c63"), 16)
	)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 16)
	margin.add_child(content)

	var title := _make_label("Wrócić do menu?", 28, COLOR_PANEL)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	var message := _make_label(
		"Bieżąca rozgrywka zostanie zakończona. Niezapisany wynik tej sesji przepadnie.",
		14,
		Color("#dbcab3")
	)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(message)

	var hint := _make_label("Ta czynność zakończy bieżącą rozgrywkę.", 12, Color("#e3bd8f"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(hint)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	content.add_child(buttons)

	var confirm_button := _make_main_menu_button("Tak, wróć do menu", true)
	confirm_button.custom_minimum_size = Vector2(220, 48)
	confirm_button.add_theme_font_size_override("font_size", 14)
	confirm_button.pressed.connect(_confirm_return_to_main_menu)
	buttons.add_child(confirm_button)

	var cancel_button := _make_main_menu_button("Nie, wróć", false)
	cancel_button.custom_minimum_size = Vector2(190, 48)
	cancel_button.add_theme_font_size_override("font_size", 14)
	cancel_button.pressed.connect(_cancel_return_to_game)
	buttons.add_child(cancel_button)

	cancel_button.grab_focus.call_deferred()


func _confirm_return_to_main_menu() -> void:
	if not _confirmation_dialog_open:
		return

	_confirmation_dialog_open = false
	if _bowling_controller != null and _bowling_controller.has_method("disconnect_from_phone"):
		_bowling_controller.call("disconnect_from_phone")

	GameSessionData.reset()
	AudioManager.stop_music()
	get_tree().paused = false
	_game_overlay_active = false
	_in_game_menu_open = false
	_settings_return_to_game = false
	if _in_game_menu_button != null and is_instance_valid(_in_game_menu_button):
		_in_game_menu_button.visible = false

	# Reloading the game scene resets the scorekeeper and physics to a clean menu state.
	get_tree().reload_current_scene()


func _cancel_return_to_game() -> void:
	if not _confirmation_dialog_open:
		return

	_confirmation_dialog_open = false
	_clear_main_menu()
	_show_in_game_menu()


func _open_settings_from_menu() -> void:
	_settings_return_to_game = false
	_show_settings_screen()


func _open_settings_from_game() -> void:
	if _settings_return_to_game or not GameSessionData.is_started:
		return

	_settings_return_to_game = true
	_in_game_menu_open = false
	if _in_game_menu_button != null and is_instance_valid(_in_game_menu_button):
		_in_game_menu_button.visible = false
	_pause_game_for_overlay()
	_show_settings_screen()


func _close_settings_screen() -> void:
	_clear_main_menu()
	if _settings_return_to_game:
		_settings_return_to_game = false
		_show_in_game_menu()
	else:
		_show_main_menu()


func _show_settings_screen(selected_tab_name: String = "") -> void:
	_clear_main_menu()

	_main_menu_layer = Control.new()
	_main_menu_layer.name = "SettingsScreen"
	_main_menu_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_main_menu_layer)

	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.018, 0.016, 0.48)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_main_menu_layer.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_theme_constant_override("margin_left", 24)
	center.add_theme_constant_override("margin_right", 24)
	center.add_theme_constant_override("margin_top", 20)
	center.add_theme_constant_override("margin_bottom", 20)
	_main_menu_layer.add_child(center)

	var panel := PanelContainer.new()
	var viewport_size := get_viewport_rect().size
	panel.custom_minimum_size = Vector2(
		minf(viewport_size.x * 0.84, 920.0),
		minf(viewport_size.y * 0.88, 760.0)
	)
	panel.add_theme_stylebox_override(
		"panel",
		_panel_style(Color(0.075, 0.060, 0.052, 0.97), Color("#9a7557"), 15)
	)
	center.add_child(panel)

	var outer_margin := MarginContainer.new()
	outer_margin.add_theme_constant_override("margin_left", 28)
	outer_margin.add_theme_constant_override("margin_right", 28)
	outer_margin.add_theme_constant_override("margin_top", 22)
	outer_margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(outer_margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	outer_margin.add_child(layout)

	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_child(header)

	var heading_column := VBoxContainer.new()
	heading_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading_column)

	var title := _make_label("Ustawienia", 31, COLOR_PANEL)
	heading_column.add_child(title)
	var subtitle := _make_label("Dopasuj dźwięk, kalibrację, grafikę i połączenia telefonów.", 14, Color("#dbcab3"))
	heading_column.add_child(subtitle)

	var tabs := TabContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(tabs)

	var audio_page := Control.new()
	audio_page.name = "Dźwięk"
	tabs.add_child(audio_page)
	_build_audio_settings_page(audio_page)

	var calibration_page := Control.new()
	calibration_page.name = "Kalibracja"
	tabs.add_child(calibration_page)
	_build_calibration_settings_page(calibration_page)

	var graphics_page := Control.new()
	graphics_page.name = "Grafika"
	tabs.add_child(graphics_page)
	_build_graphics_settings_page(graphics_page)

	if _settings_return_to_game and GameSessionData.is_started:
		var phones_page := Control.new()
		phones_page.name = "Telefony"
		tabs.add_child(phones_page)
		_build_phone_settings_page(phones_page)

	match selected_tab_name:
		"Kalibracja":
			tabs.current_tab = 1
		"Grafika":
			tabs.current_tab = 2
		"Telefony":
			tabs.current_tab = 3

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	layout.add_child(footer)

	var reset_button := _make_main_menu_button("Przywróć domyślne", false)
	reset_button.custom_minimum_size = Vector2(220, 48)
	reset_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset_button.add_theme_font_size_override("font_size", 15)
	reset_button.pressed.connect(func() -> void:
		AudioManager.reset_user_settings()
		_apply_controller_settings()
		_show_settings_screen()
	)
	footer.add_child(reset_button)

	var footer_spacer := Control.new()
	footer_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(footer_spacer)

	var back_label := "←    Wróć do menu pauzy" if _settings_return_to_game else "←    Wróć do menu"
	var back_button := _make_main_menu_button(back_label, true)
	back_button.custom_minimum_size = Vector2(240, 48)
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	back_button.add_theme_font_size_override("font_size", 15)
	back_button.pressed.connect(_close_settings_screen)
	footer.add_child(back_button)


func _make_settings_page_content(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	parent.add_child(scroll)

	var sections := VBoxContainer.new()
	sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sections.add_theme_constant_override("separation", 12)
	scroll.add_child(sections)
	return sections


func _build_audio_settings_page(parent: Control) -> void:
	var sections := _make_settings_page_content(parent)
	var audio_section := _make_settings_section(
		sections,
		"DŹWIĘK",
		"Muzyka w tle jest regulowana niezależnie od efektów fizyki i dźwięków rozgrywki."
	)
	_add_settings_slider(
		audio_section,
		"Muzyka w tle",
		"Jazz gra ciszej od efektów, niezależnie od ustawienia tego suwaka.",
		AudioManager.music_volume * 100.0,
		0.0,
		100.0,
		1.0,
		func(value: float) -> void:
			AudioManager.set_music_volume(value / 100.0)
	)
	_add_settings_slider(
		audio_section,
		"Efekty dźwiękowe",
		"Obejmuje toczenie kuli, zderzenia kręgli oraz sygnały STRIKE i SPARE.",
		AudioManager.effects_volume * 100.0,
		0.0,
		100.0,
		1.0,
		func(value: float) -> void:
			AudioManager.set_effects_volume(value / 100.0)
	)


func _build_calibration_settings_page(parent: Control) -> void:
	var sections := _make_settings_page_content(parent)
	var controller_section := _make_settings_section(
		sections,
		"KALIBRACJA STEROWANIA",
		"Regulacja wykrywania zamachu i przechyłu telefonu. Zmiany działają od razu i są zapisywane."
	)
	_add_settings_slider(
		controller_section,
		"Czułość zamachu",
		"Mniejsza wartość oznacza, że łatwiej wykryć ruch telefonu jako zamach.",
		AudioManager.controller_swing_threshold,
		20.0,
		100.0,
		1.0,
		func(value: float) -> void:
			AudioManager.set_controller_swing_threshold(value)
			_apply_controller_settings()
	)
	_add_settings_slider(
		controller_section,
		"Minimalna siła rzutu",
		"Określa minimalną siłę rzutu po wykryciu zaakceptowanego zamachu.",
		AudioManager.controller_minimum_throw_strength * 100.0,
		10.0,
		60.0,
		1.0,
		func(value: float) -> void:
			AudioManager.set_controller_minimum_throw_strength(value / 100.0)
			_apply_controller_settings()
	)
	_add_settings_slider(
		controller_section,
		"Czułość rotacji (hook)",
		"Wyższa wartość mocniej przekłada przechylenie telefonu na rotację kuli.",
		AudioManager.controller_tilt_adjustment_strength * 100.0,
		0.0,
		150.0,
		1.0,
		func(value: float) -> void:
			AudioManager.set_controller_tilt_adjustment_strength(value / 100.0)
			_apply_controller_settings()
	)
	_add_settings_slider(
		controller_section,
		"Martwa strefa przechyłu",
		"Mała strefa neutralna ogranicza przypadkową rotację przy prawie prostym telefonie.",
		AudioManager.controller_tilt_dead_zone_degrees,
		0.0,
		15.0,
		0.5,
		_on_dead_zone_slider_changed,
		"°"
	)


func _build_graphics_settings_page(parent: Control) -> void:
	var sections := _make_settings_page_content(parent)
	var preset_section := _make_settings_section(
		sections,
		"PRESET GRAFICZNY",
		"Wybierz gotowy profil. Profil Własny odblokowuje szczegółowe opcje poniżej."
	)
	var preset_row := _make_settings_option_row(
		preset_section,
		"Jakość grafiki",
		"Niski oszczędza zasoby, Ultra włącza najbardziej wymagające efekty."
	)
	var preset_option := OptionButton.new()
	preset_option.custom_minimum_size = Vector2(220, 38)
	preset_option.add_item("Low", AudioManager.GRAPHICS_LOW)
	preset_option.add_item("Medium", AudioManager.GRAPHICS_MEDIUM)
	preset_option.add_item("High", AudioManager.GRAPHICS_HIGH)
	preset_option.add_item("Ultra", AudioManager.GRAPHICS_ULTRA)
	preset_option.add_item("Własny", AudioManager.GRAPHICS_CUSTOM)
	for index in range(preset_option.item_count):
		if preset_option.get_item_id(index) == AudioManager.graphics_preset:
			preset_option.select(index)
	preset_row.add_child(preset_option)
	preset_option.add_theme_font_size_override("font_size", 13)
	preset_option.item_selected.connect(func(index: int) -> void:
		AudioManager.set_graphics_preset(preset_option.get_item_id(index))
		_show_settings_screen("Grafika")
	)

	var renderer_method := RenderingServer.get_current_rendering_method()
	var renderer_label := _make_label(
		"Aktywny renderer: %s" % renderer_method,
		12,
		Color("#c4ad96")
	)
	preset_section.add_child(renderer_label)

	var custom_section := _make_settings_section(
		sections,
		"KONFIGURACJA WŁASNA",
		"Zmiany są stosowane natychmiast i zapisywane na tym komputerze."
	)
	var custom_card := custom_section.get_parent().get_parent() as PanelContainer
	custom_card.visible = AudioManager.graphics_preset == AudioManager.GRAPHICS_CUSTOM

	_add_antialiasing_option(custom_section)
	_add_anisotropic_option(custom_section)
	_add_settings_slider(
		custom_section,
		"Skalowanie rozdzielczości 3D",
		"100% oznacza pełną rozdzielczość. Niższa wartość poprawia płynność kosztem ostrości.",
		AudioManager.graphics_render_scale * 100.0,
		60.0,
		100.0,
		5.0,
		_on_graphics_render_scale_changed,
		"%"
	)
	_add_settings_slider(
		custom_section,
		"Intensywność SSAO",
		"Wzmacnia cienie kontaktowe i przyciemnienie szczelin oraz narożników.",
		AudioManager.graphics_ssao_intensity,
		0.0,
		1.5,
		0.05,
		_on_graphics_ssao_intensity_changed,
		""
	)
	_add_graphics_toggle(
		custom_section,
		"SSAO – cienie kontaktowe",
		"Lepsza głębia w narożnikach, przy meblach i przy elementach torów.",
		AudioManager.graphics_ssao_enabled,
		_on_graphics_ssao_toggled
	)
	var supports_forward_plus := renderer_method == "forward_plus"
	_add_graphics_toggle(
		custom_section,
		"SSR – odbicia ekranowe",
		"Odbicia na wypolerowanych torach i kulach. Wymaga renderera Forward+.",
		AudioManager.graphics_ssr_enabled,
		_on_graphics_ssr_toggled,
		not supports_forward_plus
	)
	_add_graphics_toggle(
		custom_section,
		"Glow – poświata świateł",
		"Delikatna poświata lamp i podświetlonych elementów.",
		AudioManager.graphics_glow_enabled,
		_on_graphics_glow_toggled
	)
	_add_graphics_toggle(
		custom_section,
		"Volumetric Fog – mgła wolumetryczna",
		"Subtelne smugi światła. Efekt jest wymagający i dostępny w Forward+.",
		AudioManager.graphics_volumetric_fog_enabled,
		_on_graphics_fog_toggled,
		not supports_forward_plus
	)

	var ssr_row := _make_settings_option_row(
		custom_section,
		"Jakość odbić SSR",
		"Więcej kroków poprawia zasięg i dokładność odbić, ale obciąża GPU."
	)
	var ssr_option := OptionButton.new()
	ssr_option.custom_minimum_size = Vector2(220, 38)
	for steps in [32, 48, 64, 96, 128]:
		ssr_option.add_item("%d kroków" % steps, steps)
	for index in range(ssr_option.item_count):
		if ssr_option.get_item_id(index) == AudioManager.graphics_ssr_max_steps:
			ssr_option.select(index)
	ssr_row.add_child(ssr_option)
	ssr_option.add_theme_font_size_override("font_size", 13)
	ssr_option.disabled = not supports_forward_plus
	ssr_option.item_selected.connect(func(index: int) -> void:
		AudioManager.set_graphics_ssr_max_steps(ssr_option.get_item_id(index))
	)


func _add_graphics_toggle(
	parent: VBoxContainer,
	title_text: String,
	description_text: String,
	initial_value: bool,
	on_changed: Callable,
	disabled: bool = false
) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	parent.add_child(row)

	var labels := VBoxContainer.new()
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	labels.add_child(_make_label(title_text, 14, COLOR_PANEL))
	var hint := _make_label(description_text, 11, Color("#c4ad96"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	labels.add_child(hint)
	row.add_child(labels)

	var toggle := CheckButton.new()
	toggle.button_pressed = initial_value
	toggle.disabled = disabled
	row.add_child(toggle)
	toggle.toggled.connect(func(value: bool) -> void:
		on_changed.call(value)
	)


func _build_phone_settings_page(parent: Control) -> void:
	var page_layout := VBoxContainer.new()
	page_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page_layout.add_theme_constant_override("separation", 10)
	parent.add_child(page_layout)

	var intro := _make_label(
		"Połączenia z telefonami",
		18,
		Color("#e3bd8f")
	)
	page_layout.add_child(intro)

	var description := _make_label(
		"Stan kontrolera aktualnego gracza, adresy IP oraz ponowne łączenie. W każdej chwili widoczne są cztery sloty.",
		12,
		Color("#c4ad96")
	)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page_layout.add_child(description)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	page_layout.add_child(scroll)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)

	_phone_cards_grid = GridContainer.new()
	_phone_cards_grid.columns = 2
	_phone_cards_grid.add_theme_constant_override("h_separation", 12)
	_phone_cards_grid.add_theme_constant_override("v_separation", 12)
	_phone_cards_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(_phone_cards_grid)

	var note := _make_label(
		"W danej chwili gra komunikuje się z telefonem gracza, który wykonuje aktualną turę. Pozostałe telefony zostaną sprawdzone, gdy nadejdzie ich kolej.",
		11,
		Color("#c4ad96")
	)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(note)

	_refresh_phone_cards()


func _refresh_phone_cards() -> void:
	if _phone_cards_grid == null or not is_instance_valid(_phone_cards_grid):
		return

	for child in _phone_cards_grid.get_children():
		child.queue_free()

	for slot_index in range(GameSessionData.MAX_PLAYERS):
		var player: PlayerData = null
		if slot_index < GameSessionData.players.size():
			player = GameSessionData.players[slot_index]

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(330, 174)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override(
			"panel",
			_panel_style(Color(0.105, 0.083, 0.070, 0.98), Color("#705746"), 10)
		)
		_phone_cards_grid.add_child(card)

		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 14)
		margin.add_theme_constant_override("margin_right", 14)
		margin.add_theme_constant_override("margin_top", 12)
		margin.add_theme_constant_override("margin_bottom", 12)
		card.add_child(margin)

		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 7)
		margin.add_child(content)

		var header := HBoxContainer.new()
		header.add_theme_constant_override("separation", 8)
		content.add_child(header)

		var slot_title := _make_label("GRACZ %d" % (slot_index + 1), 12, Color("#c4ad96"))
		slot_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(slot_title)

		var status_text := "Brak gracza"
		var status_color := Color("#a99a8c")
		if player != null:
			if not GameSessionData.is_started:
				status_text = "Skonfigurowany"
				status_color = Color("#d0b48d")
			elif slot_index != GameSessionData.current_player_index:
				status_text = "Oczekuje na turę"
				status_color = Color("#bda68f")
			else:
				var state := StringName(_bowling_controller.get("connection_state")) if _bowling_controller != null else &"disconnected"
				match state:
					&"connected":
						status_text = "Połączony"
						status_color = Color("#8fc49a")
					&"connecting":
						status_text = "Łączenie..."
						status_color = Color("#e0bd7d")
					_:
						status_text = "Rozłączony"
						status_color = Color("#e08c82")

		var status := _make_label(status_text, 11, status_color)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		header.add_child(status)

		if player == null:
			var empty_title := _make_label("Wolny slot", 19, Color("#9b897b"))
			content.add_child(empty_title)
			var empty_hint := _make_label("Nie dodano gracza ani telefonu.", 11, Color("#8f7b6c"))
			empty_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			content.add_child(empty_hint)
			var empty_spacer := Control.new()
			empty_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
			content.add_child(empty_spacer)
			continue

		var player_name := _make_label(player.display_name, 20, COLOR_PANEL)
		player_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		content.add_child(player_name)

		var ip_label := _make_label("IP: %s" % player.controller_ip, 12, Color("#c4ad96"))
		content.add_child(ip_label)

		var active_hint := _make_label(
			"AKTUALNA TURA" if slot_index == GameSessionData.current_player_index and GameSessionData.is_started else " ",
			10,
			Color("#e3bd8f")
		)
		content.add_child(active_hint)

		var actions := HBoxContainer.new()
		actions.add_theme_constant_override("separation", 8)
		content.add_child(actions)

		var edit_button := _make_main_menu_button("Zmień IP", false)
		edit_button.custom_minimum_size = Vector2(130, 38)
		edit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit_button.add_theme_font_size_override("font_size", 12)
		edit_button.pressed.connect(_open_player_ip_editor.bind(slot_index))
		actions.add_child(edit_button)

		var is_active_player := GameSessionData.is_started and slot_index == GameSessionData.current_player_index
		var retry_button := _make_main_menu_button(
			"Połącz ponownie" if is_active_player else "Połącz w turze",
			is_active_player
		)
		retry_button.custom_minimum_size = Vector2(150, 38)
		retry_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		retry_button.add_theme_font_size_override("font_size", 12)
		retry_button.disabled = not is_active_player
		if is_active_player:
			retry_button.pressed.connect(_reconnect_player.bind(slot_index))
		actions.add_child(retry_button)


func _reconnect_player(player_index: int) -> void:
	if not GameSessionData.is_started or player_index != GameSessionData.current_player_index:
		return
	if player_index < 0 or player_index >= GameSessionData.players.size():
		return
	var player: PlayerData = GameSessionData.players[player_index]
	if _bowling_controller != null:
		_bowling_controller.call("connect_to_player", player.controller_ip)
	_refresh_phone_cards()


func _open_player_ip_editor(player_index: int) -> void:
	if player_index < 0 or player_index >= GameSessionData.players.size():
		return
	_close_player_ip_editor()

	var player: PlayerData = GameSessionData.players[player_index]
	_ip_edit_overlay = Control.new()
	_ip_edit_overlay.name = "PlayerIpEditor"
	_ip_edit_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ip_edit_overlay.z_index = 200
	add_child(_ip_edit_overlay)

	var shade := ColorRect.new()
	shade.color = Color(0.018, 0.012, 0.010, 0.76)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_ip_edit_overlay.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ip_edit_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(470, 250)
	panel.add_theme_stylebox_override(
		"panel",
		_panel_style(Color(0.075, 0.060, 0.052, 0.99), Color("#b58c63"), 14)
	)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)

	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 10)
	margin.add_child(content)

	var title := _make_label("Adres IP: %s" % player.display_name, 20, COLOR_PANEL)
	content.add_child(title)
	var hint := _make_label("Wpisz nowy adres telefonu w tej samej sieci Wi-Fi.", 12, Color("#c4ad96"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(hint)

	var ip_field := LineEdit.new()
	ip_field.text = player.controller_ip
	ip_field.placeholder_text = "np. 192.168.1.105"
	ip_field.custom_minimum_size.y = 42
	ip_field.add_theme_font_size_override("font_size", 16)
	content.add_child(ip_field)

	var error_label := _make_label("", 11, Color("#e08c82"))
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(error_label)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	content.add_child(actions)

	var cancel_button := _make_main_menu_button("Anuluj", false)
	cancel_button.custom_minimum_size = Vector2(120, 42)
	cancel_button.pressed.connect(_close_player_ip_editor)
	actions.add_child(cancel_button)

	var save_button := _make_main_menu_button("Zapisz i połącz", true)
	save_button.custom_minimum_size = Vector2(170, 42)
	actions.add_child(save_button)

	save_button.pressed.connect(func() -> void:
		var new_ip := ip_field.text.strip_edges()
		if not GameSessionData.is_valid_ipv4(new_ip):
			error_label.text = "Nieprawidłowy adres IPv4."
			return
		for other_index in range(GameSessionData.players.size()):
			if other_index != player_index and GameSessionData.players[other_index].controller_ip == new_ip:
				error_label.text = "Ten adres IP jest już przypisany innemu graczowi."
				return
		player.controller_ip = new_ip
		_close_player_ip_editor()
		if GameSessionData.is_started and player_index == GameSessionData.current_player_index and _bowling_controller != null:
			_bowling_controller.call("connect_to_player", new_ip)
		_refresh_phone_cards()
	)
	ip_field.grab_focus.call_deferred()
	ip_field.caret_column = ip_field.text.length()


func _close_player_ip_editor() -> void:
	if _ip_edit_overlay != null and is_instance_valid(_ip_edit_overlay):
		_ip_edit_overlay.queue_free()
	_ip_edit_overlay = null


func _on_controller_connected() -> void:
	if _connection_notice != null and is_instance_valid(_connection_notice):
		_connection_notice.queue_free()
	_connection_notice = null
	_refresh_phone_cards()


func _on_controller_disconnected() -> void:
	_refresh_phone_cards()
	if GameSessionData.is_started:
		_show_connection_notice()


func _on_controller_connection_state_changed(_state: StringName) -> void:
	_refresh_phone_cards()


func _show_connection_notice() -> void:
	if _connection_notice != null and is_instance_valid(_connection_notice):
		_connection_notice.queue_free()

	_connection_notice = PanelContainer.new()
	_connection_notice.name = "PhoneConnectionNotice"
	_connection_notice.anchor_left = 0.5
	_connection_notice.anchor_right = 0.5
	_connection_notice.offset_left = -260
	_connection_notice.offset_right = 260
	_connection_notice.offset_top = 18
	_connection_notice.offset_bottom = 82
	_connection_notice.z_index = 900
	_connection_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_connection_notice.add_theme_stylebox_override(
		"panel",
		_panel_style(Color(0.20, 0.075, 0.055, 0.96), Color("#c77d62"), 10)
	)
	add_child(_connection_notice)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_connection_notice.add_child(margin)

	var current_player: PlayerData = GameSessionData.get_current_player()
	var player_name := current_player.display_name if current_player != null else "aktualnego gracza"
	var message := _make_label(
		"Telefon gracza %s nie odpowiada. Gra czeka na ponowne połączenie; jeśli kula jest już w ruchu, dokończy rzut." % player_name,
		12,
		Color("#f5dfc4")
	)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	margin.add_child(message)


func _make_settings_section(parent: VBoxContainer, title_text: String, description_text: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override(
		"panel",
		_panel_style(Color(0.105, 0.083, 0.070, 0.98), Color("#705746"), 10)
	)
	parent.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	card.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	margin.add_child(content)

	var title := _make_label(title_text, 16, Color("#e3bd8f"))
	content.add_child(title)
	var description := _make_label(description_text, 12, Color("#c4ad96"))
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(description)
	return content


func _add_antialiasing_option(parent: VBoxContainer) -> void:
	var row := _make_settings_option_row(parent, "Wygładzanie krawędzi", "Wybierz metodę wygładzania obrazu 3D.")
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(235, 38)
	option.add_item("FSR2 / TAA – domyślne", AudioManager.AA_FSR2)
	option.add_item("Wyłączone", AudioManager.AA_DISABLED)
	option.add_item("FXAA", AudioManager.AA_FXAA)
	option.add_item("SMAA", AudioManager.AA_SMAA)
	option.add_item("MSAA 2×", AudioManager.AA_MSAA_2X)
	option.add_item("MSAA 4×", AudioManager.AA_MSAA_4X)
	option.add_item("MSAA 8×", AudioManager.AA_MSAA_8X)
	option.add_item("TAA", AudioManager.AA_TAA)
	for index in range(option.item_count):
		if option.get_item_id(index) == AudioManager.antialiasing_mode:
			option.select(index)
	row.add_child(option)
	option.item_selected.connect(func(index: int) -> void:
		AudioManager.set_antialiasing_mode(option.get_item_id(index))
	)
	option.add_theme_font_size_override("font_size", 13)


func _add_anisotropic_option(parent: VBoxContainer) -> void:
	var row := _make_settings_option_row(parent, "Filtrowanie tekstur", "Wyższe ustawienie wyostrza tekstury oglądane pod kątem.")
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(235, 38)
	option.add_item("Wyłączone", 0)
	option.add_item("2×", 1)
	option.add_item("4×", 2)
	option.add_item("8×", 3)
	option.add_item("16×", 4)
	for index in range(option.item_count):
		if option.get_item_id(index) == AudioManager.anisotropic_filtering:
			option.select(index)
	row.add_child(option)
	option.item_selected.connect(func(index: int) -> void:
		AudioManager.set_anisotropic_filtering(option.get_item_id(index))
	)
	option.add_theme_font_size_override("font_size", 13)


func _make_settings_option_row(parent: VBoxContainer, title_text: String, description_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	parent.add_child(row)

	var labels := VBoxContainer.new()
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	labels.add_child(_make_label(title_text, 14, COLOR_PANEL))
	var hint := _make_label(description_text, 11, Color("#c4ad96"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	labels.add_child(hint)
	row.add_child(labels)
	return row


func _add_settings_slider(
	parent: VBoxContainer,
	title_text: String,
	description_text: String,
	initial_value: float,
	minimum: float,
	maximum: float,
	step: float,
	on_changed: Callable,
	suffix: String = "%"
) -> void:
	var container := VBoxContainer.new()
	container.add_theme_constant_override("separation", 3)
	parent.add_child(container)

	var heading := HBoxContainer.new()
	container.add_child(heading)
	var title := _make_label(title_text, 14, COLOR_PANEL)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)

	var value_label := _make_label("", 13, Color("#e3bd8f"))
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	heading.add_child(value_label)

	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = initial_value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.y = 22
	container.add_child(slider)

	var hint := _make_label(description_text, 11, Color("#c4ad96"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	container.add_child(hint)

	value_label.text = "%s%s" % [str(snappedf(initial_value, step)), suffix]
	slider.value_changed.connect(func(value: float) -> void:
		value_label.text = "%s%s" % [str(snappedf(value, step)), suffix]
		on_changed.call(value)
	)


func _on_graphics_render_scale_changed(value: float) -> void:
	AudioManager.set_graphics_render_scale(value / 100.0)


func _on_graphics_ssao_intensity_changed(value: float) -> void:
	AudioManager.set_graphics_ssao_intensity(value)


func _on_graphics_ssao_toggled(value: bool) -> void:
	AudioManager.set_graphics_ssao_enabled(value)


func _on_graphics_ssr_toggled(value: bool) -> void:
	AudioManager.set_graphics_ssr_enabled(value)


func _on_graphics_glow_toggled(value: bool) -> void:
	AudioManager.set_graphics_glow_enabled(value)


func _on_graphics_fog_toggled(value: bool) -> void:
	AudioManager.set_graphics_volumetric_fog_enabled(value)


func _on_dead_zone_slider_changed(value: float) -> void:
	AudioManager.set_controller_tilt_dead_zone(value)
	_apply_controller_settings()


func _apply_controller_settings() -> void:
	var controller := get_node_or_null("../../BowlingController")
	if controller == null:
		return

	controller.set("swing_threshold", AudioManager.controller_swing_threshold)
	controller.set("minimum_throw_strength", AudioManager.controller_minimum_throw_strength)
	controller.set("tilt_dead_zone_degrees", AudioManager.controller_tilt_dead_zone_degrees)
	controller.set("tilt_adjustment_strength", AudioManager.controller_tilt_adjustment_strength)


func _show_info_screen() -> void:
	_clear_main_menu()

	_main_menu_layer = Control.new()
	_main_menu_layer.name = "InformationScreen"
	_main_menu_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_main_menu_layer)

	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.018, 0.016, 0.48)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_main_menu_layer.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_theme_constant_override("margin_left", 24)
	center.add_theme_constant_override("margin_right", 24)
	center.add_theme_constant_override("margin_top", 20)
	center.add_theme_constant_override("margin_bottom", 20)
	_main_menu_layer.add_child(center)

	var panel := PanelContainer.new()
	var viewport_size := get_viewport_rect().size
	panel.custom_minimum_size = Vector2(
		minf(viewport_size.x * 0.84, 920.0),
		minf(viewport_size.y * 0.88, 760.0)
	)
	panel.add_theme_stylebox_override(
		"panel",
		_panel_style(Color(0.075, 0.060, 0.052, 0.97), Color("#9a7557"), 15)
	)
	center.add_child(panel)

	var outer_margin := MarginContainer.new()
	outer_margin.add_theme_constant_override("margin_left", 28)
	outer_margin.add_theme_constant_override("margin_right", 28)
	outer_margin.add_theme_constant_override("margin_top", 22)
	outer_margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(outer_margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	outer_margin.add_child(layout)

	var title := _make_label("Informacje", 31, COLOR_PANEL)
	layout.add_child(title)
	var subtitle := _make_label("Zasady gry, sterowanie i kilka wskazówek przed pierwszym rzutem.", 14, Color("#dbcab3"))
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(subtitle)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	layout.add_child(scroll)

	var sections := VBoxContainer.new()
	sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sections.add_theme_constant_override("separation", 12)
	scroll.add_child(sections)

	_add_info_section(
		sections,
		"O GRZE",
		"Bowling Game przenosi klasyczne kręgle do cyfrowej kręgielni. Możesz zagrać samodzielnie albo zebrać ekipę i rywalizować na tych samych torach.",
		[
			"Od 1 do 4 graczy w jednej rozgrywce.",
			"Każdy gracz używa własnego telefonu jako kontrolera ruchowego.",
			"Obecnie dostępny jest klasyczny tryb kręgli: 10 rund i standardowa punktacja."
		]
	)

	_add_info_section(
		sections,
		"ZASADY PUNKTACJI",
		"Celem jest strącić jak najwięcej kręgli w każdej rundzie i zdobyć jak najwyższy wynik.",
		[
			"STRIKE (X) — strącasz wszystkie 10 kręgli pierwszym rzutem. Otrzymujesz 10 punktów oraz punkty z dwóch kolejnych rzutów jako bonus.",
			"SPARE (/) — strącasz wszystkie 10 kręgli w dwóch rzutach. Otrzymujesz 10 punktów oraz punkty z następnego rzutu jako bonus.",
		"OTWARTA RUNDA — jeśli po dwóch rzutach zostaną kręgle, zdobywasz tyle punktów, ile łącznie udało się strącić.",
			"RUNDA 10 — po STRIKE lub SPARE otrzymujesz dodatkowy rzut lub rzuty, aby rozliczyć bonus.",
			"Perfekcyjna gra to 12 STRIKE'ów i maksymalnie 300 punktów."
		]
	)

	_add_info_section(
		sections,
		"STEROWANIE TELEFONEM",
		"Połącz telefon z grą, korzystając z adresu IP podanego podczas konfiguracji graczy. Przyciski kontrolera mają następujące funkcje:",
		[
			"A — włącza lub wyłącza tryb celowania.",
			"D-pad ← / → — poza trybem celowania przesuwa kulę w lewo lub prawo. W trybie celowania zmienia kierunek rzutu.",
			"B — przytrzymaj przycisk, wykonaj zamach telefonem i puść go, aby wykonać rzut. Rzut zostanie zarejestrowany po wykryciu odpowiednio wyraźnego ruchu.",
			"Przechylenie telefonu — wpływa na rotację kuli (hook).",
			"Przycisk 1 — włącza lub wyłącza przybliżenie kamery."
		]
	)

	_add_info_section(
		sections,
		"WARTO WIEDZIEĆ",
		"Kilka rzeczy, które ułatwią rozpoczęcie gry:",
		[
			"Komputer i telefony muszą być połączone z tą samą siecią lokalną Wi-Fi.",
			"Wpisz aktualny adres IPv4 każdego telefonu w konfiguracji graczy. Każdy adres musi być unikalny.",
			"Przed rzutem ustaw kulę D-padem, a następnie włącz tryb celowania przyciskiem A, aby precyzyjniej ustawić kierunek.",
			"Jeśli zamach trudno wykryć lub kula zbyt mocno skręca, zajrzyj do sekcji Sterowanie telefonem w Ustawieniach."
		]
	)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	layout.add_child(footer)

	var back_button := _make_main_menu_button("←    Wróć do menu", true)
	back_button.custom_minimum_size = Vector2(240, 48)
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	back_button.add_theme_font_size_override("font_size", 15)
	back_button.pressed.connect(_show_main_menu)
	footer.add_child(back_button)

	back_button.grab_focus.call_deferred()


func _add_info_section(
	parent: VBoxContainer,
	title_text: String,
	introduction: String,
	items: Array[String]
) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override(
		"panel",
		_panel_style(Color(0.105, 0.083, 0.070, 0.98), Color("#705746"), 10)
	)
	parent.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	card.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	margin.add_child(content)

	var heading := _make_label(title_text, 16, Color("#e3bd8f"))
	content.add_child(heading)

	var intro := _make_label(introduction, 13, Color("#dbcab3"))
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(intro)

	for item in items:
		var entry := _make_label("•  " + item, 12, Color("#f0e4d3"))
		entry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(entry)


func _show_menu_placeholder(title_text: String, description_text: String) -> void:
	_clear_main_menu()

	_main_menu_layer = Control.new()
	_main_menu_layer.name = "MenuPlaceholder"
	_main_menu_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_main_menu_layer)

	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.018, 0.016, 0.40)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_main_menu_layer.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_theme_constant_override("margin_left", 24)
	center.add_theme_constant_override("margin_right", 24)
	_main_menu_layer.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(500, 220)
	panel.add_theme_stylebox_override(
		"panel",
		_panel_style(Color(0.08, 0.065, 0.055, 0.94), Color("#9a7557"), 14)
	)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 16)
	margin.add_child(content)

	var title := _make_label(title_text, 30, COLOR_PANEL)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	var description := _make_label(description_text, 15, Color("#dbcab3"))
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(description)

	var back := _make_main_menu_button("←    Wróć do menu", false)
	back.custom_minimum_size = Vector2(250, 48)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_show_main_menu)
	content.add_child(back)

	back.grab_focus.call_deferred()


func _make_main_menu_button(text_value: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(365, 54)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", COLOR_PANEL)
	button.add_theme_color_override("font_hover_color", Color("#fff7e9"))
	button.add_theme_color_override("font_pressed_color", Color("#fff7e9"))

	var normal_color := Color("#77242e") if primary else Color(0.055, 0.047, 0.043, 0.91)
	var hover_color := Color("#92333d") if primary else Color(0.13, 0.105, 0.09, 0.96)
	var border_color := Color("#d0a06f") if primary else Color("#67564b")

	button.add_theme_stylebox_override(
		"normal",
		_main_menu_button_style(normal_color, border_color, primary)
	)
	button.add_theme_stylebox_override(
		"hover",
		_main_menu_button_style(hover_color, Color("#d4ae83"), true)
	)
	button.add_theme_stylebox_override(
		"pressed",
		_main_menu_button_style(Color("#541922"), Color("#d0a06f"), true)
	)
	button.add_theme_stylebox_override(
		"focus",
		_main_menu_button_style(hover_color, Color("#e0c49f"), true)
	)
	return button


func _main_menu_button_style(background: Color, border: Color, highlighted: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2 if highlighted else 1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.36)
	style.shadow_size = 7
	return style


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

	var back := _make_button("← Menu", false)
	back.pressed.connect(_show_main_menu)
	_footer.add_child(back)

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

	# Return the camera to the normal player-following gameplay view.
	_set_menu_camera(false)

	# Keep this UI node alive over gameplay so the small menu button remains clickable.
	_setup_background.visible = false
	_setup_center.visible = false
	visible = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_create_in_game_menu_button()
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
