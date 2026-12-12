package com.sijia.flutter.sijia_invoke;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import com.sijia.flutter.sijia_base_kit.utils.InMainThread;
import com.sijia.flutter.sijia_base_kit.utils.SJMapParser;
import com.sijia.flutter.sijia_base_kit.utils.SJMethodParser;
import com.sijia.flutter.sijia_invoke.jni.SJInvokeJNI;
import com.sijia.flutter.sijia_invoke.method_channel.SJMethodChannelRegistrar;

import java.util.HashMap;
import java.util.Map;

import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Flutter 与原生之间的 MethodChannel 入口，每个引擎注册自己的插件实例。
 * Dart 请求交给 Registrar 分发；引擎绑定和原生请求的回调管理由内部组件负责。
 */
public class SJInvokePlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
    private static final String INVOKE_METHOD = "invoke";

    private final SJInvokeEngineBinding engineBinding = new SJInvokeEngineBinding(this);

    public SJInvokePlugin() {
        // 加载 FFI 动态库；JNI_OnLoad 会缓存 Java 桥接入口。
        SJInvokeJNI.shared().init();
    }

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
        InMainThread.run(() -> engineBinding.attach(binding));
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        InMainThread.run(() -> engineBinding.detach(binding));
    }

    /**
     * Dart 调用 Native。
     * 解析通道协议，将类名、方法名和参数交给原生处理器。
     */
    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        if (!INVOKE_METHOD.equals(call.method)) {
            result.notImplemented();
            return;
        }
        if (!(call.arguments instanceof Map)) {
            onHandlerFailed(result, "sijia_invoke_invalid_arguments", "call.arguments is not Map.");
            return;
        }

        // 解析参数
        Map<?, ?> payload = (Map<?, ?>) call.arguments;
        String clazz = SJMethodParser.getString(call, "clazz", "");
        String method = SJMethodParser.getString(call, "method", "");
        Map<?, ?> arguments = SJMapParser.getMap(payload, "arguments", new HashMap<>());
        if (clazz.isEmpty() || method.isEmpty()) {
            onHandlerFailed(result, "sijia_invoke_invalid_arguments", "clazz or method is null.");
            return;
        }

        // 调用原生方法
        SJMethodChannelRegistrar.onMethodCall(clazz, method, new HashMap<>(arguments), result);
    }

    /**
     * Native 调用 Dart。
     * 通过指定引擎调用 Dart。发送和结果回调均在主线程执行。
     * result 为 null 时只发送请求，不登记待回复回调。
     */
    public static void invokeFlutterEngine(@NonNull FlutterEngine engine, @NonNull String clazz, @NonNull String method, @NonNull Map<String, Object> arguments, @Nullable MethodChannel.Result result) {
        if (clazz.isEmpty() || method.isEmpty()) {
            onHandlerFailed(result, "sijia_invoke_invalid_arguments", "clazz or method is null.");
            return;
        }

        // 排队前复制顶层参数，避免调用方随后修改 Map 影响本次请求。
        final Map<String, Object> payload = new HashMap<>();
        payload.put("clazz", clazz);
        payload.put("method", method);
        payload.put("arguments", new HashMap<>(arguments));
        InMainThread.run(() -> {
            SJInvokePlugin plugin = pluginForEngine(engine, result);
            if (plugin == null) {
                // 查找失败时已返回对应错误。
                return;
            }

            plugin.engineBinding.invoke(payload, result);
        });
    }

    /**
     * 引擎选择；调用方已切换至主线程。
     */
    @Nullable
    private static SJInvokePlugin pluginForEngine(@Nullable FlutterEngine engine, @Nullable MethodChannel.Result result) {
        if (engine == null) {
            onHandlerFailed(result, "sijia_invoke_invalid_arguments", "engine is null");
            return null;
        }

        FlutterPlugin registered = engine.getPlugins().get(SJInvokePlugin.class);
        if (!(registered instanceof SJInvokePlugin)) {
            onHandlerFailed(result, "sijia_invoke_engine_not_registered", "The selected Flutter engine has not registered SJInvokePlugin.");
            return null;
        }

        SJInvokePlugin plugin = (SJInvokePlugin) registered;
        if (!plugin.engineBinding.belongsTo(engine)) {
            onHandlerFailed(result, "sijia_invoke_engine_not_registered", "SJInvokePlugin is not attached to the selected Flutter engine.");
            return null;
        }

        return plugin;
    }

    /**
     * 异常回复
     */
    private static void onHandlerFailed(@Nullable MethodChannel.Result result, String code, String message) {
        InMainThread.run(() -> {
            if (result != null) {
                result.error(code, message, null);
            }
        });
    }
}
