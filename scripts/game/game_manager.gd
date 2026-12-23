extends Node

enum GameState {
    READY,
    ROLLING,
    RESOLVING,
    GAME_OVER
}

@export_group("Throw Resolution")
@export_range(1.0, 30.0, 0.5) var maximum_throw_duration: float = 15.0
@export_range(0.5, 10.0, 0.1) var delay_after_reaching_pin_deck: float = 3.0
@export_range(0.0, 1.0, 0.01) var pin_deck_detection_offset: float = 0.2

@export_group("Controller")
@export var aim_angle_step_degrees: float = 0.1
@export var maximum_aim_angle_degrees: float = 3.0
@export var lane_half_width_for_aim: float = 0.49

@onready var ball = $"../BowlingBall"
@onready var pin_formation = $"../PinFormation"
@onready var bowling_controller = $"../BowlingController"
@onready var aim_indicator = $"../AimIndicator"
@onready var camera = $"../MainCamera"

var game_state: GameState = GameState.READY

var frame_number: int = 1
var throw_number: int = 1

var pins_before_throw: int = 10
var throw_elapsed_time: float = 0.0
var time_since_ball_reached_pin_deck: float = 0.0
var ball_reached_pin_deck: bool = false

var prepared_aim_angle_degrees: float = 0.0

var score = BowlingScore.new()

var tenth_first_roll: int = 0
var tenth_second_roll: int = 0



func reset_aim_direction():
    prepared_aim_angle_degrees = 0.0
    ball.aim_angle_radians = 0.0
    aim_indicator.set_aim_angle(0.0)


func _ready():
    bowling_controller.position_axis_changed.connect(
        _on_position_axis_changed
    )

    bowling_controller.aim_mode_changed.connect(
        _on_aim_mode_changed
    )

    bowling_controller.aim_adjusted.connect(
        _on_aim_adjusted
    )

    bowling_controller.zoom_toggle_requested.connect(
        _on_zoom_toggle_requested
    )

    bowling_controller.throw_preparation_started.connect(
        _on_throw_preparation_started
    )

    bowling_controller.throw_requested.connect(
        _on_throw_requested
    )

    ball.manual_reset_requested.connect(
        _on_manual_ball_reset_requested
    )

    ball.aim_angle_radians = deg_to_rad(prepared_aim_angle_degrees)
    aim_indicator.set_aim_angle(ball.aim_angle_radians)
    aim_indicator.set_aiming(false)

    print("============================")
    print("BOWLING GAME STARTED")
    print("Frame: ", frame_number, " / 10")
    print("Throw: ", throw_number)
    print("============================")


func _physics_process(delta):
    match game_state:
        GameState.READY:
            check_for_launch()

        GameState.ROLLING:
            update_throw_resolution(delta)

        GameState.RESOLVING:
            pass

        GameState.GAME_OVER:
            pass


func check_for_launch():
    if ball.has_launched:
        ball.dpad_movement_axis = 0.0
        bowling_controller.set_aim_mode(false)
        aim_indicator.set_aiming(false)

        game_state = GameState.ROLLING
        reset_throw_tracking()

        print("Frame ", frame_number, " | Throw ", throw_number, " started")


func reset_throw_tracking():
    throw_elapsed_time = 0.0
    time_since_ball_reached_pin_deck = 0.0
    ball_reached_pin_deck = false


func update_throw_resolution(delta: float):
    throw_elapsed_time += delta

    # The ball has completed the lane when it reaches the pin-deck area.
    # This is derived from the current pin formation position, not a
    # hard-coded world-space Z coordinate.
    var pin_deck_end_z = pin_formation.global_position.z + pin_deck_detection_offset

    if not ball_reached_pin_deck and ball.global_position.z <= pin_deck_end_z:
        ball_reached_pin_deck = true
        time_since_ball_reached_pin_deck = 0.0
        print("Ball reached the pin deck. End-of-lane timer started.")
    elif ball_reached_pin_deck:
        time_since_ball_reached_pin_deck += delta

    var standing_pins = pin_formation.get_standing_pins()

    # Condition 1: every pin has been knocked down.
    if standing_pins == 0:
        print("Throw ended: all pins knocked down.")
        resolve_throw()
        return

    # Condition 2: hard safety limit, including throws where the ball
    # never reaches the pin deck (for example, when it enters a gutter).
    if throw_elapsed_time >= maximum_throw_duration:
        print("Throw ended: maximum duration reached.")
        resolve_throw()
        return

    # Condition 3: allow three seconds for pin collisions to settle after
    # the ball reaches the end of the lane, then stop any remaining motion.
    if (
        ball_reached_pin_deck
        and time_since_ball_reached_pin_deck >= delay_after_reaching_pin_deck
    ):
        print("Throw ended: end-of-lane delay elapsed.")
        resolve_throw()


func stop_all_objects():
    ball.linear_velocity = Vector3.ZERO
    ball.angular_velocity = Vector3.ZERO
    ball.sleeping = true

    for pin in pin_formation.pins:
        if not is_instance_valid(pin):
            continue

        pin.linear_velocity = Vector3.ZERO
        pin.angular_velocity = Vector3.ZERO
        pin.sleeping = true


func resolve_throw():
    game_state = GameState.RESOLVING

    # Freeze the remaining motion so the result is deterministic and the
    # next throw can begin without waiting for physics to stop naturally.
    stop_all_objects()

    var standing_pins = pin_formation.get_standing_pins()
    var knocked_down = pins_before_throw - standing_pins

    knocked_down = clampi(knocked_down, 0, pins_before_throw)

    score.record_roll(knocked_down)

    print("----------------------------")
    print("Frame: ", frame_number, " / 10")
    print("Throw: ", throw_number)
    print("Knocked down: ", knocked_down)
    print("Standing: ", standing_pins)
    print("Current score: ", score.calculate_score())
    print("----------------------------")

    if frame_number == 10:
        await resolve_tenth_frame(knocked_down, standing_pins)
    else:
        await resolve_normal_frame(knocked_down, standing_pins)


