#include "sijia_invoke.h"
#include "sijia_invoke_bridge.h"

extern "C" FFI_PLUGIN_EXPORT uint8_t *send_message_to_platform(char *channel, uint8_t *data) {
    return sijia_invoke_bridge::send_message_to_java(channel, data);
}
