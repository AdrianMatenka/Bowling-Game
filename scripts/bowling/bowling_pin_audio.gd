extends RigidBody3D

var _last_collision_ms: int = 0
var _audio_armed_at_ms: int = 2147483647


func _ready() -> void:
	add_to_group("bowling_pin")
	body_entered.connect(_on_body_entered)
	GameSessionData.session_started.connect(_on_session_started)

	if GameSessionData.is_started:
		_audio_armed_at_ms = Time.get_ticks_msec() + 500


func _on_session_started() -> void:
	_audio_armed_at_ms = Time.get_ticks_msec() + 500


func _on_body_entered(body: Node) -> void:
	if not GameSessionData.is_started or freeze:
		return

	var now := Time.get_ticks_msec()
	if now < _audio_armed_at_ms:
		return
	if now - _last_collision_ms < 75:
		return

	_last_collision_ms = now
	AudioManager.play_pin_clack(global_position, body is RigidBody3D)
