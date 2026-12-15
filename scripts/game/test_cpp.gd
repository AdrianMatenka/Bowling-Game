
extends Node

func _ready():
    var test_node = BowlingTest.new()
    print(test_node.get_test_message())
