package com.sijia.flutter.sijia_invoke.invoke_channel.test_handler;

import android.util.Log;

import com.sijia.flutter.sijia_invoke.invoke_channel.SJInvokeChannel;

import java.util.HashMap;
import java.util.Map;

/**
 * 示例同步通道，用于验证 InvokeChannel 的 fallback 调用。
 */
public class SJInvokeChannelTestHandler extends SJInvokeChannel {
    public SJInvokeChannelTestHandler() {
        super("TestInvokeChannel");
    }

    @Override
    public Map<Object, Object> onMethodCall(String method, Map<Object, Object> arguments) {
        Log.i("SJInvokeChannelTestHandler",
                "onMethodCall(), method: " + method + ", arguments: " + arguments);
        final Map<Object, Object> map = new HashMap<>();
        map.put("aaa", "123");
        return map;
    }
}
