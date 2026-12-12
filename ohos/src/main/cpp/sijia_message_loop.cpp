//
// Created by Sijia on 2024/11/11.
//

#include "sijia_message_loop.h"
#include "sijia_invoke_log.h"

#include <algorithm>
#include <condition_variable>
#include <cstdint>
#include <cstdlib>
#include <deque>
#include <mutex>
#include <utility>

namespace sijia_message_loop {
    struct SijiaMessageLoop::State {
        struct Request {
            std::string channel;
            std::vector<unsigned char> data;
            std::mutex mutex;
            std::condition_variable condition;
            bool complete = false;
            unsigned char *result = nullptr;

            ~Request() { free(result); }

            void finish(unsigned char *value) {
                std::lock_guard<std::mutex> lock(mutex);
                if (complete) {
                    // detach 可在 ArkTS 回调内重入；取消后产生的结果不能再交给调用者。
                    free(value);
                    return;
                }
                result = value;
                complete = true;
                condition.notify_all();
            }

            unsigned char *wait() {
                std::unique_lock<std::mutex> lock(mutex);
                condition.wait(lock, [this] { return complete; });
                auto *value = result;
                result = nullptr;
                return value;
            }
        };

        struct AsyncHandle {
            uv_async_t handle{};
            // uv_close 是异步的：句柄及状态一直保留到关闭回调结束。
            std::shared_ptr<State> state;
        };

        uv_thread_t owner = uv_thread_self();
        std::mutex mutex;
        bool closing = false;
        bool close_started = false;
        AsyncHandle *async = nullptr;
        std::deque<std::shared_ptr<Request>> queue;
        std::vector<std::shared_ptr<Request>> outstanding;
        Invoke invoke;

        bool isOwner() const {
            uv_thread_t current = uv_thread_self();
            return uv_thread_equal(&owner, &current) != 0;
        }

        static void onClose(uv_handle_t *handle) {
            auto *async = static_cast<AsyncHandle *>(handle->data);
            {
                std::lock_guard<std::mutex> lock(async->state->mutex);
                async->state->async = nullptr;
            }
            delete async;
        }

        static void closeState(const std::shared_ptr<State> &state) {
            std::vector<std::shared_ptr<Request>> canceled;
            AsyncHandle *handle_to_close = nullptr;
            {
                std::lock_guard<std::mutex> lock(state->mutex);
                state->closing = true;
                canceled.swap(state->outstanding);
                state->queue.clear();
                if (state->async != nullptr && !state->close_started) {
                    if (state->isOwner()) {
                        state->close_started = true;
                        handle_to_close = state->async;
                    } else {
                        // uv_close 也必须回到 owner 线程执行。
                        int status = uv_async_send(&state->async->handle);
                        if (status != 0) {
                            LogE("sijia_message_loop:: close(), uv_async_send failed: %{public}d", status);
                        }
                    }
                }
            }
            for (const auto &request : canceled) {
                request->finish(nullptr);
            }
            if (handle_to_close != nullptr) {
                uv_close(reinterpret_cast<uv_handle_t *>(&handle_to_close->handle), onClose);
            }
        }

        static void execute(const std::shared_ptr<State> &state, const std::shared_ptr<Request> &request) {
            unsigned char *result = nullptr;
            try {
                result = state->invoke(request->channel, request->data);
            } catch (...) {
                LogE("sijia_message_loop:: execute(), dispatch failed");
            }
            // 回调期间允许 close()，request 的共享所有权保证输入副本仍然有效。
            request->finish(result);
            std::lock_guard<std::mutex> lock(state->mutex);
            auto &pending = state->outstanding;
            pending.erase(std::remove(pending.begin(), pending.end(), request), pending.end());
        }

