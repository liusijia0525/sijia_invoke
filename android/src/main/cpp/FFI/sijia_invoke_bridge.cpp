//
// Created by Sijia on 2024/4/14.
//

#include "sijia_invoke_bridge.h"
#include "sijia_invoke_log.h"

#include <climits>
#include <cstdlib>
#include <cstring>
#include <new>
#include <vector>

namespace sijia_invoke_bridge {
    // JavaVM 可跨线程共享，JNIEnv 只能在所属线程使用，因此每次调用都单独获取。
    // 单例使用全局引用持有至库卸载；方法 ID 随该对象的类保持有效，无需单独释放。
    static JavaVM *jvm = nullptr;
    static jobject jni_object = nullptr;
    static jmethodID jni_method = nullptr;

    // 复用已附加线程的 JNIEnv；原生线程尚未附加时，临时附加到 JVM。
    // 析构时只分离本作用域主动附加的线程，保留 Java 调用线程原有的附加状态。
    class ScopedEnv {
    public:
        explicit ScopedEnv(JavaVM *vm) : vm_(vm), env_(nullptr), attached_(false) {
            if (vm_ == nullptr) {
                return;
            }
            jint status = vm_->GetEnv(reinterpret_cast<void **>(&env_), JNI_VERSION_1_6);
            if (status == JNI_EDETACHED) {
                if (vm_->AttachCurrentThread(&env_, nullptr) == JNI_OK) {
                    attached_ = true;
                } else {
                    env_ = nullptr;
                }
            } else if (status != JNI_OK) {
                env_ = nullptr;
            }
        }

        ~ScopedEnv() {
            if (attached_) {
                vm_->DetachCurrentThread();
            }
        }

        ScopedEnv(const ScopedEnv &) = delete;
        ScopedEnv &operator=(const ScopedEnv &) = delete;

        JNIEnv *get() const { return env_; }

    private:
        JavaVM *vm_;
        JNIEnv *env_;
        bool attached_;
    };

    // 局部引用在所有返回路径上自动删除，避免长期运行的原生线程积累 Java 对象引用。
    // 应在 ScopedEnv 之后创建，使这些引用先析构，再分离线程。
    template<typename T>
    class ScopedLocalRef {
    public:
        ScopedLocalRef(JNIEnv *env, T value) : env_(env), value_(value) {}
        ~ScopedLocalRef() {
            if (value_ != nullptr) {
                env_->DeleteLocalRef(value_);
            }
        }

        ScopedLocalRef(const ScopedLocalRef &) = delete;
        ScopedLocalRef &operator=(const ScopedLocalRef &) = delete;

        T get() const { return value_; }

    private:
        JNIEnv *env_;
        T value_;
    };

    // Java 异常无法通过当前 FFI 返回值传给 Dart；记录并清除后，由调用方终止本次操作。
    // 返回 true 表示发生异常，避免带着待处理异常继续调用其他 JNI 接口。
    static bool clear_exception(JNIEnv *env, const char *operation) {
        if (!env->ExceptionCheck()) {
            return false;
        }
        LOGE("sijia_invoke_bridge:: Java exception during %s", operation);
        env->ExceptionClear();
        return true;
    }

    // 请求和响应均以四字节小端无符号长度开头，长度只包含后续编码数据。
    // 逐字节读取避免未对齐访问，移位前统一转成 uint32_t，按无符号 32 位数拼接。
    static uint32_t read_length(const uint8_t *data) {
        return static_cast<uint32_t>(data[0]) |
               (static_cast<uint32_t>(data[1]) << 8U) |
               (static_cast<uint32_t>(data[2]) << 16U) |
               (static_cast<uint32_t>(data[3]) << 24U);
    }

