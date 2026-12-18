package com.sijia.flutter.sijia_invoke;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import java.lang.ref.WeakReference;
import java.util.Map;

import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.embedding.engine.plugins.FlutterPlugin.FlutterPluginBinding;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodChannel;

/**
 * 引擎绑定状态；所有方法均由插件在主线程调用。
 */
final class SJInvokeEngineBinding {
    private static final String CHANNEL_NAME = "sijia_invoke/MethodChannel";

    private final SJInvokePlugin plugin;
    private final SJInvokeDart invokeDart = new SJInvokeDart();

    @Nullable
    private MethodChannel methodChannel;
    @Nullable
    private BinaryMessenger messenger;
    @Nullable
    private BinaryMessenger attachingMessenger;
    // 不延长 FlutterEngine 的生命周期。
    @Nullable
    private WeakReference<FlutterEngine> engineReference;

    private long engineBindingVersion = 0;

    SJInvokeEngineBinding(SJInvokePlugin plugin) {
        this.plugin = plugin;
    }

    public void attach(FlutterPluginBinding binding) {
        BinaryMessenger bindingMessenger = binding.getBinaryMessenger();
        if ((methodChannel != null && messenger == bindingMessenger) || attachingMessenger == bindingMessenger) {
            return;
        }
        long generation = ++engineBindingVersion;
        attachingMessenger = bindingMessenger;
        clearBinding();
        // 取消旧调用可能重入；后发生的绑定或解绑优先。
        if (generation != engineBindingVersion) {
            return;
        }
        attachingMessenger = null;
        messenger = bindingMessenger;
        FlutterEngine engine = binding.getFlutterEngine();
        engineReference = engine == null ? null : new WeakReference<>(engine);
        methodChannel = new MethodChannel(bindingMessenger, CHANNEL_NAME);
        methodChannel.setMethodCallHandler(plugin);
        if (generation == engineBindingVersion) {
            SJInvoke.shared().addFlutterPlugin(plugin);
        }
    }

    public void detach(FlutterPluginBinding binding) {
        BinaryMessenger bindingMessenger = binding.getBinaryMessenger();
        if (messenger == bindingMessenger || attachingMessenger == bindingMessenger) {
            ++engineBindingVersion;
            attachingMessenger = null;
            clearBinding();
        }
    }

    private void clearBinding() {
        MethodChannel channel = methodChannel;
        methodChannel = null;
        messenger = null;
        engineReference = null;
        SJInvoke.shared().removeFlutterPlugin(plugin);
        // 先取出旧请求，再移除通道处理器，最后回调，避免清理期间重入的新请求被取消。
        invokeDart.cancelAll(() -> {
            if (channel != null) {
                channel.setMethodCallHandler(null);
            }
        });
    }

    boolean belongsTo(FlutterEngine engine) {
        return engineReference != null && engineReference.get() == engine;
    }

    /**
     * 将当前通道交给 Dart 调用组件；请求已经在切换线程前构造完成。
     */
    public void invoke(@NonNull Map<String, Object> payload, @Nullable MethodChannel.Result result) {
        invokeDart.invoke(methodChannel, payload, result);
    }
}
