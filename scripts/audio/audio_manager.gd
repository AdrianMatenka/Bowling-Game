extends Node

const SAMPLE_RATE := 11025
const MUSIC_VOLUME_DB := -24.0

const SETTINGS_PATH := "user://bowling_settings.cfg"

const AA_FSR2 := 0
const AA_DISABLED := 1
const AA_FXAA := 2
const AA_SMAA := 3
const AA_MSAA_2X := 4
const AA_MSAA_4X := 5
const AA_MSAA_8X := 6
const AA_TAA := 7

const GRAPHICS_LOW := 0
const GRAPHICS_MEDIUM := 1
const GRAPHICS_HIGH := 2
const GRAPHICS_ULTRA := 3
const GRAPHICS_CUSTOM := 4

var music_volume: float = 1.0
var effects_volume: float = 1.0
var antialiasing_mode: int = AA_FSR2
var anisotropic_filtering: int = 4
var graphics_preset: int = GRAPHICS_HIGH
var graphics_render_scale: float = 1.0
var graphics_ssao_enabled: bool = true
var graphics_ssao_intensity: float = 0.65
var graphics_ssr_enabled: bool = true
var graphics_ssr_max_steps: int = 64
var graphics_glow_enabled: bool = true
var graphics_glow_intensity: float = 0.35
var graphics_volumetric_fog_enabled: bool = false

var controller_swing_threshold: float = 50.0
var controller_minimum_throw_strength: float = 0.30
var controller_tilt_dead_zone_degrees: float = 0.0
var controller_tilt_adjustment_strength: float = 1.0

var _rng := RandomNumberGenerator.new()
var _music_player: AudioStreamPlayer
var _music_stream: AudioStreamWAV

var _ball_roll_stream: AudioStreamOggVorbis
var _ball_pin_impact_stream: AudioStreamMP3
var _pin_clack_streams: Array[AudioStreamMP3] = []
var _strike_stream: AudioStreamWAV
var _spare_stream: AudioStreamWAV
var _miss_stream: AudioStreamWAV

var _last_ball_impact_ms: int = 0
var _last_pin_clack_ms: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_load_user_settings()
	get_tree().node_added.connect(_on_tree_node_added)
	_ensure_audio_bus("Music", 0.0)
	_ensure_audio_bus("SFX", 0.0)
	_ensure_audio_bus("Physics", 0.0)

	_music_stream = _build_music_stream()
	var roll_path := "res://assets/audio/real/ball_roll_loop.ogg"
	if ResourceLoader.exists(roll_path):
		_ball_roll_stream = load(roll_path) as AudioStreamOggVorbis
		if _ball_roll_stream != null:
			_ball_roll_stream.loop = true

	var impact_path := "res://assets/audio/real/ball_pin_impact.mp3"
	if ResourceLoader.exists(impact_path):
		_ball_pin_impact_stream = load(impact_path) as AudioStreamMP3
	for sample_index in range(1, 7):
		var pin_path := "res://assets/audio/real/pin_clack_%02d.mp3" % sample_index
		if ResourceLoader.exists(pin_path):
			var pin_stream := load(pin_path) as AudioStreamMP3
			if pin_stream != null:
				_pin_clack_streams.append(pin_stream)
	_strike_stream = _build_result_chime([72, 76, 79, 84], 1.15)
	_spare_stream = _build_result_chime([72, 77, 81], 0.88)
	_miss_stream = _build_result_chime([55, 50], 0.58)

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "BackgroundMusic"
	_music_player.bus = "Music"
	_music_player.volume_db = MUSIC_VOLUME_DB
	_music_player.stream = _music_stream
	add_child(_music_player)

	_apply_audio_settings()
	_apply_graphics_settings()


