#include "sijia_invoke.h"
#include "SJInvokeOC.h"

#include <cstdlib>
#include <cstring>
#include <limits>
#include <memory>

extern "C" FFI_PLUGIN_EXPORT uint8_t *send_message_to_platform(char *channel, uint8_t *data) {
    if (channel == NULL || data == NULL) {
        return NULL;
    }

    const size_t channelLength = std::strlen(channel);
    if (channelLength > static_cast<size_t>(std::numeric_limits<int64_t>::max())) {
        return NULL;
    }
    const uint32_t dataLength = static_cast<uint32_t>(data[0]) |
                               (static_cast<uint32_t>(data[1]) << 8) |
                               (static_cast<uint32_t>(data[2]) << 16) |
                               (static_cast<uint32_t>(data[3]) << 24);

    // Dart's macOS ABI borrows the response and never calls free. Keep one owned
    // packet per calling thread, independent of autorelease pools and other workers.
    // Replacing the packet or exiting the thread releases the previous allocation.
    static thread_local std::unique_ptr<uint8_t, decltype(&std::free)> response(nullptr, &std::free);
    response.reset(sijia_invoke_onMethodCall(channel,
                                           static_cast<int64_t>(channelLength),
                                           data + sizeof(uint32_t),
                                           static_cast<int64_t>(dataLength)));
    return response.get();
}
