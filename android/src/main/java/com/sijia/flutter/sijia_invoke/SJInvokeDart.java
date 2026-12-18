package com.sijia.flutter.sijia_invoke;

import android.util.Log;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import com.sijia.flutter.sijia_base_kit.utils.InMainThread;

import java.lang.ref.WeakReference;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Consumer;

import io.flutter.plugin.common.MethodChannel;

/**
 * 负责 Native 调用 Dart 的通道发送和等待中的请求。
 * 所属引擎绑定持有本对象，本对象仅在等待期间持有调用方回调。
 * 参数由插件在切换主线程前校验并复制；发送、取消和结果通知均在主线程执行。
 */
final class SJInvokeDart {
    private static final String TAG = "SJInvokeDart";
    private static final String INVOKE_METHOD = "invoke";

    private final Map<Long, MethodChannel.Result> pendingResults = new HashMap<>();
    private long nextRequestId = 0;

    // region 请求发送与完成

    /**
     * 在主线程发送已校验的参数；不需要结果的调用不登记待回复请求。
     */
    void invoke(@Nullable MethodChannel channel, Map<String, Object> payload, @Nullable MethodChannel.Result result) {
        if (channel == null) {
            if (result != null) {
                result.error("sijia_invoke_engine_detached", "The target Flutter engine has been detached.", null);
            }
            return;
        }
        if (result == null) {
            try {
                channel.invokeMethod(INVOKE_METHOD, payload);
            } catch (RuntimeException error) {
                Log.e(TAG, "Failed to send a call without a result callback", error);
            }
            return;
        }

        // 发送前登记，以便同步返回的结果也能找到调用方；回复入口只弱引用本对象。
        long requestId = ++nextRequestId;
        pendingResults.put(requestId, result);
        MethodChannel.Result reply = new FlutterReply(this, requestId);
        try {
            channel.invokeMethod(INVOKE_METHOD, payload, reply);
        } catch (RuntimeException error) {
            reply.error("sijia_invoke_send_failed", error.getMessage(), null);
        }
    }

    private void onRequestCompleted(long requestId, Consumer<MethodChannel.Result> completion) {
        InMainThread.run(() -> {
            // 先移除并释放表中的回调引用，再通知调用方；解绑后的迟到回复直接忽略。
            MethodChannel.Result callback = pendingResults.remove(requestId);
            if (callback != null) {
                completion.accept(callback);
            }
        });
    }

    // endregion

    // region 解绑清理

    /**
     * 在主线程取消当前调用。清空旧请求后先执行通道清理，再通知调用方。
     * 请求编号保留，避免迟到的旧回复命中新调用。
     */
    void cancelAll(Runnable beforeCallbacks) {
        // 先取出快照并清空请求表，再进入调用方代码，允许回调安全重入或登记新请求。
        List<MethodChannel.Result> callbacks = new ArrayList<>(pendingResults.values());
        pendingResults.clear();
        beforeCallbacks.run();
        for (MethodChannel.Result callback : callbacks) {
            try {
                callback.error("sijia_invoke_engine_detached", "The target Flutter engine has been detached.", null);
            } catch (RuntimeException error) {
                // 一个调用方的回调异常不应阻止其他等待中的调用结束。
                Log.e(TAG, "Failed to notify a detached call", error);
            }
        }
    }

    // endregion

    // region SDK 回复入口

    // SDK 可长期保存回复入口；静态类与弱引用避免它反向持有请求表及所属插件。
    private static final class FlutterReply implements MethodChannel.Result {
        private final WeakReference<SJInvokeDart> invokeDart;
        private final long requestId;

        FlutterReply(SJInvokeDart invokeDart, long requestId) {
            this.invokeDart = new WeakReference<>(invokeDart);
            this.requestId = requestId;
        }

        @Override
        public void success(@Nullable Object value) {
            complete(result -> result.success(value));
        }

        @Override
        public void error(@NonNull String code, @Nullable String message, @Nullable Object details) {
            complete(result -> result.error(code, message, details));
        }

        @Override
        public void notImplemented() {
            complete(MethodChannel.Result::notImplemented);
        }

        private void complete(Consumer<MethodChannel.Result> completion) {
            SJInvokeDart target = invokeDart.get();
            if (target != null) {
                target.onRequestCompleted(requestId, completion);
            }
        }
    }

    // endregion
}
