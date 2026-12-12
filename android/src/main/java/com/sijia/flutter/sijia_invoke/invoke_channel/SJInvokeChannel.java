package com.sijia.flutter.sijia_invoke.invoke_channel;

import android.util.Log;

import java.util.HashMap;
import java.util.Map;

/**
 * 同步 InvokeChannel 处理器，按名称注册并返回编码前的结果数据。
 * 子类可声明公开的 Map 参数方法，或通过 onMethodCall 处理未匹配的方法。
 */
public abstract class SJInvokeChannel {
    private final String name;

    public SJInvokeChannel(String name) {
        this.name = name;
    }

    public String getName() {
        return name;
    }

    /** 处理未匹配到公开 RPC 方法的请求。 */
    public Map<Object, Object> onMethodCall(String method, Map<Object, Object> arguments) {
        Log.e("SJInvokeChannel", "子类，需要重写onMethodCall()方法！");
        Map<Object, Object> map = new HashMap<>();
        map.put("error", "子类，需要重写onMethodCall()方法！");
        return map;
    }
}
