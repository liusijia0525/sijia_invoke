package com.example.sijia_invoke_example;

import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;

import androidx.annotation.Nullable;

import com.example.sijia_invoke_example.flutter.FlutterPluginSetup;
import com.sijia.flutter.sijia_invoke.SJInvokePlugin;

import java.util.HashMap;
import java.util.Map;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

public class MainActivity extends FlutterActivity {
    static {
        try {
            // System.loadLibrary("sijia_invoke");
            Log.i("SJInvokeJNI", "System.loadLibrary(sijia_invoke) success");
        } catch (Throwable t) {
            Log.e("SJInvokeJNI", "System.loadLibrary(sijia_invoke) failed", t);
        }
    }

    @Override
    protected void onCreate(@Nullable Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        FlutterPluginSetup.init(getApplication());

        // 延迟3秒后，主线程调用Flutter方法
        new Handler(Looper.getMainLooper()).postDelayed(() -> {
            FlutterEngine engine = getFlutterEngine();
            if (engine == null) {
                Log.e("MainActivity", "invokeFlutter(), engine is unavailable");
                return;
            }
            Map<String, Object> arguments = new HashMap<>();
            arguments.put("caseId", "android.native.sum");
            arguments.put("a", 20);
            arguments.put("b", 22);
            SJInvokePlugin.invokeFlutterEngine(engine, "TestDartMethodHandler", "sum", arguments, new MethodChannel.Result() {
                @Override
                public void success(@Nullable Object result) {
                    Log.d("MainActivity", "invokeFlutter(), result: " + result);
                }

                @Override
                public void error(String code, @Nullable String message, @Nullable Object details) {
                    Log.e("MainActivity", "invokeFlutter(), error=" + code + ", message=" + message + ", details=" + details);
                }

                @Override
                public void notImplemented() {
                    Log.e("MainActivity", "invokeFlutter(), Dart handler is not implemented");
                }
            });
        }, 3 * 1000);
    }
}