        static void onAsync(uv_async_t *handle) {
            auto state = static_cast<AsyncHandle *>(handle->data)->state;
            // 持续入队时也定期归还 owner 事件循环，避免饿死定时器、UI 和关闭回调。
            constexpr uint32_t max_batch_size = 64;
            constexpr uint64_t max_batch_time_ns = 2 * 1000 * 1000;
            const uint64_t started = uv_hrtime();
            uint32_t processed = 0;
            for (;;) {
                std::shared_ptr<Request> request;
                bool closing;
                {
                    std::lock_guard<std::mutex> lock(state->mutex);
                    closing = state->closing;
                    if (!closing && !state->queue.empty()) {
                        if (processed >= max_batch_size ||
                            (processed != 0 && uv_hrtime() - started >= max_batch_time_ns)) {
                            // 和入队、close() 共用锁；剩余请求保持 FIFO，空队列后的新请求自行唤醒。
                            int status = uv_async_send(handle);
                            if (status == 0) {
                                return;
                            }
                            LogE("sijia_message_loop:: onAsync(), uv_async_send failed: %{public}d", status);
                            // 重调度失败不能留下永远等待的调用者。
                            state->closing = closing = true;
                        } else {
                            request = state->queue.front();
                            state->queue.pop_front();
                        }
                    }
                }
                if (closing) {
                    closeState(state);
                    return;
                }
                if (request == nullptr) {
                    return;
                }
                execute(state, request);
                ++processed;
            }
        }
    };

    SijiaMessageLoop::SijiaMessageLoop(uv_loop_t *platform_loop, Invoke invoke)
        : state_(std::make_shared<State>()) {
        state_->invoke = std::move(invoke);
        auto *async = new State::AsyncHandle();
        if (platform_loop == nullptr || !state_->invoke) {
            delete async;
            state_->closing = true;
            return;
        }
        int status = uv_async_init(platform_loop, &async->handle, State::onAsync);
        if (status != 0) {
            LogE("sijia_message_loop:: init(), uv_async_init failed: %{public}d", status);
            delete async;
            state_->closing = true;
            return;
        }
        async->state = state_;
        async->handle.data = async;
        state_->async = async;
    }

    SijiaMessageLoop::~SijiaMessageLoop() { close(); }

    bool SijiaMessageLoop::isOpen() const {
        std::lock_guard<std::mutex> lock(state_->mutex);
        return !state_->closing && state_->async != nullptr;
    }

    bool SijiaMessageLoop::isOwnerThread() const { return state_->isOwner(); }

    void SijiaMessageLoop::close() { State::closeState(state_); }

    unsigned char *SijiaMessageLoop::sendV2(const char *channel, const unsigned char *method_call_data) {
        if (channel == nullptr || method_call_data == nullptr) {
            return nullptr;
        }
        auto state = state_;
        std::shared_ptr<State::Request> request;
        bool owner = state->isOwner();
        try {
            request = std::make_shared<State::Request>();
            request->channel = channel;
            uint32_t length = static_cast<uint32_t>(method_call_data[0]) |
                              (static_cast<uint32_t>(method_call_data[1]) << 8) |
                              (static_cast<uint32_t>(method_call_data[2]) << 16) |
                              (static_cast<uint32_t>(method_call_data[3]) << 24);
            request->data.assign(method_call_data + 4, method_call_data + 4 + length);
            std::lock_guard<std::mutex> lock(state->mutex);
            if (state->closing || state->async == nullptr) {
                return nullptr;
            }
            state->outstanding.push_back(request);
            if (!owner) {
                state->queue.push_back(request);
                // 和 close() 共用锁，避免向已经开始关闭的句柄发送通知。
                int status = uv_async_send(&state->async->handle);
                if (status != 0) {
                    LogE("sijia_message_loop:: sendV2(), uv_async_send failed: %{public}d", status);
                    state->queue.pop_back();
                    state->outstanding.pop_back();
                    return nullptr;
                }
            }
        } catch (...) {
            LogE("sijia_message_loop:: sendV2(), request allocation failed");
            if (request != nullptr) {
                std::lock_guard<std::mutex> lock(state->mutex);
                auto &pending = state->outstanding;
                pending.erase(std::remove(pending.begin(), pending.end(), request), pending.end());
            }
            return nullptr;
        }
        if (owner) {
            // owner 不能阻塞自己的事件循环，直接调用并同步返回。
            State::execute(state, request);
        }
        return request->wait();
    }
} // namespace sijia_message_loop
