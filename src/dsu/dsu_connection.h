
#pragma once

#include <cstdint>
#include <string>

#include <winsock2.h>
#include <ws2tcpip.h>

class DSUConnection {
public:
    DSUConnection() = default;
    ~DSUConnection();

    DSUConnection(const DSUConnection&) = delete;
    DSUConnection& operator=(const DSUConnection&) = delete;

    bool open(const std::string& ip, uint16_t port = 26760);
    void close();

    bool is_open() const;

    bool send(const uint8_t* data, int size);

    // Returns:
    // > 0 : number of received bytes
    //   0 : no data available
    //  -1 : socket error
    int receive(uint8_t* buffer, int buffer_size);

private:
    SOCKET socket_ = INVALID_SOCKET;
    sockaddr_in remote_address_{};
    bool winsock_started_ = false;
};
