package com.sijia.flutter.sijia_invoke.invoke_channel;

import android.util.Log;

import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import java.nio.ByteBuffer;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodCodec;
import io.flutter.plugin.common.StandardMethodCodec;

/**
 * 管理同步 InvokeChannel，解码 Dart 请求并分发到反射方法或 fallback。
 * 分发完成后返回 StandardMethodCodec 成功或错误信封。
 */
public class SJInvokeChannelRegistrar {
    private static final String TAG = "SJInvokeRegistrar";

    private static final Map<String, SJInvokeChannel> CHANNELS = new ConcurrentHashMap<>();

    private static final MethodCodec CODEC = StandardMethodCodec.INSTANCE;

    private SJInvokeChannelRegistrar() {
    }

    // 通道注册
    public static synchronized void addInvokeChannel(final SJInvokeChannel handler) {
        if (handler == null) {
            Log.e(TAG, "addInvokeChannel(), handler is null");
            return;
        }
        if (handler.getName() == null || handler.getName().isEmpty()) {
            Log.e(TAG, "addInvokeChannel(), name is null");
            return;
        }
        CHANNELS.put(handler.getName(), handler);
        Log.i(TAG, "addInvokeChannel(), mChannelHandlerMap.size=" + CHANNELS.size());
    }

    // Dart 调用分发
    public static ByteBuffer handleMessageFromDart(final String channel, final ByteBuffer message) {
        Log.v(TAG, "handleMessageFromDart(), Received message from Dart over channel '" + channel + "'");

        if (channel == null || channel.isEmpty() || message == null) {
            return CODEC.encodeErrorEnvelope(
                    "sijia_invoke_invalid_arguments",
                    "A channel name and encoded method call are required.",
                    null);
        }

        // handler
        final SJInvokeChannel handler = CHANNELS.get(channel);
        if (handler == null) {
            Log.e(TAG, "handleMessageFromDart(), handler is null");
            return CODEC.encodeErrorEnvelope(
                    "sijia_invoke_channel_not_found",
                    "The channel is not found.",
                    channel);
        }

        // call
        final MethodCall call;
        try {
            call = CODEC.decodeMethodCall(message);
        } catch (Throwable cause) {
            Log.e(TAG, "handleMessageFromDart(), invalid method call", cause);
            return CODEC.encodeErrorEnvelope(
                    "sijia_invoke_invalid_arguments",
                    "The encoded method call is invalid.",
                    channel);
        }

        // method
        final String method = call.method;
        if (method == null || method.isEmpty()
                || (call.arguments != null && !(call.arguments instanceof Map))) {
            return CODEC.encodeErrorEnvelope(
                    "sijia_invoke_invalid_arguments",
                    "A nonempty method name and map arguments are required.",
                    channel);
        }

        // arguments
        final Map<Object, Object> arguments = toObjectMap(call.arguments);

        // 处理
        return dispatch(handler, channel, method, arguments);
    }

    // 反射分发：仅未找到方法时进入 fallback。
    private static ByteBuffer dispatch(SJInvokeChannel handler, String channel, String method, Map<Object, Object> arguments) {
        // 反射
        final Method implementation;
        try {
            implementation = handler.getClass().getMethod(method, Map.class);
        } catch (NoSuchMethodException e) {
            try {
                // 兜底
                return CODEC.encodeSuccessEnvelope(handler.onMethodCall(method, arguments));
            } catch (Throwable cause) {
                return errorEnvelope(channel, method, cause);
            }
        } catch (Throwable cause) {
            return errorEnvelope(channel, method, cause);
        }

        // 反射调用
        // getMethod 仅查找公开 RPC；这里允许访问其非公开的声明类。
        try {
            implementation.setAccessible(true);
            final Map<Object, Object> result = toObjectMap(implementation.invoke(handler, arguments));
            return CODEC.encodeSuccessEnvelope(result);
        } catch (InvocationTargetException e) {
            return errorEnvelope(channel, method, e.getCause() == null ? e : e.getCause());
        } catch (Throwable cause) {
            return errorEnvelope(channel, method, cause);
        }
    }

    // 异常编码
    private static ByteBuffer errorEnvelope(String channel, String method, Throwable cause) {
        Log.e(TAG, "handleMessageFromDart(), handler failed: " + method, cause);
        Map<String, Object> details = new HashMap<>();
        details.put("channel", channel);
        details.put("method", method);
        details.put("exception", cause.getClass().getName());
        return CODEC.encodeErrorEnvelope(
                "sijia_invoke_handler_error",
                cause.getMessage(),
                details);
    }

    // 解析参数
    private static Map<Object, Object> toObjectMap(Object value) {
        final Map<Object, Object> map = new HashMap<>();
        if (value instanceof Map<?, ?> rawMap) {
            map.putAll(rawMap);
        }
        return map;
    }
}
