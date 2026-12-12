//
// Created by Sijia on 2024/11/11.
//

#include "sijia_invoke_bridge.h"
#include "sijia_message_loop.h"
#include "sijia_napi_util.h"
#include "sijia_invoke_log.h"

#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <limits>
#include <map>
#include <memory>
#include <mutex>
#include <vector>

#define DECLARE_NAPI_FUNCTION(name, func) \
    { (name), nullptr, (func), nullptr, nullptr, nullptr, napi_default, nullptr }

namespace sijia_invoke_bridge {
    namespace {
        struct BridgeState {
            napi_env env = nullptr;
            // 引用、closing 及 cleanup_context 只在该 env 的 owner 线程访问。
            std::vector<napi_ref> objects;
            bool closing = false;
            std::shared_ptr<sijia_message_loop::SijiaMessageLoop> message_loop;
            std::shared_ptr<BridgeState> *cleanup_context = nullptr;
        };

        std::mutex bridges_mutex;
        std::map<napi_env, std::shared_ptr<BridgeState>> bridges;

        void OnEnvCleanup(void *data);

        bool CloseBridge(const std::shared_ptr<BridgeState> &bridge) {
            if (bridge->closing) {
                return true;
            }
            bridge->closing = true;
            {
                std::lock_guard<std::mutex> lock(bridges_mutex);
                auto entry = bridges.find(bridge->env);
                if (entry != bridges.end() && entry->second == bridge) {
                    bridges.erase(entry);
                }
            }
            // 先取消请求：ArkTS invoke 内重入 detach 时，工作线程可以立即结束等待。
            if (bridge->message_loop != nullptr) {
                bridge->message_loop->close();
            }
            bool success = true;
            for (auto reference : bridge->objects) {
                napi_status status = napi_delete_reference(bridge->env, reference);
                if (status != napi_ok) {
                    LogE("sijia_invoke_bridge:: close(), napi_delete_reference failed: %{public}d", status);
                    success = false;
                }
            }
            bridge->objects.clear();
            if (bridge->cleanup_context != nullptr) {
                napi_status status = napi_remove_env_cleanup_hook(bridge->env, OnEnvCleanup, bridge->cleanup_context);
                if (status == napi_ok) {
                    delete bridge->cleanup_context;
                    bridge->cleanup_context = nullptr;
                } else {
                    // 移除失败时保留上下文，避免环境退出后使用悬空指针。
                    LogE("sijia_invoke_bridge:: close(), remove cleanup hook failed: %{public}d", status);
                    success = false;
                }
            }
            return success;
        }

        void OnEnvCleanup(void *data) {
            std::unique_ptr<std::shared_ptr<BridgeState>> context(
                static_cast<std::shared_ptr<BridgeState> *>(data));
            auto bridge = *context;
            bridge->cleanup_context = nullptr;
            CloseBridge(bridge);
        }

        class HandleScope {
        public:
            explicit HandleScope(napi_env env) : env_(env) {
                napi_status status = napi_open_handle_scope(env_, &scope_);
                if (status != napi_ok) {
                    scope_ = nullptr;
                    LogE("sijia_invoke_bridge:: invoke(), open handle scope failed: %{public}d", status);
                }
            }
            ~HandleScope() {
                if (scope_ != nullptr) {
                    // FFI 无法把 ArkTS 异常传过 Dart 栈；清理本次异常后允许后续请求继续。
                    bool pending = false;
                    napi_status status = napi_is_exception_pending(env_, &pending);
                    if (status != napi_ok) {
                        LogE("sijia_invoke_bridge:: invoke(), check pending exception failed: %{public}d", status);
                    } else if (pending) {
                        napi_value exception = nullptr;
                        status = napi_get_and_clear_last_exception(env_, &exception);
                        LogE("sijia_invoke_bridge:: invoke(), ArkTS exception cleared, status=%{public}d", status);
                    }
                    status = napi_close_handle_scope(env_, scope_);
                    if (status != napi_ok) {
                        LogE("sijia_invoke_bridge:: invoke(), close handle scope failed: %{public}d", status);
                    }
                }
            }
            bool valid() const { return scope_ != nullptr; }
        private:
            napi_env env_;
            napi_handle_scope scope_ = nullptr;
        };

