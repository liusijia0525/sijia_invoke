import 'package:flutter/services.dart';
import 'package:sijia_invoke/sijia_method_channel.dart';

import 'invoke_test_log.dart';

class TestDartMethodHandler extends SJMethodHandler {
  TestDartMethodHandler() : super('TestDartMethodHandler');

  @override
  Future<dynamic> onMethodCall(final String method, final Map arguments) async {
    final caseId = arguments['caseId'] as String?;
    InvokeTestLog.write('dart.handler.received', caseId: caseId, data: {'method': method, 'arguments': arguments});
    switch (method) {
      case 'sum':
        final a = arguments['a'];
        final b = arguments['b'];
        if (a is! num || b is! num) {
          throw PlatformException(code: 'example_invalid_arguments', message: 'a and b must be numbers');
        }
        return {'caseId': caseId, 'sum': a + b};
      case 'throwForTest':
        throw PlatformException(code: 'example_dart_error', message: 'Expected Dart error', details: {'caseId': caseId});
      default:
        throw MissingPluginException('Unknown Dart test method: $method');
    }
  }
}
