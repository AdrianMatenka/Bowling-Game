extends Node

const SAMPLE_RATE := 11025
const MUSIC_VOLUME_DB := -24.0

var _rng := RandomNumberGenerator.new()
var _music_player: AudioStreamPlayer
var _music_stream: AudioStreamWAV

var _ball_release_stream: AudioStreamWAV
var _ball_roll_stream: AudioStreamWAV
var _ball_pin_impact_stream: AudioStreamWAV
var _pin_clack_stream: AudioStreamWAV
var _strike_stream: AudioStreamWAV
var _spare_stream: AudioStreamWAV
var _miss_stream: AudioStreamWAV

var _last_ball_impact_ms: int = 0
var _last_lane_contact_ms: int = 0
var _last_pin_clack_ms: int = 0


func _ready() -> void:
	_rng.randomize()
	_ensure_audio_bus("Music", 0.0)
	_ensure_audio_bus("SFX", 0.0)
	_ensure_audio_bus("Physics", 0.0)

	_music_stream = _build_music_stream()
	_ball_release_stream = _build_impact_stream(0.26, 95.0, 5, 1)
	_ball_roll_stream = _build_rolling_stream()
	_ball_pin_impact_stream = _build_impact_stream(0.78, 72.0, 11, 6)
	_pin_clack_stream = _build_impact_stream(0.27, 310.0, 18, 2)
	_strike_stream = _build_result_chime([72, 76, 79, 84], 1.15)
	_spare_stream = _build_result_chime([72, 77, 81], 0.88)
	_miss_stream = _build_result_chime([55, 50], 0.58)

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "BackgroundMusic"
	_music_player.bus = "Music"
	_music_player.volume_db = MUSIC_VOLUME_DB
	_music_player.stream = _music_stream
	add_child(_music_player)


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


func play_ball_release(position: Vector3) -> void:
	_play_3d(_ball_release_stream, position, -7.0, _rng.randf_range(0.96, 1.04), &"Physics")


func play_ball_lane_contact(position: Vector3, speed_mps: float) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_lane_contact_ms < 180:
		return
	_last_lane_contact_ms = now

	var pitch := clampf(0.92 + speed_mps * 0.012, 0.92, 1.12)
	_play_3d(_ball_release_stream, position, -12.0, pitch, &"Physics")


func create_rolling_player(parent: Node3D) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = "BallRollingAudio"
	player.stream = _ball_roll_stream
	player.bus = "Physics"
	player.volume_db = -31.0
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
	player.volume_db = lerpf(-32.0, -19.0, intensity)
	player.pitch_scale = lerpf(0.82, 1.14, intensity)


func play_ball_pin_impact(position: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_ball_impact_ms < 150:
		return
	_last_ball_impact_ms = now
	_play_3d(
		_ball_pin_impact_stream,
		position,
		-3.5,
		_rng.randf_range(0.94, 1.06),
		&"Physics"
	)


func play_pin_clack(position: Vector3, hit_rigid_body: bool = true) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_pin_clack_ms < 28:
		return
	_last_pin_clack_ms = now

	var pitch := _rng.randf_range(0.88, 1.14)
	var volume := -9.0 if hit_rigid_body else -12.0
	_play_3d(_pin_clack_stream, position, volume, pitch, &"Physics")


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


func _build_rolling_stream() -> AudioStreamWAV:
	var duration := 2.4
	var sample_count := int(float(SAMPLE_RATE) * duration)
	var samples := PackedFloat32Array()
	samples.resize(sample_count)

	for sample_index in range(sample_count):
		var time := float(sample_index) / float(SAMPLE_RATE)
		var noise_phase := float(sample_index) * 78.233
		var noise_value := sin(noise_phase) * 43758.5453
		noise_value = (noise_value - floor(noise_value)) * 2.0 - 1.0

		var rumble := (
			0.48 * sin(TAU * 54.0 * time)
			+ 0.20 * sin(TAU * 108.0 * time + 0.3)
			+ 0.12 * sin(TAU * 162.0 * time + 0.8)
		)
		var texture := noise_value * 0.10
		var modulation := 0.72 + 0.12 * sin(TAU * 1.15 * time)
		samples[sample_index] = (rumble + texture) * modulation

	_crossfade_loop_tail(samples, int(float(SAMPLE_RATE) * 0.06))
	return _make_wav_stream(samples, true)


func _build_impact_stream(
	duration: float,
	fundamental_hz: float,
	seed: int,
	clack_count: int
) -> AudioStreamWAV:
	var sample_count := int(float(SAMPLE_RATE) * duration)
	var samples := PackedFloat32Array()
	samples.resize(sample_count)

	var clack_times: Array[float] = []
	for clack_index in range(clack_count):
		clack_times.append(0.035 + float(clack_index) * 0.055)

	var peak := 0.0
	for sample_index in range(sample_count):
		var time := float(sample_index) / float(SAMPLE_RATE)
		var noise_phase := float(sample_index + seed * 31) * 12.9898
		var noise_value := sin(noise_phase) * 43758.5453
		noise_value = (noise_value - floor(noise_value)) * 2.0 - 1.0

		var body_envelope := exp(-time * 13.0)
		var body_phase := TAU * (fundamental_hz * time - 22.0 * time * time)
		var value := (
			sin(body_phase) * 0.50
			+ sin(body_phase * 2.17 + 0.6) * 0.15
			+ noise_value * body_envelope * 0.20
		) * body_envelope

		for clack_index in range(clack_times.size()):
			var clack_age := time - clack_times[clack_index]
			if clack_age >= 0.0 and clack_age < 0.10:
				var clack_envelope := exp(-clack_age * (38.0 + float(clack_index) * 3.0))
				var resonance_hz := 720.0 + float(clack_index) * 145.0
				value += (
					noise_value * 0.28
					+ sin(TAU * resonance_hz * clack_age) * 0.22
				) * clack_envelope

		value = clampf(value * 1.5, -1.0, 1.0)
		samples[sample_index] = value
		peak = maxf(peak, absf(value))

	if peak > 0.0001:
		for sample_index in range(sample_count):
			samples[sample_index] = samples[sample_index] / peak * 0.78

	return _make_wav_stream(samples, false)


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
