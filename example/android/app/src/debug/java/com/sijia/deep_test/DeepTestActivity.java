package com.sijia.deep_test;

import android.os.Handler;
import android.os.Looper;

import androidx.annotation.NonNull;

import com.example.sijia_invoke_example.flutter.FlutterPluginSetup;
import com.sijia.flutter.sijia_invoke.SJInvokePlugin;
import com.sijia.flutter.sijia_invoke.invoke_channel.SJInvokeChannel;
import com.sijia.flutter.sijia_invoke.invoke_channel.SJInvokeChannelRegistrar;
import com.sijia.flutter.sijia_invoke.method_channel.SJMethodChannel;
import com.sijia.flutter.sijia_invoke.method_channel.SJMethodChannelRegistrar;

import java.lang.ref.WeakReference;
import java.util.HashMap;
import java.util.Map;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel.Result;

public final class DeepTestActivity extends FlutterActivity {
    @Override
    public String getInitialRoute() {
        return "/sj-invoke-deep";
    }

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        FlutterPluginSetup.init(getApplication());
        SJMethodChannelRegistrar.addMethodChannel(new Methods(engine));
        SJInvokeChannelRegistrar.addInvokeChannel(new Invocations());
    }

    private static Map<String, Object> response(Map<?, ?> args, String dispatch, long start) {
        Map<String, Object> data = new HashMap<>();
        data.put("caseId", args.get("caseId"));
        data.put("dispatch", dispatch);
        data.put("nativeMainThread", Looper.myLooper() == Looper.getMainLooper());
        data.put("nativeElapsedUs", (System.nanoTime() - start) / 1000);
        return data;
    }

    private static Map<String, Object> echoValue(Map<?, ?> args) {
        long start = System.nanoTime();
        Map<String, Object> data = response(args, "reflection", start);
        data.put("value", args.get("value"));
        return data;
    }

    private static Map<String, Object> add(Map<?, ?> args) {
        long start = System.nanoTime();
        Map<String, Object> data = response(args, "reflection", start);
        if (args.get("a") instanceof Number a && args.get("b") instanceof Number b) {
            data.put("sum", a.doubleValue() + b.doubleValue());
        } else {
            data.put("Error", "a and b must be numbers");
        }
        return data;
    }

    // The plugin finds these public methods by reflection.
    public static final class Invocations extends SJInvokeChannel {
        Invocations() {
            super("DeepInvokeChannel");
        }

        public Map<String, Object> echo(Map<?, ?> args) {
            return echoValue(args);
        }

        public Map<String, Object> sum(Map<?, ?> args) {
            return add(args);
        }

        public Map<String, Object> throwHandler(Map<?, ?> args) {
            throw new IllegalStateException("expected FFI test error");
        }
    }

    public static final class Methods extends SJMethodChannel {
        private final WeakReference<FlutterEngine> engineRef;

        Methods(FlutterEngine engine) {
            super("DeepMethodChannel");
            engineRef = new WeakReference<>(engine);
        }

        public void echo(Map<?, ?> args, Result result) {
            result.success(echoValue(args));
        }

        public void sum(Map<?, ?> args, Result result) {
            Map<String, Object> data = add(args);
            if (data.containsKey("Error")) {
                result.error("example_invalid_arguments", (String) data.get("Error"), null);
            } else {
                result.success(data);
            }
        }

        public void throwHandler(Map<?, ?> args, Result result) {
            throw new IllegalStateException("expected MethodChannel test error");
        }

        public void testError(Map<?, ?> args, Result result) {
            result.error("example_native_error", "expected native test error", args);
        }

        @Override
        public void onMethodCall(String method, Map args, @NonNull Result result) {
            if (!"roundTripDart".equals(method)) {
                result.notImplemented();
                return;
            }
            if (!(args.get("dartMethod") instanceof String target) || target.isEmpty()) {
                result.error("example_invalid_arguments", "Missing dartMethod", null);
                return;
            }
            FlutterEngine engine = engineRef.get();
            if (engine == null) {
                result.error("no_engine", "Flutter engine unavailable", null);
                return;
            }
            long start = System.nanoTime();
            SJInvokePlugin.invokeFlutterEngine(engine, "TestDartMethodHandler", target, args, new Result() {
                int replies;

                private void finish(String status, Object value, String code, String message) {
                    Map<String, Object> data = response(args, "fallback", start);
                    data.put("nativeStatus", status);
                    data.put("nativeCallbackCount", ++replies);
                    data.put("dartResult", value);
                    data.put("errorCode", code);
                    data.put("errorMessage", message);
                    result.success(data);
                }

                @Override public void success(Object value) { finish("success", value, null, null); }
                @Override public void notImplemented() { finish("notImplemented", null, null, null); }
                @Override public void error(String code, String message, Object details) {
                    finish("error", null, code, message);
                }
            });
        }

        public void detachPending(Map<?, ?> args, Result result) {
            FlutterEngine engine = engineRef.get();
            if (engine == null || !(engine.getPlugins().get(SJInvokePlugin.class) instanceof SJInvokePlugin plugin)) {
                result.error("no_plugin", "Missing SJInvokePlugin", null);
                return;
            }
            Map<String, Object> request = new HashMap<>();
            request.put("requestId", "detach");
            request.put("delayMs", 150);
            Map<String, Object> observed = new HashMap<>();
            SJInvokePlugin.invokeFlutterEngine(engine, "TestDartMethodHandler", "echo", request, new Result() {
                int count;

                private void record(String code) {
                    observed.put("callbackCount", ++count);
                    observed.put("errorCode", code);
                }

                @Override public void success(Object value) { record("success"); }
                @Override public void notImplemented() { record("notImplemented"); }
                @Override public void error(String code, String message, Object details) { record(code); }
            });
            // Reattach the same plugin. Count cancellation and any late Dart reply.
            engine.getPlugins().remove(SJInvokePlugin.class);
            engine.getPlugins().add(plugin);
            new Handler(Looper.getMainLooper()).postDelayed(() -> result.success(observed), 600);
        }
    }
}