        unsigned char *InvokeBridge(const std::shared_ptr<BridgeState> &bridge, const std::string &channel,
                                    const std::vector<unsigned char> &data) {
            if (bridge->closing || bridge->objects.empty()) {
                return nullptr;
            }
            HandleScope scope(bridge->env);
            if (!scope.valid()) {
                return nullptr;
            }
            napi_value argv[2] = {sijia::napi::NapiCreateString(bridge->env, channel.c_str()), nullptr};
            if (argv[0] == nullptr) {
                return nullptr;
            }
            argv[1] = sijia::napi::NapiCreateArrayBuffer(bridge->env, data.data(), data.size());
            if (argv[1] == nullptr) {
                return nullptr;
            }
            // 每次执行时选择仍然附着的对象，排队请求不保存可能已删除的 napi_ref。
            napi_value value = sijia::napi::NapiInvokeJsMethod(bridge->env, bridge->objects.back(), "invoke", 2, argv);
            if (bridge->closing || value == nullptr) {
                return nullptr;
            }
            void *buffer = nullptr;
            size_t length = 0;
            if (sijia::napi::NapiGetArrayBuffer(bridge->env, value, &buffer, &length) != 0 || length < 4 ||
                length - 4 > std::numeric_limits<uint32_t>::max()) {
                return nullptr;
            }
            auto *bytes = static_cast<unsigned char *>(buffer);
            uint32_t encoded_length = static_cast<uint32_t>(bytes[0]) |
                                      (static_cast<uint32_t>(bytes[1]) << 8) |
                                      (static_cast<uint32_t>(bytes[2]) << 16) |
                                      (static_cast<uint32_t>(bytes[3]) << 24);
            if (encoded_length != length - 4) {
                LogE("sijia_invoke_bridge:: invoke(), invalid response length");
                return nullptr;
            }
            // ArkTS ArrayBuffer 只在当前作用域有效，FFI 结果必须拥有独立内存。
            auto *result = static_cast<unsigned char *>(malloc(length));
            if (result != nullptr) {
                memcpy(result, bytes, length);
            }
            return result;
        }

        bool GetObjectArgument(napi_env env, napi_callback_info info, napi_value *object) {
            size_t argc = 1;
            napi_status status = napi_get_cb_info(env, info, &argc, object, nullptr, nullptr);
            if (status != napi_ok || argc != 1 || *object == nullptr) {
                LogE("sijia_invoke_bridge:: lifecycle(), invalid object argument, status=%{public}d", status);
                return false;
            }
            napi_valuetype type;
            status = napi_typeof(env, *object, &type);
            return status == napi_ok && type == napi_object;
        }

        bool MatchesObject(napi_env env, napi_ref reference, napi_value object, bool *matches) {
            napi_value attached = nullptr;
            napi_status status = napi_get_reference_value(env, reference, &attached);
            if (status == napi_ok && attached != nullptr) {
                status = napi_strict_equals(env, attached, object, matches);
                if (status == napi_ok) {
                    return true;
                }
            }
            LogE("sijia_invoke_bridge:: lifecycle(), compare object failed: %{public}d", status);
            return false;
        }

        std::shared_ptr<BridgeState> FindBridge(napi_env env) {
            std::lock_guard<std::mutex> lock(bridges_mutex);
            auto entry = bridges.find(env);
            return entry == bridges.end() ? nullptr : entry->second;
        }
    } // namespace

    napi_value NativeOnAttached(napi_env env, napi_callback_info info) {
        napi_value object = nullptr;
        if (!GetObjectArgument(env, info, &object)) {
            return sijia::napi::NapiCreateInt64(env, -1);
        }
        auto bridge = FindBridge(env);
        if (bridge != nullptr) {
            if (!bridge->message_loop->isOwnerThread()) {
                return sijia::napi::NapiCreateInt64(env, -1);
            }
            for (auto reference : bridge->objects) {
                bool matches = false;
                if (!MatchesObject(env, reference, object, &matches)) {
                    return sijia::napi::NapiCreateInt64(env, -1);
                }
                if (matches) {
                    return sijia::napi::NapiCreateInt64(env, 0);
                }
            }
        }
        bool fresh = bridge == nullptr;
        napi_ref reference = nullptr;
        napi_status status = napi_create_reference(env, object, 1, &reference);
        if (status != napi_ok) {
            LogE("sijia_invoke_bridge:: attached(), create reference failed: %{public}d", status);
            return sijia::napi::NapiCreateInt64(env, -1);
        }
        try {
            if (fresh) {
                bridge = std::make_shared<BridgeState>();
                bridge->env = env;
            }
            bridge->objects.push_back(reference);
            reference = nullptr;
            if (fresh) {
                uv_loop_t *platform_loop = nullptr;
                status = napi_get_uv_event_loop(env, &platform_loop);
                if (status != napi_ok || platform_loop == nullptr) {
                    LogE("sijia_invoke_bridge:: attached(), get event loop failed: %{public}d", status);
                    CloseBridge(bridge);
                    return sijia::napi::NapiCreateInt64(env, -1);
                }
                std::weak_ptr<BridgeState> weak_bridge = bridge;
                bridge->message_loop = std::make_shared<sijia_message_loop::SijiaMessageLoop>(
                    platform_loop, [weak_bridge](const std::string &channel, const std::vector<unsigned char> &data) {
                        auto active = weak_bridge.lock();
                        return active == nullptr ? nullptr : InvokeBridge(active, channel, data);
                    });
                if (!bridge->message_loop->isOpen()) {
                    CloseBridge(bridge);
                    return sijia::napi::NapiCreateInt64(env, -1);
                }
                auto *context = new std::shared_ptr<BridgeState>(bridge);
                status = napi_add_env_cleanup_hook(env, OnEnvCleanup, context);
                if (status != napi_ok) {
                    delete context;
                    LogE("sijia_invoke_bridge:: attached(), add cleanup hook failed: %{public}d", status);
                    CloseBridge(bridge);
                    return sijia::napi::NapiCreateInt64(env, -1);
                }
                bridge->cleanup_context = context;
                std::lock_guard<std::mutex> lock(bridges_mutex);
                bridges.emplace(env, bridge);
            }
        } catch (...) {
            if (reference != nullptr) {
                status = napi_delete_reference(env, reference);
                if (status != napi_ok) {
                    LogE("sijia_invoke_bridge:: attached(), delete reference failed: %{public}d", status);
                }
            }
            if (fresh && bridge != nullptr) {
                CloseBridge(bridge);
            }
            return sijia::napi::NapiCreateInt64(env, -1);
        }
        return sijia::napi::NapiCreateInt64(env, 0);
    }