    // Dart 传入标准 UTF-8，而 NewStringUTF 要求 Modified UTF-8；先严格解码为 UTF-16。
    // 当前 ABI 使用以 NUL 结尾的 C 字符串，嵌入 NUL 必须在 Dart 转换边界拒绝。
    static jstring new_string_utf8(JNIEnv *env, const char *text) {
        const size_t byte_length = std::strlen(text);
        std::vector<jchar> utf16;
        // UTF-16 单元数不会多于 UTF-8 字节数；限制容量后，转换过程中无需再次分配。
        if (byte_length > static_cast<size_t>(INT_MAX) || byte_length > utf16.max_size()) {
            LOGE("sijia_invoke_bridge:: channel UTF-8 data is too large");
            return nullptr;
        }

        try {
            utf16.reserve(byte_length);
            const auto *bytes = reinterpret_cast<const uint8_t *>(text);
            size_t offset = 0;
            while (offset < byte_length) {
                const uint8_t first = bytes[offset++];
                uint32_t code_point;
                uint32_t minimum;
                size_t continuation_count;
                if (first < 0x80U) {
                    code_point = first;
                    minimum = 0;
                    continuation_count = 0;
                } else if (first >= 0xC2U && first <= 0xDFU) {
                    code_point = first & 0x1FU;
                    minimum = 0x80U;
                    continuation_count = 1;
                } else if (first >= 0xE0U && first <= 0xEFU) {
                    code_point = first & 0x0FU;
                    minimum = 0x800U;
                    continuation_count = 2;
                } else if (first >= 0xF0U && first <= 0xF4U) {
                    code_point = first & 0x07U;
                    minimum = 0x10000U;
                    continuation_count = 3;
                } else {
                    LOGE("sijia_invoke_bridge:: channel is not valid UTF-8");
                    return nullptr;
                }

                if (continuation_count > byte_length - offset) {
                    LOGE("sijia_invoke_bridge:: channel UTF-8 data is truncated");
                    return nullptr;
                }
                for (size_t index = 0; index < continuation_count; ++index) {
                    const uint8_t continuation = bytes[offset++];
                    if ((continuation & 0xC0U) != 0x80U) {
                        LOGE("sijia_invoke_bridge:: channel is not valid UTF-8");
                        return nullptr;
                    }
                    code_point = (code_point << 6U) | (continuation & 0x3FU);
                }
                // 拒绝过长编码、UTF-16 代理项和超出 Unicode 范围的码点。
                if (code_point < minimum || code_point > 0x10FFFFU ||
                    (code_point >= 0xD800U && code_point <= 0xDFFFU)) {
                    LOGE("sijia_invoke_bridge:: channel is not valid UTF-8");
                    return nullptr;
                }
                if (code_point <= 0xFFFFU) {
                    utf16.push_back(static_cast<jchar>(code_point));
                } else {
                    code_point -= 0x10000U;
                    utf16.push_back(static_cast<jchar>(0xD800U + (code_point >> 10U)));
                    utf16.push_back(static_cast<jchar>(0xDC00U + (code_point & 0x3FFU)));
                }
            }

            // NewString 同步复制 UTF-16 数据；空字符串也提供有效地址。
            const jchar empty = 0;
            return env->NewString(utf16.empty() ? &empty : utf16.data(),
                                  static_cast<jsize>(utf16.size()));
        } catch (const std::bad_alloc &) {
            LOGE("sijia_invoke_bridge:: failed to allocate channel UTF-16 data");
            return nullptr;
        }
    }

    /**
     * 同步调用 SJInvokeJNI.handleMessageFromDart，传递 StandardMethodCodec 编码数据。
     * channel 和完整的请求缓冲区由调用方持有，必须在本次调用期间保持有效。
     * 桥接成功返回含长度头的独立 malloc 缓冲区，由调用方复制结果后 free；失败返回 nullptr。
     */
    uint8_t *send_message_to_java(const char *channel, uint8_t *data) {
        if (channel == nullptr || data == nullptr) {
            return nullptr;
        }
        const uint32_t length = read_length(data);
        if (length > static_cast<uint32_t>(INT_MAX)) {
            LOGE("sijia_invoke_bridge:: request exceeds Java ByteBuffer capacity");
            return nullptr;
        }

        // 先创建线程作用域，确保后面创建的局部引用在可能的 Detach 之前释放。
        ScopedEnv scope(jvm);
        JNIEnv *env = scope.get();
        if (env == nullptr || jni_object == nullptr || jni_method == nullptr) {
            LOGE("sijia_invoke_bridge:: JNI is not initialized");
            return nullptr;
        }
        if (clear_exception(env, "entry")) {
            return nullptr;
        }

        ScopedLocalRef<jstring> channel_string(env, new_string_utf8(env, channel));
        if (clear_exception(env, "NewString") || channel_string.get() == nullptr) {
            return nullptr;
        }
        // DirectByteBuffer 只借用请求体内存，不复制也不接管所有权。
        // Java 必须同步读取，不能在本函数返回后继续持有并访问该缓冲区。
        ScopedLocalRef<jobject> direct_buffer(
                env, env->NewDirectByteBuffer(data + 4, static_cast<jlong>(length)));
        if (clear_exception(env, "NewDirectByteBuffer") || direct_buffer.get() == nullptr) {
            return nullptr;
        }
        ScopedLocalRef<jbyteArray> result(env, static_cast<jbyteArray>(env->CallObjectMethod(
                jni_object, jni_method, channel_string.get(), direct_buffer.get())));
        if (clear_exception(env, "handleMessageFromDart") || result.get() == nullptr) {
            return nullptr;
        }

        // Java 返回 byte[]，至少要包含四字节长度头；数组本身仍由 JVM 管理。
        const jsize response_length = env->GetArrayLength(result.get());
        if (clear_exception(env, "GetArrayLength") || response_length < 4) {
            return nullptr;
        }
        auto *response = static_cast<uint8_t *>(std::malloc(static_cast<size_t>(response_length)));
        if (response == nullptr) {
            return nullptr;
        }
        // 复制到独立的 malloc 内存，匹配 Dart 侧的 malloc.free。
        // 不向外返回 GetByteArrayElements 指针，避免 JVM 内存被当作 malloc 内存释放。
        env->GetByteArrayRegion(result.get(), 0, response_length,
                                reinterpret_cast<jbyte *>(response));
        // 以实际数组长度核对协议头，失败时释放尚未交给调用方的缓冲区。
        if (clear_exception(env, "GetByteArrayRegion") ||
            read_length(response) != static_cast<uint32_t>(response_length - 4)) {
            std::free(response);
            return nullptr;
        }
        return response;
    }
} // namespace sijia_invoke_bridge

