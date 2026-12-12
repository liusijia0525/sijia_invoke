import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sijia_base_kit/sijia_base_kit.dart';
import 'package:sijia_invoke/sijia_invoke_channel.dart';
import 'package:sijia_invoke/sijia_method_channel.dart';
import 'package:flutter/material.dart';

import 'TestDartMethodHandler.dart';
import 'invoke_test_log.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SJBaseKit.setup();
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  static final bool _isHarmonyOS = Platform.operatingSystem == 'ohos';
  final List<String> _results = [];
  bool _running = true;
  int _passed = 0;
  int _failed = 0;

  @override
  void initState() {
    super.initState();
    SJMethodChannelPlugin.enableLogging(kDebugMode);
    SJMethodChannelPlugin.setMethodCallHandler();
    SJMethodHandlers.addMethodHandler(TestDartMethodHandler());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_runTests());
    });
  }

  Future<void> _runTests() async {
    if (!_isHarmonyOS && defaultTargetPlatform != TargetPlatform.iOS && defaultTargetPlatform != TargetPlatform.macOS) {
      InvokeTestLog.write('suite.skip', data: {'reason': 'These diagnostic cases require the iOS, macOS or HarmonyOS test handlers'});
      if (mounted) {
        setState(() {
          _running = false;
          _results.add('请在 iOS、macOS 或鸿蒙运行这组诊断用例');
        });
      }
      return;
    }
    final platform = _isHarmonyOS ? 'HarmonyOS' : (defaultTargetPlatform == TargetPlatform.macOS ? 'macOS' : 'iOS');
    final sumDispatch = _isHarmonyOS ? 'fallback' : 'selector';
    InvokeTestLog.write('suite.start', data: {'platform': platform, 'startedAfterFirstFrame': true, 'timeoutSeconds': 10});

    await _runCase('method.cold.echo', () async {
      await _checkEcho('method.cold.echo');
    });
    await _runCase('ffi.sum', () {
      final result = _map(SJInvokeChannel.invoke(clazz: 'TestInvokeChannel', method: 'sum', arguments: {'caseId': 'ffi.sum', 'a': 20, 'b': 22}));
      _checkNative(result, 'ffi.sum', sumDispatch);
      _require(result['sum'] == 42, 'Expected FFI sum=42, received $result');
    });
    await _runCase('ffi.fallback.echo', () {
      final value = {
        'items': [
          1,
          true,
          null,
          '中文',
          {'text': '100%'},
        ],
        'nested': {'empty': '', 'enabled': false},
      };
      final result = _map(SJInvokeChannel.invoke(clazz: 'TestInvokeChannel', method: 'echo', arguments: {'caseId': 'ffi.fallback.echo', 'value': value}));
      _checkNative(result, 'ffi.fallback.echo', 'fallback');
      _require(_same(result['value'], value), 'FFI nested echo did not preserve the input');
    });
    await _runCase('method.sum', () async {
      final result = _map(await SJMethodChannel.invokeMap(clazz: 'TestMethodChannel', method: 'sum', arguments: {'caseId': 'method.sum', 'a': 20, 'b': 22}));
      _checkNative(result, 'method.sum', sumDispatch);
      _require(result['sum'] == 42, 'Expected native sum=42, received $result');
    });
    await _runCase('method.native-error', () async {
      try {
        await SJMethodChannel.invoke<dynamic>(clazz: 'TestMethodChannel', method: 'testError', arguments: {'caseId': 'method.native-error'});
      } on PlatformException catch (error) {
        _require(error.code == 'example_native_error', 'Unexpected native error code: ${error.code}');
        InvokeTestLog.write('expected.error', caseId: 'method.native-error', data: {'code': error.code});
        return;
      }
      throw StateError('Expected PlatformException from native handler');
    });
    await _runCase('method.unknown-method', () async {
      try {
        await SJMethodChannel.invoke<dynamic>(clazz: 'TestMethodChannel', method: 'missingMethodForTest', arguments: {'caseId': 'method.unknown-method'});
      } on MissingPluginException {
        InvokeTestLog.write('expected.notImplemented', caseId: 'method.unknown-method');
        return;
      }
      throw StateError('Expected MissingPluginException for an unknown method');
    });
    await _runCase('method.unknown-handler', () async {
      try {
        final value = await SJMethodChannel.invoke<dynamic>(clazz: 'MissingHandlerForTest', method: 'echo', arguments: {'caseId': 'method.unknown-handler'});
        throw StateError('Unknown handler was reported as success: $value');
      } on MissingPluginException {
        InvokeTestLog.write('expected.notImplemented', caseId: 'method.unknown-handler');
      } on PlatformException catch (error) {
        InvokeTestLog.write('expected.error', caseId: 'method.unknown-handler', data: {'code': error.code});
      }
    });
    await _runCase('native.sum', () async {
      final result = _map(
        await SJMethodChannel.invokeMap(
          clazz: 'TestMethodChannel',
          method: 'roundTripDart',
          arguments: {'caseId': 'native.sum', 'dartMethod': 'sum', 'a': 20, 'b': 22},
        ),
      );
      _checkCallback(result, 'native.sum', 'success');
      final dartResult = _map(result['dartResult']);
      _require(dartResult['caseId'] == 'native.sum' && dartResult['sum'] == 42, 'Unexpected Dart sum: $dartResult');
    });
    await _runCase('native.error', () async {
      final result = _map(
        await SJMethodChannel.invokeMap(
          clazz: 'TestMethodChannel',
          method: 'roundTripDart',
          arguments: {'caseId': 'native.error', 'dartMethod': 'throwForTest'},
        ),
      );
      _checkCallback(result, 'native.error', 'error');
      _require(result['errorCode'] == 'example_dart_error', 'Unexpected Dart error: $result');
    });
    await _runCase('native.not-implemented', () async {
      final result = _map(
        await SJMethodChannel.invokeMap(
          clazz: 'TestMethodChannel',
          method: 'roundTripDart',
          arguments: {'caseId': 'native.not-implemented', 'dartMethod': 'missingMethodForTest'},
        ),
      );
      _checkCallback(result, 'native.not-implemented', 'notImplemented');
    });

    if (_isHarmonyOS) {
      await _runCase('ffi.codec-types', () {
        final value = {
          'bytes': Uint8List.fromList([0, 127, 255]),
          'int32': Int32List.fromList([-2147483648, 2147483647]),
          'int64': Int64List.fromList([-9007199254740993, 9007199254740993]),
          'float64': Float64List.fromList([-1.5, 2.25]),
          'largeInt': 9007199254740993,
          'items': [
            null,
            true,
            {'text': '中文 100%'},
          ],
        };
        final result = _map(SJInvokeChannel.invoke(clazz: 'TestInvokeChannel', method: 'echo', arguments: {'caseId': 'ffi.codec-types', 'value': value}));
        _checkNative(result, 'ffi.codec-types', 'fallback');
        final echoed = _map(result['value']);
        _require(_same(echoed, value), 'FFI codec changed a nested value or int64 precision');
        _require(
          echoed['bytes'] is Uint8List && echoed['int32'] is Int32List && echoed['int64'] is Int64List && echoed['float64'] is Float64List,
          'FFI codec did not preserve typed arrays',
        );
      });
      await _runCase('ffi.background-isolate', () async {
        final result = _map(
          await Isolate.run(
            () => SJInvokeChannel.invoke(clazz: 'TestInvokeChannel', method: 'echo', arguments: {'caseId': 'ffi.background-isolate', 'value': 'worker 中文'}),
          ),
        );
        _checkNative(result, 'ffi.background-isolate', 'fallback');
        _require(result['value'] == 'worker 中文', 'Unexpected worker isolate result');
      });
      await _runCase('ffi.native-error', () => _expectFfiErrorMap('TestInvokeChannel', 'testError', 'example_native_error'));
      await _runCase('ffi.handler-exception', () => _expectFfiErrorMap('TestInvokeChannel', 'throwForTest', 'example_native_exception'));
      await _runCase('ffi.unknown-handler', () => _expectFfiErrorMap('MissingHandlerForTest', 'echo', 'MissingHandlerForTest'));
      await _runCase('method.handler-exception', () async {
        try {
          await SJMethodChannel.invoke<dynamic>(clazz: 'TestMethodChannel', method: 'throwForTest');
        } on PlatformException catch (error) {
          _require(error.code == 'sijia_invoke_handler_error', 'Unexpected handler exception code: ${error.code}');
          return;
        }
        throw StateError('Expected PlatformException for a native handler exception');
      });
    }

    InvokeTestLog.write('warmup.wait', data: {'milliseconds': 1000, 'includedInCaseTiming': false});
    await Future<void>.delayed(const Duration(seconds: 1));
    for (var i = 1; i <= 3; i++) {
      final caseId = 'method.warm.echo.$i';
      await _runCase(caseId, () => _checkEcho(caseId));
    }
    InvokeTestLog.write('suite.summary', data: {'passed': _passed, 'failed': _failed, 'total': _passed + _failed});
    if (mounted) {
      setState(() => _running = false);
    }
  }

  Future<void> _runCase(String caseId, FutureOr<void> Function() run) async {
    final stopwatch = Stopwatch()..start();
    InvokeTestLog.write('case.start', caseId: caseId);
    String line;
    try {
      await Future<void>.sync(run).timeout(const Duration(seconds: 10));
      stopwatch.stop();
      _passed++;
      line = 'PASS $caseId';
      InvokeTestLog.write('case.pass', caseId: caseId, data: {'totalUs': stopwatch.elapsedMicroseconds});
    } catch (error, stackTrace) {
      stopwatch.stop();
      _failed++;
      line = 'FAIL $caseId: $error';
      InvokeTestLog.write(
        'case.fail',
        caseId: caseId,
        data: {'totalUs': stopwatch.elapsedMicroseconds, 'error': error.toString(), 'stackTrace': stackTrace.toString()},
      );
    }
    if (mounted) {
      setState(() => _results.add(line));
    }
  }

  Future<void> _checkEcho(String caseId) async {
    final value = {
      'message': 'hello 中文 100%',
      'items': [1, null, true],
    };
    final result = _map(await SJMethodChannel.invokeMap(clazz: 'TestMethodChannel', method: 'echo', arguments: {'caseId': caseId, 'value': value}));
    _checkNative(result, caseId, 'fallback');
    _require(_same(result['value'], value), 'Native echo did not preserve the input');
  }

  void _expectFfiErrorMap(String clazz, String method, String message) {
    final response = _map(SJInvokeChannel.invoke(clazz: clazz, method: method));
    _require(response['code'] == -1, 'Expected FFI error code -1, received $response');
    _require(response['error'] is String && (response['error'] as String).contains(message), 'Unexpected FFI error: $response');
  }

  void _checkNative(Map result, String caseId, String dispatch) {
    InvokeTestLog.write('native.observed', caseId: caseId, data: {'result': result});
    _require(result['caseId'] == caseId, 'Native caseId mismatch: $result');
    _require(result['dispatch'] == dispatch, 'Unexpected native dispatch: $result');
    _require(result['nativeMainThread'] == true, 'Native handler did not run on the main thread');
    _require(result['nativeElapsedUs'] is num && result['nativeElapsedUs'] >= 0, 'Missing native handler timing');
  }

  void _checkCallback(Map result, String caseId, String status) {
    InvokeTestLog.write('native.callback.observed', caseId: caseId, data: {'result': result});
    _require(result['caseId'] == caseId, 'Native callback caseId mismatch');
    _require(result['nativeStatus'] == status, 'Unexpected native callback status: $result');
    _require(result['nativeCallbackCount'] == 1, 'Unexpected native callback count: $result');
    _require(result['nativeMainThread'] == true, 'Native callback did not run on the main thread');
    _require(result['nativeElapsedUs'] is num && result['nativeElapsedUs'] >= 0, 'Missing native callback timing');
  }

  Map _map(dynamic value) {
    _require(value is Map, 'Expected Map, received $value');
    return value as Map;
  }

  void _require(bool condition, String message) {
    if (!condition) {
      throw StateError(message);
    }
  }

  bool _same(dynamic a, dynamic b) {
    if (a is Map && b is Map) {
      return a.length == b.length && a.keys.every((key) => b.containsKey(key) && _same(a[key], b[key]));
    }
    if (a is List && b is List) {
      return a.length == b.length && Iterable<int>.generate(a.length).every((i) => _same(a[i], b[i]));
    }
    return a == b;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('sijia_invoke checks')),
        body: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Text(_running ? 'Running… PASS $_passed / FAIL $_failed' : 'Complete: PASS $_passed / FAIL $_failed'),
            const SizedBox(height: 12),
            ..._results.map((line) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(line))),
          ],
        ),
      ),
    );
  }
}
