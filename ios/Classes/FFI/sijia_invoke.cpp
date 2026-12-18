#include "sijia_invoke.h"
#include "SJInvokeOC.h"

#include <cstring>
#include <limits>

extern "C" FFI_PLUGIN_EXPORT uint8_t *send_message_to_platform(char *channel, uint8_t *data)
{
    if (channel == NULL || data == NULL)
    {
        return NULL;
    }

    const size_t channelLength = std::strlen(channel);
    if (channelLength > static_cast<size_t>(std::numeric_limits<int64_t>::max()))
    {
        return NULL;
    }
    const uint32_t dataLength = static_cast<uint32_t>(data[0]) |
                                (static_cast<uint32_t>(data[1]) << 8) |
                                (static_cast<uint32_t>(data[2]) << 16) |
                                (static_cast<uint32_t>(data[3]) << 24);
    return sijia_invoke_onMethodCall(channel, static_cast<int64_t>(channelLength), data + 4, static_cast<int64_t>(dataLength));
}
