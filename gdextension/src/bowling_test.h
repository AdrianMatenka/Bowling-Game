
#pragma once

#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/core/class_db.hpp>

namespace godot {

class BowlingTest : public Node {
    GDCLASS(BowlingTest, Node)

protected:
    static void _bind_methods();

public:
    String get_test_message() const;
};

}