    napi_value NativeOnDetached(napi_env env, napi_callback_info info) {
        napi_value object = nullptr;
        if (!GetObjectArgument(env, info, &object)) {
            return sijia::napi::NapiCreateInt64(env, -1);
        }
        auto bridge = FindBridge(env);
        if (bridge == nullptr) {
            return sijia::napi::NapiCreateInt64(env, 0);
        }
        if (!bridge->message_loop->isOwnerThread()) {
            return sijia::napi::NapiCreateInt64(env, -1);
        }
        for (auto entry = bridge->objects.begin(); entry != bridge->objects.end(); ++entry) {
            bool matches = false;
            if (!MatchesObject(env, *entry, object, &matches)) {
                return sijia::napi::NapiCreateInt64(env, -1);
            }
            if (matches) {
                napi_status status = napi_delete_reference(env, *entry);
                if (status != napi_ok) {
                    LogE("sijia_invoke_bridge:: detached(), delete reference failed: %{public}d", status);
                    return sijia::napi::NapiCreateInt64(env, -1);
                }
                bridge->objects.erase(entry);
                // 同一 env 可有多个 engine：只删除当前对象，最后一个离开时才关闭桥接。
                bool success = !bridge->objects.empty() || CloseBridge(bridge);
                return sijia::napi::NapiCreateInt64(env, success ? 0 : -1);
            }
        }
        return sijia::napi::NapiCreateInt64(env, 0);
    }

    unsigned char *SendMessageToHarmony(char *channel, unsigned char *encodedMethodCall) {
        if (channel == nullptr || encodedMethodCall == nullptr) {
            return nullptr;
        }
        std::shared_ptr<sijia_message_loop::SijiaMessageLoop> loop;
        {
            std::lock_guard<std::mutex> lock(bridges_mutex);
            for (const auto &entry : bridges) {
                if (entry.second->message_loop->isOwnerThread()) {
                    if (loop != nullptr) {
                        // 多个 env 共用线程时，现有 FFI ABI 无法确定目标，不能混用引用。
                        return nullptr;
                    }
                    loop = entry.second->message_loop;
                }
            }
            if (loop == nullptr && bridges.size() == 1) {
                loop = bridges.begin()->second->message_loop;
            }
        }
        // 工作线程仅允许唯一的 bridge，所有 NAPI 调用仍在该 bridge 的 owner 上执行。
        return loop == nullptr ? nullptr : loop->sendV2(channel, encodedMethodCall);
    }
} // namespace sijia_invoke_bridge

static napi_value NapiInit(napi_env env, napi_value exports) {
    napi_property_descriptor desc[] = {
        DECLARE_NAPI_FUNCTION("napiOnAttached", sijia_invoke_bridge::NativeOnAttached),
        DECLARE_NAPI_FUNCTION("napiOnDetached", sijia_invoke_bridge::NativeOnDetached),
    };
    napi_status status = napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    if (status != napi_ok) {
        LogE("sijia_invoke_bridge:: init(), define properties failed: %{public}d", status);
        return nullptr;
    }
    return exports;
}

static napi_module SijiaInvokeModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = NapiInit,
    .nm_modname = "sijia_invoke",
    .nm_priv = nullptr,
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterModule(void) {
    napi_module_register(&SijiaInvokeModule);
}
