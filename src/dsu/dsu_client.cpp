
#include "dsu_client.h"

#include <cstring>
#include <chrono>

bool DSUClient::init(const std::string& ip) {
    close();

    if (!connection_.open(ip, 26760)) {
        return false;
    }

    data_ = {};
    frame_counter_ = 0;
    has_received_packet_ = false;
    last_valid_packet_time_ = std::chrono::steady_clock::now();

    acc_smooth_x_.clear();
    acc_smooth_y_.clear();
    acc_smooth_z_.clear();

    gyro_smooth_pitch_.clear();
    gyro_smooth_roll_.clear();
    gyro_smooth_yaw_.clear();

    return true;
}

void DSUClient::close() {
    connection_.close();
    data_.connected = false;
    has_received_packet_ = false;
}

bool DSUClient::is_connected() const {
    return data_.connected;
}

const DSUData& DSUClient::get_data() const {
    return data_;
}

void DSUClient::send_data_request() {
    std::array<uint8_t, 28> packet{};

    packet[0] = 'D';
    packet[1] = 'S';
    packet[2] = 'U';
    packet[3] = 'C';

    // Protocol version
    packet[4] = 0xE9;
    packet[5] = 0x03;

    // Payload size
    packet[6] = 12;
    packet[7] = 0;

    // Client ID
    packet[12] = 0x78;
    packet[13] = 0x56;
    packet[14] = 0x34;
    packet[15] = 0x12;

    // Data request message type
    const uint32_t message_type = DATA_REQUEST_TYPE;
    std::memcpy(packet.data() + 16, &message_type, sizeof(message_type));

    // CRC field is zero during calculation
    const uint32_t crc = calculate_crc32(
        packet.data(),
        static_cast<int>(packet.size())
    );

    std::memcpy(packet.data() + 8, &crc, sizeof(crc));

    connection_.send(packet.data(), static_cast<int>(packet.size()));
}

float DSUClient::apply_sma(
    std::deque<float>& buffer,
    float value,
    int window_size
) {
    buffer.push_back(value);

    if (static_cast<int>(buffer.size()) > window_size) {
        buffer.pop_front();
    }

    float sum = 0.0f;

    for (float sample : buffer) {
        sum += sample;
    }

    return sum / static_cast<float>(buffer.size());
}

void DSUClient::update() {
    if (!connection_.is_open()) {
        return;
    }

    if (frame_counter_ % REQUEST_INTERVAL == 0) {
        send_data_request();
    }

    ++frame_counter_;

    std::array<uint8_t, 1024> buffer{};

    while (true) {
        const int received = connection_.receive(
            buffer.data(),
            static_cast<int>(buffer.size())
        );

        if (received == 0) {
            break;
        }

        if (received < 0) {
            data_.connected = false;
            break;
        }

        process_packet(buffer.data(), received);
    }

    // UDP sockets do not report a peer disconnect. Treat the controller as
    // offline when no valid DSU response has arrived for the timeout window.
    if (has_received_packet_ && data_.connected) {
        const auto elapsed = std::chrono::steady_clock::now() - last_valid_packet_time_;
        if (elapsed > std::chrono::milliseconds(CONNECTION_TIMEOUT_MS)) {
            data_.connected = false;
        }
    }
}

void DSUClient::process_packet(const uint8_t* packet, int size) {
    if (packet == nullptr || size < MIN_DATA_PACKET_SIZE) {
        return;
    }

    // Check DSU response header
    if (
        packet[0] != 'D' ||
        packet[1] != 'S' ||
        packet[2] != 'U' ||
        packet[3] != 'S'
    ) {
        return;
    }

    // Check message type
    const uint32_t message_type = read_u32(packet + 16);

    if (message_type != DATA_REQUEST_TYPE) {
        return;
    }

    // Validate CRC32
    std::array<uint8_t, 1024> crc_buffer{};
    std::memcpy(crc_buffer.data(), packet, size);

    const uint32_t received_crc = read_u32(packet + 8);

    std::memset(crc_buffer.data() + 8, 0, 4);

    const uint32_t calculated_crc = calculate_crc32(
        crc_buffer.data(),
        size
    );

    if (received_crc != calculated_crc) {
        return;
    }

    data_.connected = true;
    has_received_packet_ = true;
    last_valid_packet_time_ = std::chrono::steady_clock::now();

    // D-pad and system buttons
    data_.dpad_up    = (packet[36] & 0x10) != 0;
    data_.dpad_down  = (packet[36] & 0x40) != 0;
    data_.dpad_right = (packet[36] & 0x20) != 0;
    data_.dpad_left  = (packet[36] & 0x80) != 0;

    data_.button_plus  = (packet[36] & 0x08) != 0;
    data_.button_minus = (packet[36] & 0x01) != 0;

    data_.button_a = (packet[37] & 0x40) != 0;
    data_.button_b = (packet[37] & 0x80) != 0;
    data_.button_two = (packet[37] & 0x20) != 0;
    data_.button_one = (packet[37] & 0x10) != 0;

    data_.button_home = (packet[38] & 0x01) != 0;

    // Accelerometer
    const float raw_acc_x = read_float(packet + 76);
    const float raw_acc_y = read_float(packet + 80);
    const float raw_acc_z = read_float(packet + 84);

    data_.acc_x = apply_sma(acc_smooth_x_, raw_acc_x, ACCEL_SMA_WINDOW_SIZE);
    data_.acc_y = apply_sma(acc_smooth_y_, raw_acc_y, ACCEL_SMA_WINDOW_SIZE);
    data_.acc_z = apply_sma(acc_smooth_z_, raw_acc_z, ACCEL_SMA_WINDOW_SIZE);

    // Gyroscope
    const float raw_gyro_x = read_float(packet + 88);
    const float raw_gyro_y = read_float(packet + 92);
    const float raw_gyro_z = read_float(packet + 96);

    data_.gyro_pitch = apply_sma(gyro_smooth_pitch_, raw_gyro_x, GYRO_SMA_WINDOW_SIZE);
    data_.gyro_roll = apply_sma(gyro_smooth_roll_, raw_gyro_y, GYRO_SMA_WINDOW_SIZE);
    data_.gyro_yaw = apply_sma(gyro_smooth_yaw_, raw_gyro_z, GYRO_SMA_WINDOW_SIZE);
}

uint32_t DSUClient::calculate_crc32(const uint8_t* data, int size) {
    uint32_t crc = 0xFFFFFFFF;

    for (int i = 0; i < size; ++i) {
        crc ^= data[i];

        for (int bit = 0; bit < 8; ++bit) {
            if (crc & 1) {
                crc = (crc >> 1) ^ 0xEDB88320;
            } else {
                crc >>= 1;
            }
        }
    }

    return ~crc;
}

uint16_t DSUClient::read_u16(const uint8_t* data) {
    return static_cast<uint16_t>(data[0])
        | (static_cast<uint16_t>(data[1]) << 8);
}

uint32_t DSUClient::read_u32(const uint8_t* data) {
    return static_cast<uint32_t>(data[0])
        | (static_cast<uint32_t>(data[1]) << 8)
        | (static_cast<uint32_t>(data[2]) << 16)
        | (static_cast<uint32_t>(data[3]) << 24);
}

float DSUClient::read_float(const uint8_t* data) {
    float value = 0.0f;
    std::memcpy(&value, data, sizeof(value));
    return value;
}