// System.loadLibrary 加载本库时解析并缓存 Java 入口，避免每次 FFI 调用重复查找。
// 显式 C 链接保证 JVM 能按 JNI_OnLoad 符号名找到此函数。
extern "C" JNIEXPORT jint JNI_OnLoad(JavaVM *vm, void *reserved) {
    using namespace sijia_invoke_bridge;
    // 相同 VM 的完整缓存可以直接复用，避免重复创建全局引用。
    if (jvm == vm && jni_object != nullptr && jni_method != nullptr) {
        return JNI_VERSION_1_6;
    }

    //
    ScopedEnv scope(vm);
    JNIEnv *env = scope.get();
    if (env == nullptr) {
        return JNI_ERR;
    }

    // 在库加载的类加载器上下文中解析类，后续原生线程直接使用缓存入口。
    ScopedLocalRef<jclass> jni_class(
            env, env->FindClass("com/sijia/flutter/sijia_invoke/jni/SJInvokeJNI"));
    if (clear_exception(env, "FindClass") || jni_class.get() == nullptr) {
        return JNI_ERR;
    }
    jmethodID shared = env->GetStaticMethodID(
            jni_class.get(), "shared", "()Lcom/sijia/flutter/sijia_invoke/jni/SJInvokeJNI;");
    if (clear_exception(env, "shared lookup") || shared == nullptr) {
        return JNI_ERR;
    }
    ScopedLocalRef<jobject> object(
            env, env->CallStaticObjectMethod(jni_class.get(), shared));
    if (clear_exception(env, "shared") || object.get() == nullptr) {
        return JNI_ERR;
    }
    jmethodID method = env->GetMethodID(
            jni_class.get(), "handleMessageFromDart", "(Ljava/lang/String;Ljava/nio/ByteBuffer;)[B");
    if (clear_exception(env, "handleMessageFromDart lookup") || method == nullptr) {
        return JNI_ERR;
    }
    // 普通局部引用不能跨调用/线程保存，需提升为全局引用后再缓存单例。
    jobject global_object = env->NewGlobalRef(object.get());
    if (clear_exception(env, "NewGlobalRef") || global_object == nullptr) {
        if (global_object != nullptr) {
            env->DeleteGlobalRef(global_object);
        }
        return JNI_ERR;
    }

    // 所有查找和全局引用创建成功后才写入缓存，失败路径不会留下半初始化状态。
    jvm = vm;
    jni_object = global_object;
    jni_method = method;
    return JNI_VERSION_1_6;
}

// 库卸载时释放缓存单例的全局引用，并清空入口，避免留下已失效的 JNI 句柄。
extern "C" JNIEXPORT void JNI_OnUnload(JavaVM *vm, void *reserved) {
    using namespace sijia_invoke_bridge;
    ScopedEnv scope(vm);
    JNIEnv *env = scope.get();
    if (env != nullptr && jni_object != nullptr) {
        env->DeleteGlobalRef(jni_object);
    }
    jni_object = nullptr;
    jni_method = nullptr;
    jvm = nullptr;
}
