
#include "dsu_connection.h"

DSUConnection::~DSUConnection() {
    close();
}

bool DSUConnection::open(const std::string& ip, uint16_t port) {
    close();

    WSADATA wsa_data{};

    if (WSAStartup(MAKEWORD(2, 2), &wsa_data) != 0) {
        return false;
    }

    winsock_started_ = true;

    socket_ = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);

    if (socket_ == INVALID_SOCKET) {
        close();
        return false;
    }

    // Non-blocking socket
    u_long mode = 1;

    if (ioctlsocket(socket_, FIONBIO, &mode) == SOCKET_ERROR) {
        close();
        return false;
    }

    // Bind to any available local port
    sockaddr_in local_address{};

    local_address.sin_family = AF_INET;
    local_address.sin_addr.s_addr = INADDR_ANY;
    local_address.sin_port = htons(0);

    if (bind(
        socket_,
        reinterpret_cast<sockaddr*>(&local_address),
        sizeof(local_address)
    ) == SOCKET_ERROR) {
        close();
        return false;
    }

    // Configure remote phone address
    remote_address_ = {};

    remote_address_.sin_family = AF_INET;
    remote_address_.sin_port = htons(port);

    if (inet_pton(
        AF_INET,
        ip.c_str(),
        &remote_address_.sin_addr
    ) != 1) {
        close();
        return false;
    }

    return true;
}

void DSUConnection::close() {
    if (socket_ != INVALID_SOCKET) {
        closesocket(socket_);
        socket_ = INVALID_SOCKET;
    }

    if (winsock_started_) {
        WSACleanup();
        winsock_started_ = false;
    }
}

bool DSUConnection::is_open() const {
    return socket_ != INVALID_SOCKET;
}

bool DSUConnection::send(const uint8_t* data, int size) {
    if (!is_open() || data == nullptr || size <= 0) {
        return false;
    }

    int result = sendto(
        socket_,
        reinterpret_cast<const char*>(data),
        size,
        0,
        reinterpret_cast<const sockaddr*>(&remote_address_),
        sizeof(remote_address_)
    );

    return result == size;
}

int DSUConnection::receive(uint8_t* buffer, int buffer_size) {
    if (!is_open() || buffer == nullptr || buffer_size <= 0) {
        return -1;
    }

    sockaddr_in sender{};
    int sender_size = sizeof(sender);

    int result = recvfrom(
        socket_,
        reinterpret_cast<char*>(buffer),
        buffer_size,
        0,
        reinterpret_cast<sockaddr*>(&sender),
        &sender_size
    );

    if (result == SOCKET_ERROR) {
        int error = WSAGetLastError();

        if (error == WSAEWOULDBLOCK) {
            return 0;
        }

        return -1;
    }

    return result;
}
