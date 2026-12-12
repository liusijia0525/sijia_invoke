import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';

/// 调用方开启日志后才使用的通道诊断工具。
class SJMethodChannelTrace {
  static int _nextCallId = 0;
  static int _nextLogSequence = 0;

  static Future<T> methodCall<T>({
    required String direction,
    required Map<String, dynamic> details,
    required Future<T> Function() invoke,
  }) async {
    final int callId = ++_nextCallId;
    final stopwatch = Stopwatch();
    void log(String phase, Map<String, dynamic> extra) {
      _log(
        'call[$callId] $phase',
        {...details, 'elapsedUs': stopwatch.elapsedMicroseconds, ...extra},
        direction: direction,
        source: 'SJMethodChannelPlugin',
      );
    }

    log('start', const {});
    stopwatch.start();
    try {
      final T result = await invoke();
      stopwatch.stop();
      log('success', {'result': result});
      return result;
    } catch (error, stackTrace) {
      stopwatch.stop();
      log('error', {'errorType': error.runtimeType.toString(), 'error': error.toString(), 'stackTrace': stackTrace.toString()});
      rethrow;
    } finally {
      stopwatch.stop();
    }
  }

  static void handlerAdded(String name) {
    _log(
      'addMethodHandler(), handler=$name',
      const {},
      direction: 'native_invoke_flutter',
      source: 'SJMethodHandlers',
    );
  }

  static void _log(
    String message,
    Map<String, dynamic> details, {
    required String direction,
    required String source,
  }) {
    if (!kDebugMode) {
      return;
    }
    final sequence = ++_nextLogSequence;
    final time = DateTime.now();
    final data = {...details, 'sequence': sequence, 'timestampUs': time.microsecondsSinceEpoch};
    developer.log('[sijia_invoke][$direction][$source] $message $data', name: 'sijia_invoke', time: time, sequenceNumber: sequence);
  }
}
