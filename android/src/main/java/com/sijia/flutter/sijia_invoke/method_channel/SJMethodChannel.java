package com.sijia.flutter.sijia_invoke.method_channel;

import android.util.Log;

import androidx.annotation.NonNull;

import java.util.Map;

import io.flutter.plugin.common.MethodChannel;

/**
 * 通过 Flutter Result 返回结果的命名通道处理器。
 * 子类可声明公开的 Map/Result 参数方法，或通过 onMethodCall 处理未匹配的方法。
 */
public abstract class SJMethodChannel {
    private final String name;

    public SJMethodChannel(String name) {
        this.name = name;
    }

    public String getName() {
        return name;
    }

    /**
     * 处理未匹配到公开 RPC 方法的请求。
     */
    public void onMethodCall(final String method, final Map arguments, @NonNull MethodChannel.Result result) {
        Log.e("SJMethodChannel", "子类，需要重写onMethodCall()方法！");
        result.notImplemented();
    }
}
