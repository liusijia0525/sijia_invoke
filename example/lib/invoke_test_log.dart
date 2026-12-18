import 'dart:convert';
import 'dart:developer' as developer;

/// 示例诊断只写 Dart 控制台，避免日志本身额外调用原生通道。
class InvokeTestLog {
  static final String runId = DateTime.now().microsecondsSinceEpoch.toString();
  static final Stopwatch _clock = Stopwatch()..start();
  static int _sequence = 0;

  static void write(String event, {String? caseId, Map<String, dynamic> data = const {}}) {
    final time = DateTime.now();
    final sequence = ++_sequence;
    final record = {
      'runId': runId,
      'seq': sequence,
      'timestampUs': time.microsecondsSinceEpoch,
      'sinceStartUs': _clock.elapsedMicroseconds,
      'event': event,
      if (caseId != null) 'caseId': caseId,
      ...data,
    };
    developer.log('[SJInvokeTest] ${jsonEncode(record)}', name: 'sijia_invoke.example', time: time, sequenceNumber: sequence);
  }
}