func resolve_normal_frame(knocked_down: int, standing_pins: int):
    pin_formation.remove_fallen_pins()
    ball.reset_ball()
    reset_aim_direction()

    # STRIKE
    if throw_number == 1 and knocked_down == 10:
        print("STRIKE!")

        await advance_frame()
        return

    # FIRST THROW, NO STRIKE
    if throw_number == 1:
        throw_number = 2
        pins_before_throw = standing_pins

        game_state = GameState.READY

        print("Second throw ready")
        return

    # SECOND THROW COMPLETED
    if standing_pins == 0:
        print("SPARE!")
    else:
        print("OPEN FRAME")

    await advance_frame()


func resolve_tenth_frame(knocked_down: int, standing_pins: int):
    ball.reset_ball()
    reset_aim_direction()

    if throw_number == 1:
        tenth_first_roll = knocked_down

        pin_formation.remove_fallen_pins()

        if knocked_down == 10:
            print("TENTH FRAME: STRIKE!")

            await pin_formation.reset_formation()
            pins_before_throw = 10
        else:
            pins_before_throw = standing_pins

        throw_number = 2
        game_state = GameState.READY

        print("Tenth frame: second throw ready")
        return

    if throw_number == 2:
        tenth_second_roll = knocked_down

        pin_formation.remove_fallen_pins()

        # Strike on first throw: bonus throw always available.
        if tenth_first_roll == 10:
            throw_number = 3

            if knocked_down == 10:
                await pin_formation.reset_formation()
                pins_before_throw = 10
            else:
                pins_before_throw = standing_pins

            game_state = GameState.READY

            print("Tenth frame: third throw ready")
            return

        # Spare: one bonus throw.
        if tenth_first_roll + tenth_second_roll == 10:
            print("TENTH FRAME: SPARE!")

            await pin_formation.reset_formation()

            pins_before_throw = 10
            throw_number = 3
            game_state = GameState.READY

            print("Tenth frame: bonus throw ready")
            return

        # No Strike or Spare: game ends.
        finish_game()
        return

    # THIRD THROW COMPLETED
    finish_game()


func advance_frame():
    if frame_number >= 10:
        finish_game()
        return

    await pin_formation.reset_formation()

    frame_number += 1
    throw_number = 1
    pins_before_throw = 10

    game_state = GameState.READY

    print("============================")
    print("NEW FRAME: ", frame_number, " / 10")
    print("Total score: ", score.calculate_score())
    print("============================")


func finish_game():
    game_state = GameState.GAME_OVER

    print("")
    print("================================")
    print("          GAME OVER")
    print("================================")
    print("FINAL SCORE: ", score.calculate_score())
    print("================================")


func _on_position_axis_changed(axis: float):
    if game_state != GameState.READY or ball.has_launched:
        ball.dpad_movement_axis = 0.0
        return

    ball.dpad_movement_axis = axis


func _on_zoom_toggle_requested():
    camera.toggle_manual_zoom()


func _on_throw_preparation_started():
    camera.set_manual_zoom(false)


func _on_aim_mode_changed(enabled: bool):
    if enabled and (game_state != GameState.READY or ball.has_launched):
        bowling_controller.set_aim_mode(false)
        return

    aim_indicator.set_aiming(enabled)

    if enabled:
        aim_indicator.set_aim_angle(ball.aim_angle_radians)


func _on_aim_adjusted(direction: int):
    if game_state != GameState.READY or ball.has_launched:
        return

    var distance_to_pins = maxf(
        absf(ball.global_position.z - pin_formation.global_position.z),
        1.0
    )

    # Keep the projected aiming line inside the playable lane.
    var maximum_left_angle = minf(
        maximum_aim_angle_degrees,
        rad_to_deg(atan2(lane_half_width_for_aim + ball.global_position.x, distance_to_pins))
    )
    var maximum_right_angle = minf(
        maximum_aim_angle_degrees,
        rad_to_deg(atan2(lane_half_width_for_aim - ball.global_position.x, distance_to_pins))
    )

    prepared_aim_angle_degrees = clampf(
        prepared_aim_angle_degrees + direction * aim_angle_step_degrees,
        -maximum_left_angle,
        maximum_right_angle
    )

    ball.aim_angle_radians = deg_to_rad(prepared_aim_angle_degrees)
    aim_indicator.set_aim_angle(ball.aim_angle_radians)

    print("Aim angle: ", prepared_aim_angle_degrees, " degrees")


func _on_throw_requested(strength: float, hook: float):
    if game_state != GameState.READY:
        print("Throw ignored: game is not ready.")
        return

    if ball.has_launched:
        print("Throw ignored: ball is already launched.")
        return

    bowling_controller.set_aim_mode(false)
    ball.dpad_movement_axis = 0.0

    print("Phone throw strength: ", strength)
    print("Phone hook amount: ", hook)
    print("Aim angle: ", prepared_aim_angle_degrees, " degrees")

    ball.launch(strength, hook)


func _on_manual_ball_reset_requested():
    bowling_controller.set_aim_mode(false)
    aim_indicator.set_aiming(false)
    ball.dpad_movement_axis = 0.0
    reset_aim_direction()

    if game_state == GameState.ROLLING:
        game_state = GameState.READY
        reset_throw_tracking()
        print("Throw cancelled. Ball reset. Ready for another throw.")
