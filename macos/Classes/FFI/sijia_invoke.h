#ifndef SIJIA_INVOKE_H
#define SIJIA_INVOKE_H

#include <stdint.h>

#if _WIN32
#define FFI_PLUGIN_EXPORT __declspec(dllexport)
#else
#define FFI_PLUGIN_EXPORT
#endif

#ifdef __cplusplus
extern "C" {
#endif

// Request and response packets start with a uint32 little-endian payload length.
// Inputs must contain the full declared request. The returned packet is borrowed:
// copy it before the next call on the same thread or that thread exits; do not free it.
// Other threads and autorelease-pool drains do not invalidate it.
// NULL indicates invalid input/size or allocation failure.
FFI_PLUGIN_EXPORT uint8_t *send_message_to_platform(char *channel, uint8_t *data);

#ifdef __cplusplus
}
#endif

#endif
