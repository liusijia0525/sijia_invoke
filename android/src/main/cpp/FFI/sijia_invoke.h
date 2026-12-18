#ifndef ANDROID_SIJIA_INVOKE_H
#define ANDROID_SIJIA_INVOKE_H

#include <stdint.h>

#if _WIN32
#define FFI_PLUGIN_EXPORT __declspec(dllexport)
#else
#define FFI_PLUGIN_EXPORT __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

// Packets begin with a four-byte little-endian payload length.
// Android responses are independent malloc buffers; the caller must free them.
FFI_PLUGIN_EXPORT uint8_t *send_message_to_platform(char *channel, uint8_t *data);

#ifdef __cplusplus
}
#endif

#endif // ANDROID_SIJIA_INVOKE_H
