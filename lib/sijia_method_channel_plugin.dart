import 'package:flutter/services.dart';

import 'sijia_method_channel_trace.dart';

/// Plugin
class SJMethodChannelPlugin {
  /// MethodChannel
  static const MethodChannel _methodChannel = MethodChannel('sijia_invoke/MethodChannel');

  /// 是否开启日志
  static bool _loggingEnabled = false;

  static void enableLogging(bool enabled) {
    _loggingEnabled = enabled;
  }

  /// 调用native方法
  static Future<T?> invoke<T>({
    required String clazz,
    required String method,
    Map<String, dynamic> arguments = const {},
  }) async {
    final payload = <String, dynamic>{
      'clazz': clazz,
      'method': method,
      'arguments': arguments,
    };
    if (_loggingEnabled) {
      return SJMethodChannelTrace.methodCall<T?>(
        direction: 'flutter_invoke_native',
        details: payload,
        invoke: () => _methodChannel.invokeMethod<T>('invoke', payload),
      );
    }
    return await _methodChannel.invokeMethod<T>('invoke', payload);
  }

  /// 处理native方法调用
  static void setMethodCallHandler() {
    _methodChannel.setMethodCallHandler((MethodCall methodCall) async {
      if (methodCall.method == 'invoke') {
        final args = methodCall.arguments;
        if (args is! Map) {
          throw Exception('MethodChannelPlugin.setMethodCallHandler(), arguments is invalid.');
        }
        final Map<dynamic, dynamic> payload = args;
        final String clazz = payload['clazz'] as String;
        final String method = payload['method'] as String;
        final Map arguments = (payload['arguments'] as Map?) ?? const {};

        // 调用SJMethodHandlers处理方法
        if (_loggingEnabled) {
          return SJMethodChannelTrace.methodCall<dynamic>(
            direction: 'native_invoke_flutter',
            details: {'clazz': clazz, 'method': method, 'arguments': arguments},
            invoke: () => SJMethodHandlers.onMethodCall(clazz, method, arguments),
          );
        }
        return await SJMethodHandlers.onMethodCall(clazz, method, arguments);
      }

      throw Exception('MethodChannelPlugin.setMethodCallHandler(), method(${methodCall.method}) is not supported.');
    });
  }
}

/// 处理native方法
abstract class SJMethodHandler {
  SJMethodHandler(this.name);

  final String name;

  Future<dynamic> onMethodCall(final String method, final Map arguments) async {
    throw UnimplementedError('onMethodCall() has not been implemented.');
  }
}

/// 管理所有的native方法调用
class SJMethodHandlers {
  static final Map<String, SJMethodHandler> _map = {};

  static void addMethodHandler(final SJMethodHandler handler) {
    if (handler.name.isEmpty) {
      throw Exception('SJMethodHandlers.addMethodHandler(), handler.name is empty.');
    }
    if (_map.containsKey(handler.name)) {
      throw Exception('SJMethodHandlers.addMethodHandler(), handler(${handler.name}) is already exists.');
    }
    _map[handler.name] = handler;

    /// 日志
    if (SJMethodChannelPlugin._loggingEnabled) {
      SJMethodChannelTrace.handlerAdded(handler.name);
    }
  }

  static Future<dynamic> onMethodCall(final String clazz, final String method, final Map arguments) async {
    if (clazz.isEmpty) {
      throw Exception('SJMethodHandlers.onMethodCall(), clazz is empty.');
    }
    if (method.isEmpty) {
      throw Exception('SJMethodHandlers.onMethodCall(), method is empty.');
    }
    SJMethodHandler? handler = _map[clazz];
    if (handler == null) {
      throw Exception('SJMethodHandlers.onMethodCall(),  handler($clazz) is null.');
    }

    /// 处理方法调用
    return await handler.onMethodCall(method, arguments);
  }
}