func _load_user_settings() -> void:
	var config := ConfigFile.new()
	var error := config.load(SETTINGS_PATH)
	if error != OK:
		return

	music_volume = clampf(float(config.get_value("audio", "music_volume", 1.0)), 0.0, 1.0)
	effects_volume = clampf(float(config.get_value("audio", "effects_volume", 1.0)), 0.0, 1.0)
	antialiasing_mode = clampi(int(config.get_value("graphics", "antialiasing_mode", AA_FSR2)), AA_FSR2, AA_TAA)
	 anisotropic_filtering = clampi(int(config.get_value("graphics", "anisotropic_filtering", 4)), 0, 4)
	var has_legacy_graphics_settings := config.has_section_key("graphics", "antialiasing_mode") or config.has_section_key("graphics", "anisotropic_filtering")
	var default_graphics_preset := GRAPHICS_CUSTOM if has_legacy_graphics_settings else GRAPHICS_HIGH
	graphics_preset = clampi(int(config.get_value("graphics", "preset", default_graphics_preset)), GRAPHICS_LOW, GRAPHICS_CUSTOM)
	graphics_render_scale = clampf(float(config.get_value("graphics", "render_scale", 1.0)), 0.6, 1.0)
	graphics_ssao_enabled = bool(config.get_value("graphics", "ssao_enabled", true))
	graphics_ssao_intensity = clampf(float(config.get_value("graphics", "ssao_intensity", 0.65)), 0.0, 1.5)
	graphics_ssr_enabled = bool(config.get_value("graphics", "ssr_enabled", true))
	graphics_ssr_max_steps = clampi(int(config.get_value("graphics", "ssr_max_steps", 64)), 16, 128)
	graphics_glow_enabled = bool(config.get_value("graphics", "glow_enabled", true))
	graphics_glow_intensity = clampf(float(config.get_value("graphics", "glow_intensity", 0.35)), 0.0, 1.0)
	graphics_volumetric_fog_enabled = bool(config.get_value("graphics", "volumetric_fog_enabled", false))

	controller_swing_threshold = clampf(float(config.get_value("controller", "swing_threshold", 50.0)), 20.0, 100.0)
	controller_minimum_throw_strength = clampf(float(config.get_value("controller", "minimum_throw_strength", 0.30)), 0.10, 0.60)
	controller_tilt_dead_zone_degrees = clampf(float(config.get_value("controller", "tilt_dead_zone_degrees", 0.0)), 0.0, 15.0)
	controller_tilt_adjustment_strength = clampf(float(config.get_value("controller", "tilt_adjustment_strength", 1.0)), 0.0, 1.5)


func _save_user_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("audio", "music_volume", music_volume)
	config.set_value("audio", "effects_volume", effects_volume)
	config.set_value("graphics", "antialiasing_mode", antialiasing_mode)
	config.set_value("graphics", "anisotropic_filtering", anisotropic_filtering)
	config.set_value("graphics", "preset", graphics_preset)
	config.set_value("graphics", "render_scale", graphics_render_scale)
	config.set_value("graphics", "ssao_enabled", graphics_ssao_enabled)
	config.set_value("graphics", "ssao_intensity", graphics_ssao_intensity)
	config.set_value("graphics", "ssr_enabled", graphics_ssr_enabled)
	config.set_value("graphics", "ssr_max_steps", graphics_ssr_max_steps)
	config.set_value("graphics", "glow_enabled", graphics_glow_enabled)
	config.set_value("graphics", "glow_intensity", graphics_glow_intensity)
	config.set_value("graphics", "volumetric_fog_enabled", graphics_volumetric_fog_enabled)
	config.set_value("controller", "swing_threshold", controller_swing_threshold)
	config.set_value("controller", "minimum_throw_strength", controller_minimum_throw_strength)
	config.set_value("controller", "tilt_dead_zone_degrees", controller_tilt_dead_zone_degrees)
	config.set_value("controller", "tilt_adjustment_strength", controller_tilt_adjustment_strength)

	var error := config.save(SETTINGS_PATH)
	if error != OK:
		push_warning("Could not save bowling settings. Error code: %s" % error)


func _apply_audio_settings() -> void:
	_set_bus_volume("Music", music_volume)
	_set_bus_volume("SFX", effects_volume)
	_set_bus_volume("Physics", effects_volume)


func _set_bus_volume(bus_name: String, volume: float) -> void:
	var bus_index := AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		return

	var muted := volume <= 0.001
	AudioServer.set_bus_mute(bus_index, muted)
	AudioServer.set_bus_volume_db(bus_index, linear_to_db(maxf(volume, 0.0001)))


