//
// Created by Sijia on 2024/11/11.
//

#include "sijia_invoke.h"
#include "sijia_invoke_log.h"
#include "sijia_invoke_bridge.h"

extern "C" __attribute__((visibility("default"))) __attribute__((used)) 
uint8_t* send_message_to_platform(char *channel, uint8_t *method_call_data) {
    LogI("sijia_invoke:: send_message_to_platform(), channel=%{public}s", channel == nullptr ? "<null>" : channel);
    return sijia_invoke_bridge::SendMessageToHarmony(channel, method_call_data);
}
