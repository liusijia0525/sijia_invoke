# --- 插件入口（GeneratedPluginRegistrant 反射/直接引用）---
-keep class com.sijia.flutter.sijia_invoke.SJInvokePlugin { *; }
-keepattributes Signature,InnerClasses,EnclosingMethod

# --- MethodChannel 分发核心 ---
-keep class com.sijia.flutter.sijia_invoke.method_channel.SJMethodChannel { *; }
-keep class com.sijia.flutter.sijia_invoke.method_channel.SJMethodChannelRegistrar { *; }

# --- InvokeChannel 分发核心 ---
-keep class com.sijia.flutter.sijia_invoke.invoke_channel.SJInvokeChannel { *; }
-keep class com.sijia.flutter.sijia_invoke.invoke_channel.SJInvokeChannelRegistrar { *; }

# --- JNI 桥接 ---
-keep class com.sijia.flutter.sijia_invoke.jni.SJInvokeJNI { *; }

# --- 反射调用的 handler（按名称注册 + 按方法名反射调用）---
-keep class com.sijia.flutter.sijia_invoke.method_channel.test_handler.SJMethodChannelTestHandler { *; }
-keep class com.sijia.flutter.sijia_invoke.invoke_channel.test_handler.SJInvokeChannelTestHandler { *; }

# 保留 MethodChannel/InvokeChannel 具体实现类（你项目侧和插件侧都可能依赖反射）
-keep class * extends com.sijia.flutter.sijia_invoke.method_channel.SJMethodChannel { *; }
-keep class * extends com.sijia.flutter.sijia_invoke.invoke_channel.SJInvokeChannel { *; }

# 关键：不要混淆方法名（registrar 通过 method 字符串反射）
-keepclassmembers class * extends com.sijia.flutter.sijia_invoke.method_channel.SJMethodChannel { *; }
-keepclassmembers class * extends com.sijia.flutter.sijia_invoke.invoke_channel.SJInvokeChannel { *; }