func _apply_graphics_settings() -> void:
	var viewport := get_tree().root as Viewport
	if viewport != null:
		viewport.msaa_3d = Viewport.MSAA_DISABLED
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		viewport.use_taa = false
		viewport.scaling_3d_scale = graphics_render_scale

		match antialiasing_mode:
			AA_FSR2:
				viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
			AA_DISABLED:
				viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			AA_FXAA:
				viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			AA_SMAA:
				viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
			AA_MSAA_2X:
				viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				viewport.msaa_3d = Viewport.MSAA_2X
			AA_MSAA_4X:
				viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				viewport.msaa_3d = Viewport.MSAA_4X
			AA_MSAA_8X:
				viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				viewport.msaa_3d = Viewport.MSAA_8X
			AA_TAA:
				viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				viewport.use_taa = true

		viewport.anisotropic_filtering_level = anisotropic_filtering

	var world_environments := get_tree().root.find_children("*", "WorldEnvironment", true, false)
	for world_node in world_environments:
		_apply_environment_settings(world_node as WorldEnvironment)


func _on_tree_node_added(node: Node) -> void:
	if node is WorldEnvironment:
		_apply_environment_settings(node as WorldEnvironment)


func _apply_environment_settings(world: WorldEnvironment) -> void:
	if world == null or world.environment == null:
		return

	var environment := world.environment
	var rendering_method := RenderingServer.get_current_rendering_method()
	var supports_ssao := rendering_method != "mobile"
	var supports_forward_plus := rendering_method == "forward_plus"

	environment.ssao_enabled = graphics_ssao_enabled and supports_ssao
	environment.ssao_radius = 0.9
	environment.ssao_intensity = graphics_ssao_intensity
	environment.ssr_enabled = graphics_ssr_enabled and supports_forward_plus
	environment.ssr_max_steps = graphics_ssr_max_steps
	environment.glow_enabled = graphics_glow_enabled
	environment.glow_intensity = graphics_glow_intensity
	environment.volumetric_fog_enabled = graphics_volumetric_fog_enabled and supports_forward_plus
	if environment.volumetric_fog_enabled:
		environment.volumetric_fog_density = 0.003
		environment.volumetric_fog_length = 24.0


func _apply_graphics_preset_values(preset: int) -> void:
	match preset:
		GRAPHICS_LOW:
			graphics_render_scale = 0.75
			graphics_ssao_enabled = false
			graphics_ssao_intensity = 0.35
			graphics_ssr_enabled = false
			graphics_ssr_max_steps = 32
			graphics_glow_enabled = false
			graphics_glow_intensity = 0.2
			graphics_volumetric_fog_enabled = false
			antialiasing_mode = AA_FSR2
			anisotropic_filtering = 1
		GRAPHICS_MEDIUM:
			graphics_render_scale = 0.85
			graphics_ssao_enabled = true
			graphics_ssao_intensity = 0.45
			graphics_ssr_enabled = false
			graphics_ssr_max_steps = 48
			graphics_glow_enabled = true
			graphics_glow_intensity = 0.25
			graphics_volumetric_fog_enabled = false
			antialiasing_mode = AA_FSR2
			anisotropic_filtering = 2
		GRAPHICS_HIGH:
			graphics_render_scale = 1.0
			graphics_ssao_enabled = true
			graphics_ssao_intensity = 0.65
			graphics_ssr_enabled = true
			graphics_ssr_max_steps = 64
			graphics_glow_enabled = true
			graphics_glow_intensity = 0.35
			graphics_volumetric_fog_enabled = false
			antialiasing_mode = AA_FSR2
			anisotropic_filtering = 3
		GRAPHICS_ULTRA:
			graphics_render_scale = 1.0
			graphics_ssao_enabled = true
			graphics_ssao_intensity = 0.85
			graphics_ssr_enabled = true
			graphics_ssr_max_steps = 96
			graphics_glow_enabled = true
			graphics_glow_intensity = 0.45
			graphics_volumetric_fog_enabled = true
			antialiasing_mode = AA_FSR2
			anisotropic_filtering = 4


func set_graphics_preset(value: int) -> void:
	graphics_preset = clampi(value, GRAPHICS_LOW, GRAPHICS_CUSTOM)
	if graphics_preset != GRAPHICS_CUSTOM:
		_apply_graphics_preset_values(graphics_preset)
	_apply_graphics_settings()
	_save_user_settings()


func _mark_graphics_custom() -> void:
	graphics_preset = GRAPHICS_CUSTOM
	_apply_graphics_settings()
	_save_user_settings()


