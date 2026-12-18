import 'dart:ffi' as ffi;
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:sijia_base_kit/sijia_base_kit.dart';
import 'package:sijia_invoke/ffi/byte_utils.dart';

import '../sijia_invoke_bindings_generated.dart';

const String _libName = 'sijia_invoke';

final bool _isHarmonyOS = () {
  return Platform.operatingSystem == 'ohos';
}();

/// The dynamic library in which the symbols for [SijiaInvokeBindings] can be found.
final ffi.DynamicLibrary _dylib = () {
  if (Platform.isWindows) {
    return ffi.DynamicLibrary.open('$_libName.dll');
  } else if (Platform.isIOS || Platform.isMacOS) {
    return ffi.DynamicLibrary.open('$_libName.framework/$_libName');
  } else if (Platform.isAndroid || Platform.isLinux) {
    return ffi.DynamicLibrary.open('lib$_libName.so');
  } else if (_isHarmonyOS) {
    return ffi.DynamicLibrary.open('lib$_libName.so');
  }
  throw UnsupportedError('Unknown platform: ${Platform.operatingSystem}');
}();

/// The bindings to the native functions in [_dylib].
final SijiaInvokeBindings _bindings = SijiaInvokeBindings(_dylib);

class SendMessageWrapper {
  static ByteData? sendMessageToPlatform(String channel, ByteData data) {
    // check data size
    if (data.lengthInBytes > kMaxMessageSizeBytes) {
      throw Exception("$channel:${data.lengthInBytes} is too big, maximum message size is $kMaxMessageSizeBytes bytes");
    }

    ffi.Pointer<ffi.Char>? channelPtr;
    ffi.Pointer<ffi.Uint8>? byteArrayPtr;
    ffi.Pointer<ffi.Uint8>? resultPtr;
    try {
      // send message to platform
      channelPtr = toCharPointer(channel);
      byteArrayPtr = toPointer(data);
      resultPtr = _bindings.send_message_to_platform(channelPtr, byteArrayPtr);
      if (resultPtr == ffi.nullptr) {
        SJLog.e('sendMessageToPlatform(), resultPtr is nullptr', null, tag: 'SijiaFFI');
        throw Exception("$channel: resultPtr is nullptr");
      }

      // parse result data
      return fromPointer(resultPtr);
    } catch (e) {
      SJLog.e('sendMessageToPlatform(), error=${e.toString()}', null, tag: 'SijiaFFI');
      rethrow;
    } finally {
      if (channelPtr != null) {
        malloc.free(channelPtr);
      }
      if (byteArrayPtr != null) {
        malloc.free(byteArrayPtr);
      }
      if ((Platform.isIOS || Platform.isAndroid || _isHarmonyOS) && resultPtr != null && resultPtr != ffi.nullptr) {
        // iOS、Android 和鸿蒙返回独立的 malloc 缓冲区；复制后（包括解析抛错时）释放。
        // macOS 仍借用原生 autorelease 缓冲区，不在这里释放。
        malloc.free(resultPtr);
      }
    }
  }
}
