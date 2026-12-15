
#include "dsu_controller.h"

#include <godot_cpp/core/class_db.hpp>

using namespace godot;

void DSUController::_bind_methods() {
    ClassDB::bind_method(
        D_METHOD("connect_to_phone", "ip"),
        &DSUController::connect_to_phone
    );

    ClassDB::bind_method(
        D_METHOD("disconnect_from_phone"),
        &DSUController::disconnect_from_phone
    );

    ClassDB::bind_method(
        D_METHOD("update_data"),
        &DSUController::update_data
    );

    ClassDB::bind_method(
        D_METHOD("is_dsu_connected"),
        &DSUController::is_dsu_connected
    );

    ClassDB::bind_method(
        D_METHOD("get_data"),
        &DSUController::get_data
    );
}

bool DSUController::connect_to_phone(const String& ip) {
    CharString utf8_ip = ip.utf8();
    return client_.init(std::string(utf8_ip.get_data()));
}

void DSUController::disconnect_from_phone() {
    client_.close();
}

void DSUController::update_data() {
    client_.update();
}

bool DSUController::is_dsu_connected() const {
    return client_.is_connected();
}

Dictionary DSUController::get_data() const {
    const DSUData& data = client_.get_data();

    Dictionary result;

    result["connected"] = data.connected;

    // Buttons
    result["button_a"] = data.button_a;
    result["button_b"] = data.button_b;
    result["button_plus"] = data.button_plus;
    result["button_minus"] = data.button_minus;
    result["button_home"] = data.button_home;
    result["button_one"] = data.button_one;
    result["button_two"] = data.button_two;

    // D-pad
    result["dpad_up"] = data.dpad_up;
    result["dpad_down"] = data.dpad_down;
    result["dpad_left"] = data.dpad_left;
    result["dpad_right"] = data.dpad_right;

    // Accelerometer
    result["acc_x"] = data.acc_x;
    result["acc_y"] = data.acc_y;
    result["acc_z"] = data.acc_z;

    // Gyroscope
    result["gyro_pitch"] = data.gyro_pitch;
    result["gyro_roll"] = data.gyro_roll;
    result["gyro_yaw"] = data.gyro_yaw;

    return result;
}
