package com.sijia.flutter.sijia_invoke.method_channel;

import android.util.Log;

import androidx.annotation.NonNull;

import com.sijia.flutter.sijia_base_kit.utils.InMainThread;

import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

import io.flutter.plugin.common.MethodChannel;

/**
 * 管理 MethodChannel，在主线程分发请求。
 */
public class SJMethodChannelRegistrar {
    private static final String TAG = "SJMethodRegistrar";

    private static final Map<String, SJMethodChannel> CHANNELS = new ConcurrentHashMap<>();

    private SJMethodChannelRegistrar() {
    }

    // 通道注册
    public static synchronized void addMethodChannel(final SJMethodChannel handler) {
        if (handler == null) {
            Log.e(TAG, "addMethodChannel(), handler is null");
            return;
        }
        if (handler.getName() == null || handler.getName().isEmpty()) {
            Log.e(TAG, "addMethodChannel(), name is null");
            return;
        }
        CHANNELS.put(handler.getName(), handler);
    }

    // Dart 调用分发
    public static void onMethodCall(final String channel, final String method, final Map arguments, @NonNull MethodChannel.Result result) {
        if (channel == null || channel.isEmpty() || method == null || method.isEmpty() || arguments == null) {
            result.error(
                    "sijia_invoke_invalid_arguments",
                    "Nonempty channel and method names and map arguments are required.",
                    null);
            return;
        }

        final SJMethodChannel handler = CHANNELS.get(channel);
        if (handler == null) {
            Log.e(TAG, "onMethodCall(), handler is null");
            result.notImplemented();
            return;
        }

        final Map argumentsCopy = new HashMap(arguments);
        InMainThread.run(() -> dispatch(handler, channel, method, argumentsCopy, result));
    }

    // 反射分发：仅未找到方法时进入 fallback。
    private static void dispatch(SJMethodChannel handler, String channel, String method, Map arguments, MethodChannel.Result result) {
        // 反射
        final Method implementation;
        try {
            implementation = handler.getClass().getMethod(method, Map.class, MethodChannel.Result.class);
        } catch (NoSuchMethodException e) {
            try {
                // 兜底
                handler.onMethodCall(method, arguments, result);
            } catch (Throwable cause) {
                onHandlerFailed(channel, method, cause, result);
            }
            return;
        } catch (Throwable cause) {
            onHandlerFailed(channel, method, cause, result);
            return;
        }

        // 反射调用
        // getMethod 仅查找公开 RPC；这里允许访问其非公开的声明类。
        try {
            implementation.setAccessible(true);
            implementation.invoke(handler, arguments, result);
        } catch (InvocationTargetException e) {
            onHandlerFailed(channel, method, e.getCause() == null ? e : e.getCause(), result);
        } catch (Throwable cause) {
            onHandlerFailed(channel, method, cause, result);
        }
    }

    // 异常结果
    private static void onHandlerFailed(String channel, String method, Throwable cause, MethodChannel.Result result) {
        Log.e(TAG, "onMethodCall(), handler failed: " + method, cause);
        Map<String, Object> details = new HashMap<>();
        details.put("channel", channel);
        details.put("method", method);
        details.put("exception", cause.getClass().getName());
        result.error("sijia_invoke_handler_error", cause.getMessage(), details);
    }
}