func set_graphics_render_scale(value: float) -> void:
	graphics_render_scale = clampf(value, 0.6, 1.0)
	_mark_graphics_custom()


func set_graphics_ssao_enabled(value: bool) -> void:
	graphics_ssao_enabled = value
	_mark_graphics_custom()


func set_graphics_ssao_intensity(value: float) -> void:
	graphics_ssao_intensity = clampf(value, 0.0, 1.5)
	_mark_graphics_custom()


func set_graphics_ssr_enabled(value: bool) -> void:
	graphics_ssr_enabled = value
	_mark_graphics_custom()


func set_graphics_ssr_max_steps(value: int) -> void:
	graphics_ssr_max_steps = clampi(value, 16, 128)
	_mark_graphics_custom()


func set_graphics_glow_enabled(value: bool) -> void:
	graphics_glow_enabled = value
	_mark_graphics_custom()


func set_graphics_volumetric_fog_enabled(value: bool) -> void:
	graphics_volumetric_fog_enabled = value
	_mark_graphics_custom()


func set_music_volume(value: float) -> void:
	music_volume = clampf(value, 0.0, 1.0)
	_apply_audio_settings()
	_save_user_settings()


func set_effects_volume(value: float) -> void:
	effects_volume = clampf(value, 0.0, 1.0)
	_apply_audio_settings()
	_save_user_settings()


func set_antialiasing_mode(value: int) -> void:
	antialiasing_mode = clampi(value, AA_FSR2, AA_TAA)
	_mark_graphics_custom()


func set_anisotropic_filtering(value: int) -> void:
	anisotropic_filtering = clampi(value, 0, 4)
	_mark_graphics_custom()


func set_controller_swing_threshold(value: float) -> void:
	controller_swing_threshold = clampf(value, 20.0, 100.0)
	_save_user_settings()


func set_controller_minimum_throw_strength(value: float) -> void:
	controller_minimum_throw_strength = clampf(value, 0.10, 0.60)
	_save_user_settings()


func set_controller_tilt_dead_zone(value: float) -> void:
	controller_tilt_dead_zone_degrees = clampf(value, 0.0, 15.0)
	_save_user_settings()


func set_controller_tilt_adjustment_strength(value: float) -> void:
	controller_tilt_adjustment_strength = clampf(value, 0.0, 1.5)
	_save_user_settings()


func reset_user_settings() -> void:
	music_volume = 1.0
	effects_volume = 1.0
	graphics_preset = GRAPHICS_HIGH
	_apply_graphics_preset_values(GRAPHICS_HIGH)
	controller_swing_threshold = 50.0
	controller_minimum_throw_strength = 0.30
	controller_tilt_dead_zone_degrees = 0.0
	controller_tilt_adjustment_strength = 1.0
	_apply_audio_settings()
	_apply_graphics_settings()
	_save_user_settings()


func _ensure_audio_bus(bus_name: String, volume_db: float) -> void:
	var bus_index := AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		AudioServer.add_bus()
		bus_index = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(bus_index, bus_name)

	AudioServer.set_bus_send(bus_index, &"Master")
	AudioServer.set_bus_volume_db(bus_index, volume_db)


func start_music() -> void:
	if _music_player == null:
		return
	if not _music_player.playing:
		_music_player.play()


func stop_music() -> void:
	if _music_player != null:
		_music_player.stop()


func create_rolling_player(parent: Node3D) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = "BallRollingAudio"
	player.stream = _ball_roll_stream
	player.bus = "Physics"
	player.volume_db = -27.0
	player.pitch_scale = 0.9
	player.unit_size = 7.0
	player.max_distance = 42.0
	player.attenuation_filter_cutoff_hz = 9000.0
	parent.add_child(player)
	player.play()
	return player


func update_rolling_player(player: AudioStreamPlayer3D, speed_mps: float) -> void:
	if not is_instance_valid(player):
		return

	var intensity := clampf(speed_mps / 11.0, 0.0, 1.0)
	player.volume_db = lerpf(-27.0, -17.0, intensity)
	player.pitch_scale = lerpf(0.90, 1.08, intensity)


