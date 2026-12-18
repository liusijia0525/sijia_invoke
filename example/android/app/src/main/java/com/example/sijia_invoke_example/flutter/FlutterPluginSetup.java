package com.example.sijia_invoke_example.flutter;

import android.app.Application;
import android.os.Build;

import androidx.lifecycle.Lifecycle;
import androidx.lifecycle.LifecycleEventObserver;
import androidx.lifecycle.ProcessLifecycleOwner;

import com.sijia.flutter.sijia_base_kit.plugin.log.bridge.SJLogBridge;
import com.sijia.flutter.sijia_base_kit.plugin.log.bridge.SJLogInfo;
import com.sijia.flutter.sijia_base_kit.plugin.platform_info.SJPlatformInfoUtils;
import com.sijia.flutter.sijia_base_kit.plugin.platform_info.bridge.SJPlatformInfoBridge;
import com.sijia.flutter.sijia_base_kit.utils.InMainThread;
import com.sijia.flutter.sijia_invoke.invoke_channel.SJInvokeChannelRegistrar;
import com.sijia.flutter.sijia_invoke.invoke_channel.test_handler.SJInvokeChannelTestHandler;
import com.sijia.flutter.sijia_invoke.method_channel.SJMethodChannelRegistrar;
import com.sijia.flutter.sijia_invoke.method_channel.test_handler.SJMethodChannelTestHandler;
import com.example.sijia_invoke_example.utils.LogUtils;

import java.util.HashMap;
import java.util.Map;

public class FlutterPluginSetup {
    private static final String TAG = "FlutterPluginSetup";
    private static LifecycleEventObserver mAppLifecycleObserver;

    /**
     * 初始化
     */
    public static void init(Application application) {
        setupLog(application);
        setupMethodChannel(application);
        setupInvokeChannel(application);
        setupPlatformInfo(application);
    }

    /**
     * 日志 & 埋点
     */
    private static void setupLog(Application application) {
        SJLogBridge.delegate = new SJLogBridge.SJLogDelegate() {
            @Override
            public void log(SJLogInfo logInfo) {
                // Log.d("FLog", logInfo.toString());
                if (logInfo.getLogLevel() == SJLogInfo.SJLogLevel.Debug) {
                    LogUtils.d(logInfo.msg, logInfo.extra, logInfo.tag, logInfo.tag1, logInfo.tag2, logInfo.tag3);
                } else if (logInfo.getLogLevel() == SJLogInfo.SJLogLevel.Info) {
                    LogUtils.i(logInfo.msg, logInfo.extra, logInfo.tag, logInfo.tag1, logInfo.tag2, logInfo.tag3);
                } else if (logInfo.getLogLevel() == SJLogInfo.SJLogLevel.Error) {
                    LogUtils.e(logInfo.msg, logInfo.extra, logInfo.tag, logInfo.tag1, logInfo.tag2, logInfo.tag3);
                }
            }

            @Override
            public void ut(String event, Map extra, Map config) {
                // 业务埋点
                LogUtils.d(event, extra.toString(), "sijia_invoke", "ut", "", "");
            }
        };
    }


    /**
     * 平台信息
     */
    private static void setupPlatformInfo(Application application) {
        SJPlatformInfoBridge.delegate = new SJPlatformInfoBridge.SJPlatformInfoDelegate() {
            @Override
            public Map<Object, Object> getPlatformInfo() {
                Map<Object, Object> map = getDeviceInfo();
                return map;
            }

            @Override
            public Map<Object, Object> getDeviceInfo() {
                Map<Object, Object> map = new HashMap<>();
                map.put("deviceBrand", Build.BRAND != null ? Build.BRAND : "");
                map.put("deviceModel", Build.MODEL != null ? Build.MODEL : "");
                map.put("systemName", "Android");
                map.put("systemVersion", Build.VERSION.RELEASE != null ? Build.VERSION.RELEASE : "");
                return map;
            }

            @Override
            public Map<Object, Object> getUserInfo() {
                return new HashMap<>();
            }

            @Override
            public void updateUserInfo(Map<Object, Object> info) {
            }
        };

        // 监听后台事件
        InMainThread.run(() -> {
            if (mAppLifecycleObserver != null) {
                return;
            }
            Lifecycle lifecycle = ProcessLifecycleOwner.get().getLifecycle();
            LifecycleEventObserver observer = (source, event) -> {
                if (event == Lifecycle.Event.ON_START) {
                    SJPlatformInfoUtils.appEnterForeground();
                } else if (event == Lifecycle.Event.ON_STOP) {
                    SJPlatformInfoUtils.appEnterBackground();
                }
            };

            // 初始值
            try {
                // 已在前台时 addObserver 会补发 ON_START；失焦的 ON_PAUSE 不代表后台。
                mAppLifecycleObserver = observer;
                lifecycle.addObserver(observer);
                Lifecycle.State state = lifecycle.getCurrentState();
                if (state != Lifecycle.State.STARTED && state != Lifecycle.State.RESUMED) {
                    SJPlatformInfoUtils.appEnterBackground();
                } else {
                    SJPlatformInfoUtils.appEnterForeground();
                }
            } catch (RuntimeException error) {
                mAppLifecycleObserver = null;
                lifecycle.removeObserver(observer);
                throw error;
            }
        });
    }

    /**
     * MethodChannel
     */
    private static void setupMethodChannel(Application application) {
        SJMethodChannelRegistrar.addMethodChannel(new SJMethodChannelTestHandler());
    }

    /**
     * InvokeChannel
     */
    private static void setupInvokeChannel(Application application) {
        SJInvokeChannelRegistrar.addInvokeChannel(new SJInvokeChannelTestHandler());
    }
}
