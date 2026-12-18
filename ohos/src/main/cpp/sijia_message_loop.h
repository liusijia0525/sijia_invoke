//
// Created by Sijia on 2024/11/11.
//

#ifndef HARMONY_SIJIA_MESSAGE_LOOP_H_
#define HARMONY_SIJIA_MESSAGE_LOOP_H_

#include <uv.h>
#include <functional>
#include <memory>
#include <string>
#include <vector>

namespace sijia_message_loop {
    // 所有 NAPI 操作都由创建消息循环的线程执行，工作线程只负责复制、入队和等待。
    class SijiaMessageLoop {
    public:
        using Invoke = std::function<unsigned char *(const std::string &, const std::vector<unsigned char> &)>;

        SijiaMessageLoop(uv_loop_t *platform_loop, Invoke invoke);
        ~SijiaMessageLoop();
        SijiaMessageLoop(const SijiaMessageLoop &) = delete;
        SijiaMessageLoop &operator=(const SijiaMessageLoop &) = delete;

        unsigned char *sendV2(const char *channel, const unsigned char *method_call_data);
        bool isOpen() const;
        bool isOwnerThread() const;
        void close();

    private:
        struct State;
        std::shared_ptr<State> state_;
    };
} // namespace sijia_message_loop

#endif // HARMONY_SIJIA_MESSAGE_LOOP_H_