func play_ball_pin_impact(position: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_ball_impact_ms < 150:
		return
	_last_ball_impact_ms = now
	_play_3d(
		_ball_pin_impact_stream,
		position,
		-4.5,
		_rng.randf_range(0.96, 1.04),
		&"Physics"
	)


func play_pin_clack(position: Vector3, hit_rigid_body: bool = true) -> void:
	if _pin_clack_streams.is_empty():
		return

	var now := Time.get_ticks_msec()
	if now - _last_pin_clack_ms < 28:
		return
	_last_pin_clack_ms = now

	var sample_index := _rng.randi_range(0, _pin_clack_streams.size() - 1)
	var stream := _pin_clack_streams[sample_index]
	var pitch := _rng.randf_range(0.94, 1.08)
	var volume := -16.0 if hit_rigid_body else -20.0
	_play_3d(stream, position, volume, pitch, &"Physics")


func play_strike() -> void:
	_play_2d(_strike_stream, -5.0, 1.0)


func play_spare() -> void:
	_play_2d(_spare_stream, -7.0, 1.0)


func play_miss() -> void:
	_play_2d(_miss_stream, -9.0, _rng.randf_range(0.96, 1.04))


func _play_3d(
	stream: AudioStream,
	position: Vector3,
	volume_db: float,
	pitch_scale: float,
	bus_name: StringName
) -> void:
	if stream == null:
		return

	var world := get_tree().current_scene
	if world == null:
		return

	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = bus_name
	player.volume_db = volume_db
	player.pitch_scale = pitch_scale
	player.unit_size = 7.0
	player.max_distance = 38.0
	player.finished.connect(player.queue_free)
	world.add_child(player)
	player.global_position = position
	player.play()


func _play_2d(stream: AudioStream, volume_db: float, pitch_scale: float) -> void:
	if stream == null:
		return

	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = "SFX"
	player.volume_db = volume_db
	player.pitch_scale = pitch_scale
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()


func _build_music_stream() -> AudioStreamWAV:
	# Original, softly arranged lounge-jazz loop in F major.
	# The loop uses a walking bass, warm electric-piano chords and a sparse vibraphone line.
	var bars := 8
	var beats_per_bar := 4
	var beat_seconds := 0.6
	var bar_seconds := beat_seconds * float(beats_per_bar)
	var sample_count := int(float(SAMPLE_RATE) * bar_seconds * float(bars))
	var samples := PackedFloat32Array()
	samples.resize(sample_count)

	var chord_notes: Array = [
		[53, 56, 60, 64], # Fmaj7
		[53, 56, 60, 63], # Bbmaj7
		[53, 57, 60, 64], # F6
		[52, 55, 59, 62], # Gm7
		[53, 56, 60, 63], # Bbmaj7
		[53, 56, 60, 64], # Fmaj7
		[52, 55, 59, 62], # Gm7
		[52, 55, 58, 60]  # C7
	]
	var bass_notes: Array = [
		[41, 48, 51, 48],
		[46, 53, 56, 53],
		[41, 48, 52, 48],
		[43, 50, 53, 50],
		[46, 53, 56, 53],
		[41, 48, 52, 48],
		[43, 50, 53, 50],
		[48, 55, 58, 55]
	]
	var melody_notes: Array[int] = [72, 74, 76, 79, 77, 76, 74, 72]
	var chord_frequencies: Array = []
	var bass_frequencies: Array = []
	var melody_frequencies: Array[float] = []

	for bar_index in range(bars):
		var chord_row: Array[float] = []
		for note in chord_notes[bar_index]:
			chord_row.append(_midi_frequency(float(note)))
		chord_frequencies.append(chord_row)

		var bass_row: Array[float] = []
		for note in bass_notes[bar_index]:
			bass_row.append(_midi_frequency(float(note)))
		bass_frequencies.append(bass_row)
		melody_frequencies.append(_midi_frequency(float(melody_notes[bar_index])))

	var peak := 0.0
	for sample_index in range(sample_count):
		var time := float(sample_index) / float(SAMPLE_RATE)
		var bar_index := mini(int(time / bar_seconds), bars - 1)
		var bar_time := fposmod(time, bar_seconds)
		var beat_index := mini(int(bar_time / beat_seconds), beats_per_bar - 1)
		var beat_time := fposmod(bar_time, beat_seconds)

		var chord_value := 0.0
		if beat_index == 0 or beat_index == 2:
			var chord_envelope := (1.0 - exp(-beat_time * 58.0)) * exp(-beat_time * 4.8)
			for frequency in chord_frequencies[bar_index]:
				var phase := TAU * float(frequency) * time
				chord_value += sin(phase) + 0.18 * sin(phase * 2.0 + 0.2)
			chord_value *= chord_envelope * 0.055

		var bass_frequency: float = float(bass_frequencies[bar_index][beat_index])
		var bass_envelope := (1.0 - exp(-beat_time * 48.0)) * exp(-beat_time * 4.4)
		var bass_phase := TAU * bass_frequency * time
		var bass_value := (
			sin(bass_phase) + 0.20 * sin(bass_phase * 2.0 + 0.1)
		) * bass_envelope * 0.20

		var melody_value := 0.0
		if beat_index == 3 and bar_index % 2 == 0:
			var melody_envelope := (1.0 - exp(-beat_time * 55.0)) * exp(-beat_time * 4.0)
			var melody_phase := TAU * melody_frequencies[bar_index] * time
			melody_value = (
				sin(melody_phase)
				+ 0.30 * sin(melody_phase * 2.76 + 0.2)
				+ 0.10 * sin(melody_phase * 5.4 + 0.5)
			) * melody_envelope * 0.085

		var noise_phase := float(sample_index) * 127.1
		var noise_value := sin(noise_phase) * 43758.5453
		noise_value = (noise_value - floor(noise_value)) * 2.0 - 1.0
		var brush_value := noise_value * 0.006 * (0.55 + 0.45 * sin(TAU * time * 0.4))

		var value := chord_value + bass_value + melody_value + brush_value
		samples[sample_index] = value
		peak = maxf(peak, absf(value))

	if peak > 0.0001:
		for sample_index in range(sample_count):
			samples[sample_index] = clampf(samples[sample_index] / peak * 0.72, -0.85, 0.85)

	_crossfade_loop_tail(samples, int(float(SAMPLE_RATE) * 0.08))
	return _make_wav_stream(samples, true)


func _build_result_chime(notes: Array[int], duration: float) -> AudioStreamWAV:
	var sample_count := int(float(SAMPLE_RATE) * duration)
	var samples := PackedFloat32Array()
	samples.resize(sample_count)

	var note_starts: Array[float] = []
	for note_index in range(notes.size()):
		note_starts.append(float(note_index) * 0.08)

	var peak := 0.0
	for sample_index in range(sample_count):
		var time := float(sample_index) / float(SAMPLE_RATE)
		var value := 0.0

		for note_index in range(notes.size()):
			var note_age := time - note_starts[note_index]
			if note_age < 0.0 or note_age > 0.95:
				continue

			var frequency := _midi_frequency(float(notes[note_index]))
			var envelope := (1.0 - exp(-note_age * 55.0)) * exp(-note_age * 4.8)
			var phase := TAU * frequency * note_age
			value += (
				sin(phase)
				+ 0.34 * sin(phase * 2.76 + 0.2)
				+ 0.12 * sin(phase * 5.4 + 0.8)
			) * envelope * 0.45

		samples[sample_index] = value
		peak = maxf(peak, absf(value))

	if peak > 0.0001:
		for sample_index in range(sample_count):
			samples[sample_index] = clampf(samples[sample_index] / peak * 0.76, -0.85, 0.85)

	return _make_wav_stream(samples, false)


func _midi_frequency(note: float) -> float:
	return 440.0 * pow(2.0, (note - 69.0) / 12.0)


func _crossfade_loop_tail(samples: PackedFloat32Array, fade_samples: int) -> void:
	var sample_count := samples.size()
	if fade_samples <= 0 or sample_count <= fade_samples * 2:
		return

	for index in range(fade_samples):
		var blend := float(index) / float(fade_samples)
		var tail_index := sample_count - fade_samples + index
		samples[tail_index] = lerpf(samples[tail_index], samples[index], blend)


func _make_wav_stream(samples: PackedFloat32Array, should_loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)

	for sample_index in range(samples.size()):
		var pcm_value := int(clampf(samples[sample_index], -1.0, 1.0) * 32767.0)
		bytes.encode_s16(sample_index * 2, pcm_value)

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = bytes

	if should_loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()

	return stream
