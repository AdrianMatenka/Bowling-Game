
extends RefCounted
class_name BowlingScore

var rolls: Array[int] = []


func record_roll(pins: int):
    rolls.append(pins)


func calculate_score() -> int:
    var total_score = 0
    var roll_index = 0

    for frame in range(10):
        if roll_index >= rolls.size():
            break

        var first_roll = rolls[roll_index]

        # STRIKE
        if first_roll == 10:
            total_score += 10
            total_score += get_roll(roll_index + 1)
            total_score += get_roll(roll_index + 2)

            roll_index += 1

        # SPARE
        elif first_roll + get_roll(roll_index + 1) == 10:
            total_score += 10
            total_score += get_roll(roll_index + 2)

            roll_index += 2

        # OPEN FRAME
        else:
            total_score += first_roll
            total_score += get_roll(roll_index + 1)

            roll_index += 2

    return total_score


func get_roll(index: int) -> int:
    if index >= rolls.size():
        return 0

    return rolls[index]


func reset():
    rolls.clear()
