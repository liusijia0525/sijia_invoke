package com.sijia.flutter.sijia_invoke.method_channel.test_handler;

import androidx.annotation.NonNull;

import com.sijia.flutter.sijia_invoke.method_channel.SJMethodChannel;

import java.util.HashMap;
import java.util.Map;

import io.flutter.plugin.common.MethodChannel;

/**
 * 示例回调通道，用于验证 Map、字符串和未实现方法的结果。
 */
public class SJMethodChannelTestHandler extends SJMethodChannel {
    public SJMethodChannelTestHandler() {
        super("TestMethodChannel");
    }

    @Override
    public void onMethodCall(final String method, final Map arguments, @NonNull MethodChannel.Result result) {
        System.out.println("TestMethodChannel.onMethodCall(), method: " + method + ", arguments: " + arguments);
        if ("testMethodChannel".equals(method)) {
            final HashMap<Object, Object> map = new HashMap<>();
            map.put("bbb", "123");
            result.success(map);
        } else if ("testMapMethodChannel".equals(method)) {
            final HashMap<Object, Object> map = new HashMap<>();
            map.put("bbb", "456");
            result.success(map);
        } else if ("testStringMethodChannel".equals(method)) {
            result.success("bbb, 789");
        } else {
            result.notImplemented();
        }
    }
}
