
#include "bowling_test.h"

using namespace godot;

void BowlingTest::_bind_methods() {
    ClassDB::bind_method(
        D_METHOD("get_test_message"),
        &BowlingTest::get_test_message
    );
}

String BowlingTest::get_test_message() const {
    return "Hello from Bowling C++!";
}
