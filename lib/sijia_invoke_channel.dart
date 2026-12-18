import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:sijia_base_kit/log/log.dart';
import 'package:sijia_invoke/ffi/ffi.dart';
import 'package:sijia_base_kit/sijia_base_kit.dart';

/// FFI
class SJInvokeChannel {
  static const _methodCodec = StandardMethodCodec();
  static const _messageCodec = StandardMessageCodec();

  /// clazz: like "UserInfo"
  /// method:  like "getUserInfo"
  /// arguments: dart 基本数据类型，在native侧会转换成对应类型
  ///（转换具体可查询：https://flutter.cn/docs/development/platform-integration/platform-channels?tab=type-mappings-swift-tab 平台通道数据类型及编解码器）
  static Map? invoke({
    required String clazz,
    required String method,
    Map<String, dynamic> arguments = const {},
  }) {
    try {
      final String channel = clazz;
      final ByteData message = _methodCodec.encodeMethodCall(MethodCall(method, arguments));
      final ByteData? response = SendMessageWrapper.sendMessageToPlatform(channel, message);
      if (response != null) {
        final dynamic result = _methodCodec.decodeEnvelope(response);
        if (result is Map) {
          return result;
        } else if (result is String) {
          final dynamic decoded = jsonDecode(result);
          if (decoded is Map) {
            return decoded;
          }
          SJLog.e('invoke($clazz, $method), decoded string is not map, value=$decoded', null, tag: 'SijiaFFI');
        } else {
          SJLog.e('invoke($clazz, $method), result=${result.toString()}', null, tag: 'SijiaFFI');
        }
      }
    } catch (e) {
      SJLog.e('SJInvokeChannel:: invoke() is error=${e.toString()}', {'clazz': clazz, 'method': method, 'arguments': arguments}, tag: 'SijiaFFI');
    }
    return null;
  }
}
