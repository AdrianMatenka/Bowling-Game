extends Node

enum GameState {
    READY,
    ROLLING,
    RESOLVING,
    GAME_OVER
}

@export_group("Physics Detection")
@export var linear_velocity_threshold: float = 0.12
@export var angular_velocity_threshold: float = 0.25
@export var settle_time: float = 0.7

@export_group("Controller")
@export var dpad_movement_step: float = 0.025

@onready var ball = $"../BowlingBall"
@onready var pin_formation = $"../PinFormation"
@onready var bowling_controller = $"../BowlingController"

var game_state: GameState = GameState.READY

var frame_number: int = 1
var throw_number: int = 1

var pins_before_throw: int = 10
var stopped_time: float = 0.0

var score = BowlingScore.new()

var tenth_first_roll: int = 0
var tenth_second_roll: int = 0


func _ready():
    bowling_controller.position_adjusted.connect(
        _on_position_adjusted
    )

    bowling_controller.throw_requested.connect(
        _on_throw_requested
    )

    ball.manual_reset_requested.connect(
        _on_manual_ball_reset_requested
    )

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
            check_if_objects_stopped(delta)

        GameState.RESOLVING:
            pass

        GameState.GAME_OVER:
            pass


func check_for_launch():
    if ball.has_launched:
        game_state = GameState.ROLLING
        stopped_time = 0.0

        print("Frame ", frame_number, " | Throw ", throw_number, " started")


func check_if_objects_stopped(delta):
    # Once the ball has nearly stopped, give the pins a short reaction window.
    # Do not wait for every pin to become fully stationary.
    if not ball_is_stopped():
        stopped_time = 0.0
        return

    stopped_time += delta

    if stopped_time >= settle_time:
        resolve_throw()


func ball_is_stopped() -> bool:
    return (
        ball.linear_velocity.length() < linear_velocity_threshold
        and ball.angular_velocity.length() < angular_velocity_threshold
    )


func pins_are_stopped() -> bool:
    for pin in pin_formation.pins:
        if not is_instance_valid(pin):
            continue

        if pin.linear_velocity.length() >= linear_velocity_threshold:
            return false

        if pin.angular_velocity.length() >= angular_velocity_threshold:
            return false

    return true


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


func _on_position_adjusted(direction: int):
    if game_state != GameState.READY:
        return

    if ball.has_launched:
        return

    var min_x = -0.45
    var max_x = 0.45

    ball.lane_offset_x = clampf(
        ball.lane_offset_x + direction * dpad_movement_step,
        min_x,
        max_x
    )

    print("Ball release offset X: ", ball.lane_offset_x)


func _on_throw_requested(strength: float, hook: float):
    if game_state != GameState.READY:
        print("Throw ignored: game is not ready.")
        return

    if ball.has_launched:
        print("Throw ignored: ball is already launched.")
        return

    print("Phone throw strength: ", strength)
    print("Phone hook amount: ", hook)

    ball.launch(strength, hook)


func _on_manual_ball_reset_requested():
    if game_state == GameState.ROLLING:
        game_state = GameState.READY
        stopped_time = 0.0
        print("Throw cancelled. Ball reset. Ready for another throw.")
