# sijia_invoke

A new Flutter FFI plugin project.

## iOS FFI 缓冲区所有权

iOS 的每次同步 FFI 调用使用独立的 `@autoreleasepool`，覆盖解码、分发和编码，
及时释放 worker isolate 线程上的 Foundation 临时对象。
`send_message_to_platform` 返回独立的 `malloc` 响应：前四字节为 little-endian `uint32`
长度，其后为 codec 数据。直接调用 C 接口的调用方复制所需数据后必须 `free` 响应指针；
无效输入、响应长度溢出或分配失败时返回 `NULL`。

Dart 的 `SendMessageWrapper` 已在复制完成后的 `finally` 中释放 iOS 响应，
包括复制过程中抛错的路径；原生与 Dart 层应一起构建发布。
macOS 继续借用原生 autorelease 缓冲区，Dart 不释放该返回指针。

## Android 原生调用 Flutter

使用目标 `FlutterEngine` 调用，发送和结果回调均在主线程执行：

```java
SJInvokePlugin.invokeFlutterEngine(
    engine, "TestDartMethodHandler", "sum", arguments,
    new MethodChannel.Result() {
        @Override
        public void success(Object value) {
            // 处理成功结果。
        }

        @Override
        public void error(String code, String message, Object details) {
            // 处理 Dart 异常、发送失败或引擎解绑。
        }

        @Override
        public void notImplemented() {
            // Dart 未实现目标方法。
        }
    });
```

`MethodChannel.Result` 需要实现以上三个方法。引擎解绑时，
等待中的调用以 `sijia_invoke_engine_detached` 结束，晚到的回复会被忽略。
不需要结果时可以传入 `null`。

原生调用通过 `invokeFlutterEngine` 明确指定目标引擎。
参数在排入主线程前完成校验，并复制顶层 Map，避免调用方后续修改影响本次请求。

Android FFI 返回独立的 `malloc` 缓冲区，Dart 复制结果后使用 `malloc.free` 释放；
JNI 数组和线程引用在原生调用返回前清理。AAR 导出 consumer ProGuard 规则，
保护 JNI 入口和通过方法名反射调用的 channel 实现。

## Android 代码结构

Android 按 iOS 的职责划分组织，Java 包名使用小写：

```text
android/src/main/
├── java/com/sijia/flutter/sijia_invoke/
│   ├── SJInvokePlugin.java                 # 插件注册、参数解析和调用入口
│   ├── SJInvokeEngineBinding.java          # 引擎绑定与通道生命周期
│   ├── SJInvokeDart.java                   # 原生调用 Dart：发送、结果管理和解绑清理
│   ├── SJInvoke.java                       # 插件实例的弱引用注册表
│   ├── invoke_channel/                     # 同步 FFI 通道与注册分发
│   │   └── test_handler/
│   ├── method_channel/                     # 异步通道与注册分发
│   │   └── test_handler/
│   └── jni/SJInvokeJNI.java                # Java 与 C++ 桥接
└── cpp/FFI/                                # FFI 导出、JNI 桥接和日志
```

自定义通道使用以下导入；两个测试处理器分别放在对应包的 `test_handler` 中：

```java
import com.sijia.flutter.sijia_invoke.invoke_channel.SJInvokeChannel;
import com.sijia.flutter.sijia_invoke.invoke_channel.SJInvokeChannelRegistrar;
import com.sijia.flutter.sijia_invoke.method_channel.SJMethodChannel;
import com.sijia.flutter.sijia_invoke.method_channel.SJMethodChannelRegistrar;
```

## 鸿蒙调用与释放

鸿蒙沿用 Android 的职责划分：`SJInvokePlugin` 保留公开入口和同步 FFI 协议，
`SJInvokeEngineBinding` 管理引擎、通道及 N-API 绑定，
`SJInvokeDart` 管理发送、结果解码和待回复调用。

鸿蒙通过 `SJInvokePlugin.invokeFlutterEngine(engine, clazz, method, arguments, result)`
明确指定目标引擎。
`arguments` 支持 `Map` 和 `Record`；所有调用入口的 `result` 统一使用 SDK 的
`MethodResult`，回调需实现 `success`、`error`、`notImplemented`，不需要回复时传入 `null`。

