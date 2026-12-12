//
// Created by Sijia on 2024/11/11.
//

#ifndef HARMONY_SIJIA_INVOKE_BRIDGE_H
#define HARMONY_SIJIA_INVOKE_BRIDGE_H

namespace sijia_invoke_bridge {
    // 返回独立的 malloc 缓冲区，由 Dart 在复制结果后释放。
    unsigned char *SendMessageToHarmony(char *channel, unsigned char *encodedMethodCall);
} // namespace sijia_invoke_bridge

#endif // HARMONY_SIJIA_INVOKE_BRIDGE_H
