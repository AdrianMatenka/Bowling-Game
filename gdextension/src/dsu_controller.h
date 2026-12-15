
#pragma once

#include "dsu_client.h"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>

namespace godot {

class DSUController : public RefCounted {
    GDCLASS(DSUController, RefCounted)

private:
    DSUClient client_;

protected:
    static void _bind_methods();

public:
    bool connect_to_phone(const String& ip);
    void disconnect_from_phone();

    void update_data();

    bool is_dsu_connected() const;
    Dictionary get_data() const;
};

}