引擎相关的异步通道使用
`SJMethodChannelRegistrar.addMethodChannelForEngine(engine, handler)` 注册，
请求优先查找来源引擎的 handler，解绑时清理该引擎的注册。
原有 `addMethodChannel(handler)` 继续注册全局 handler，作为未设置引擎 handler 时的回退。

引擎解绑时清空通道和待回复调用，以 `sijia_invoke_engine_detached` 通知调用方；
晚到回复被忽略。Dart 的空回复在鸿蒙可能表现为 `undefined`、`null` 或零长度
`ArrayBuffer`，均按未实现处理。
同步 FFI 直接使用标准 codec 保留 Map、嵌套数据和 typed array；
注册器的同步业务错误继续返回 `{code: -1, error: ...}` Map。
原生调用在对应 ArkTS 环境线程执行，关闭时取消排队请求并唤醒等待者；
响应使用独立 `malloc` 缓冲区，由 Dart 复制后释放。

鸿蒙自定义通道位于 `src/main/ets/components/plugin/invoke_channel/` 和
`src/main/ets/components/plugin/method_channel/`，示例测试处理器位于各目录的
`test_handler/`。主包 `ohos` 和示例副本 `example/ohos/flutter_plugin` 保持一致。

## Getting Started

This project is a starting point for a Flutter
[FFI plugin](https://docs.flutter.dev/development/platform-integration/c-interop),
a specialized package that includes native code directly invoked with Dart FFI.

## Project structure

This template uses the following structure:

* `src`: Contains the native source code, and a CmakeFile.txt file for building
  that source code into a dynamic library.

* `lib`: Contains the Dart code that defines the API of the plugin, and which
  calls into the native code using `dart:ffi`.

* platform folders (`android`, `ios`, `windows`, etc.): Contains the build files
  for building and bundling the native code library with the platform application.

## Building and bundling native code

The `pubspec.yaml` specifies FFI plugins as follows:

```yaml
  plugin:
    platforms:
      some_platform:
        ffiPlugin: true
```

This configuration invokes the native build for the various target platforms
and bundles the binaries in Flutter applications using these FFI plugins.

This can be combined with dartPluginClass, such as when FFI is used for the
implementation of one platform in a federated plugin:

```yaml
  plugin:
    implements: some_other_plugin
    platforms:
      some_platform:
        dartPluginClass: SomeClass
        ffiPlugin: true
```

A plugin can have both FFI and method channels:

```yaml
  plugin:
    platforms:
      some_platform:
        pluginClass: SomeName
        ffiPlugin: true
```

The native build systems that are invoked by FFI (and method channel) plugins are:

* For Android: Gradle, which invokes the Android NDK for native builds.
  * See the documentation in android/build.gradle.
* For iOS and MacOS: Xcode, via CocoaPods.
  * See the documentation in ios/sijia_invoke.podspec.
  * See the documentation in macos/sijia_invoke.podspec.
* For Linux and Windows: CMake.
  * See the documentation in linux/CMakeLists.txt.
  * See the documentation in windows/CMakeLists.txt.

## Binding to native code

To use the native code, bindings in Dart are needed.
To avoid writing these by hand, they are generated from the header file
(`src/sijia_invoke.h`) by `package:ffigen`.
Regenerate the bindings by running `flutter pub run ffigen --config ffigen.yaml`.

## Invoking native code

Very short-running native functions can be directly invoked from any isolate.
For example, see `sum` in `lib/sijia_invoke.dart`.

Longer-running functions should be invoked on a helper isolate to avoid
dropping frames in Flutter applications.
For example, see `sumAsync` in `lib/sijia_invoke.dart`.

## Flutter help

For help getting started with Flutter, view our
[online documentation](https://flutter.dev/docs), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## License

This project uses the [MIT + NO CLAUDE License (MITNC-1.0)](LICENSE).

HarmonyOS files with Apache license headers remain under [Apache-2.0](third_party_licenses/Apache-2.0.txt).
