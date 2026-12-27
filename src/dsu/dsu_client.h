
#pragma once

#include "dsu_connection.h"

#include <array>
#include <cstdint>
#include <chrono>
#include <deque>
#include <string>

struct DSUData {
    bool connected = false;

    bool button_a = false;
    bool button_b = false;
    bool button_plus = false;
    bool button_minus = false;
    bool button_home = false;
    bool button_one = false;
    bool button_two = false;

    bool dpad_right = false;
    bool dpad_left = false;
    bool dpad_up = false;
    bool dpad_down = false;

    float acc_x = 0.0f;
    float acc_y = 0.0f;
    float acc_z = 0.0f;

    float gyro_pitch = 0.0f;
    float gyro_roll = 0.0f;
    float gyro_yaw = 0.0f;
};

class DSUClient {
public:
    DSUClient() = default;
    ~DSUClient() = default;

    bool init(const std::string& ip);
    void close();

    void update();

    bool is_connected() const;
    const DSUData& get_data() const;

private:
    static constexpr uint32_t CLIENT_ID = 0x12345678;
    static constexpr uint32_t DATA_REQUEST_TYPE = 0x100002;
    static constexpr int ACCEL_SMA_WINDOW_SIZE = 20;
    static constexpr int GYRO_SMA_WINDOW_SIZE = 5;
    static constexpr int REQUEST_INTERVAL = 15;
    static constexpr int CONNECTION_TIMEOUT_MS = 2500;
    static constexpr int MIN_DATA_PACKET_SIZE = 100;

    DSUConnection connection_;
    DSUData data_{};

    int frame_counter_ = 0;
    std::chrono::steady_clock::time_point last_valid_packet_time_{};
    bool has_received_packet_ = false;

    std::deque<float> acc_smooth_x_;
    std::deque<float> acc_smooth_y_;
    std::deque<float> acc_smooth_z_;

    std::deque<float> gyro_smooth_pitch_;
    std::deque<float> gyro_smooth_roll_;
    std::deque<float> gyro_smooth_yaw_;

    void send_data_request();
    void process_packet(const uint8_t* packet, int size);

    float apply_sma(std::deque<float>& buffer, float value, int window_size);

    static uint32_t calculate_crc32(const uint8_t* data, int size);
    static uint16_t read_u16(const uint8_t* data);
    static uint32_t read_u32(const uint8_t* data);
    static float read_float(const uint8_t* data);
};
