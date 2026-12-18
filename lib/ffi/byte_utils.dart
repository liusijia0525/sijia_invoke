import 'dart:ffi' as ffi;
import 'dart:typed_data';
import 'package:ffi/ffi.dart';
import 'package:sijia_base_kit/sijia_base_kit.dart';

const int kSizeBytes = 4;
const int kMaxMessageSizeBytes = 0xffffffff;

/// 编码四字节长度头，先拒绝无法由 uint32 表示的长度。
ByteData encodeMessageLength(int length) {
  RangeError.checkValueInInterval(length, 0, kMaxMessageSizeBytes, 'length');
  final header = ByteData(kSizeBytes);
  header.setUint32(0, length, Endian.little);
  return header;
}

/// Data to Pointer
ffi.Pointer<ffi.Uint8> toPointer(ByteData byteData) {
  //write size
  int length = byteData.lengthInBytes;
  final ByteData lengthByte = encodeMessageLength(length);
  ffi.Pointer<ffi.Uint8> resultPtr = malloc(length + kSizeBytes);
  for (int i = 0; i < length + kSizeBytes; i++) {
    if (i < kSizeBytes) {
      resultPtr[i] = lengthByte.getUint8(i);
    } else {
      resultPtr[i] = byteData.getUint8(i - kSizeBytes);
    }
  }
  return resultPtr;
}

/// Pointer to Data
ByteData fromPointer(ffi.Pointer<ffi.Uint8> resultPtr) {
  ByteData lengthBytes = ByteData.sublistView(resultPtr.asTypedList(kSizeBytes));
  int length = lengthBytes.getUint32(0, Endian.little);
  SJLog.d('byte_utils:: fromPointer(), length=$length', null, tag: 'SijiaFFI');
  // Native
  final Uint8List nativeBytes = resultPtr.asTypedList(kSizeBytes + length);
  // Copy bytes to Dart-managed memory, avoid use-after-free on native pointer.
  final Uint8List copiedBytes = Uint8List.fromList(
    nativeBytes.sublist(kSizeBytes, kSizeBytes + length),
  );
  // Result CopiedBytes
  ByteData result = ByteData.sublistView(copiedBytes);
  return result;
}

/// String to Pointer
ffi.Pointer<ffi.Char> toCharPointer(String str) {
  // 原生通道名以 NUL 结尾，嵌入 NUL 会截断名称并可能误调用前缀通道。
  if (str.contains('\u0000')) {
    throw ArgumentError.value(str, 'str', 'must not contain NUL characters');
  }
  ffi.Pointer<ffi.Char> ptr = str.toNativeUtf8().cast<ffi.Char>();
  return ptr;
}

/// Pointer to String
String fromCharPointer(ffi.Pointer<ffi.Char> ptr, ffi.Int length) {
  return "";
}
