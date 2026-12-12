//
// Created by Sijia on 2024/4/14.
//

#ifndef ANDROID_SIJIA_INVOKE_BRIDGE_H
#define ANDROID_SIJIA_INVOKE_BRIDGE_H

#include <jni.h>
#include <stdint.h>

namespace sijia_invoke_bridge {
    // Returns a malloc-owned packet. The caller must free the returned buffer.
    uint8_t *send_message_to_java(const char *channel, uint8_t *data);
} // namespace sijia_invoke_bridge

#endif // ANDROID_SIJIA_INVOKE_BRIDGE_H
