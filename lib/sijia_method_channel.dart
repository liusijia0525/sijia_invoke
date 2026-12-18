import 'sijia_method_channel_plugin.dart';

export 'sijia_method_channel_plugin.dart';

/// 通过 MethodChannel 调用 native 方法
class SJMethodChannel {
  /// 调用native方法
  /// clazz: like "UserInfo"
  /// method:  like "getUserInfo"
  /// arguments: dart 基本数据类型
  static Future<T?> invoke<T>({
    required String clazz,
    required String method,
    Map<String, dynamic> arguments = const {},
  }) async {
    return await SJMethodChannelPlugin.invoke<T>(
      clazz: clazz,
      method: method,
      arguments: arguments,
    );
  }

  /// 调用native方法
  /// clazz: like "UserInfo"
  /// method:  like "getUserInfo"
  /// arguments: dart 基本数据类型
  /// return: Map<dynamic, dynamic>?
  static Future<Map<dynamic, dynamic>?> invokeMap({
    required String clazz,
    required String method,
    Map<String, dynamic> arguments = const {},
  }) async {
    return await SJMethodChannelPlugin.invoke<Map<dynamic, dynamic>>(
      clazz: clazz,
      method: method,
      arguments: arguments,
    );
  }

  /// 调用native方法
  /// clazz: like "UserInfo"
  /// method:  like "getUserInfo"
  /// arguments: dart 基本数据类型
  /// return: List<dynamic>?
  static Future<List<dynamic>?> invokeList({
    required String clazz,
    required String method,
    Map<String, dynamic> arguments = const {},
  }) async {
    return await SJMethodChannelPlugin.invoke<List<dynamic>>(
      clazz: clazz,
      method: method,
      arguments: arguments,
    );
  }

  /// 调用native方法
  /// clazz: like "UserInfo"
  /// method:  like "getUserInfo"
  /// arguments: dart 基本数据类型
  /// return: String?
  static Future<String?> invokeString({
    required String clazz,
    required String method,
    Map<String, dynamic> arguments = const {},
  }) async {
    return await SJMethodChannelPlugin.invoke<String>(
      clazz: clazz,
      method: method,
      arguments: arguments,
    );
  }

  /// 调用native方法
  /// clazz: like "UserInfo"
  /// method:  like "getUserInfo"
  /// arguments: dart 基本数据类型
  /// return: bool?
  static Future<bool?> invokeBool({
    required String clazz,
    required String method,
    Map<String, dynamic> arguments = const {},
  }) async {
    return await SJMethodChannelPlugin.invoke<bool>(
      clazz: clazz,
      method: method,
      arguments: arguments,
    );
  }

  /// 调用native方法
  /// clazz: like "UserInfo"
  /// method:  like "getUserInfo"
  /// arguments: dart 基本数据类型
  /// return: int?
  static Future<int?> invokeInt({
    required String clazz,
    required String method,
    Map<String, dynamic> arguments = const {},
  }) async {
    return await SJMethodChannelPlugin.invoke<int>(
      clazz: clazz,
      method: method,
      arguments: arguments,
    );
  }

  /// 调用native方法
  /// clazz: like "UserInfo"
  /// method:  like "getUserInfo"
  /// arguments: dart 基本数据类型
  /// return: double?
  static Future<double?> invokeDouble({
    required String clazz,
    required String method,
    Map<String, dynamic> arguments = const {},
  }) async {
    return await SJMethodChannelPlugin.invoke<double>(
      clazz: clazz,
      method: method,
      arguments: arguments,
    );
  }

  /// 调用native方法
  /// clazz: like "UserInfo"
  /// method:  like "getUserInfo"
  /// arguments: dart 基本数据类型
  /// return: void
  static Future<void> invokeVoid({
    required String clazz,
    required String method,
    Map<String, dynamic> arguments = const {},
  }) async {
    await SJMethodChannelPlugin.invoke<void>(
      clazz: clazz,
      method: method,
      arguments: arguments,
    );
  }
}
