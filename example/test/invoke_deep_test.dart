import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:io';
import 'dart:typed_data' show TypedData;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sijia_base_kit/sijia_base_kit.dart' show SJBaseKit;
import 'package:sijia_invoke/ffi/byte_utils.dart' show encodeMessageLength;
import 'package:sijia_invoke/ffi/ffi.dart';
import 'package:sijia_invoke/sijia_invoke_channel.dart';
import 'package:sijia_invoke/sijia_method_channel.dart';

const _methodChannelClass = 'TestMethodChannel';
const _invokeChannelClass = 'TestInvokeChannel';

void main() {
  if (Platform.environment['FLUTTER_TEST'] == 'true') return;
  WidgetsFlutterBinding.ensureInitialized();
  SJBaseKit.initialize();
  SJMethodChannelPlugin.printDebugLog = true;
  SJMethodChannelPlugin.setMethodCallHandler();
  final suite = _DeepSuite();
  SJMethodHandlers.addMethodHandler(_DeepHandler(suite));
  runApp(_DeepView(suite));
  WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(suite.run()));
}

class _DeepHandler extends SJMethodHandler {
  // Native roundTripDart uses the example's established handler name.
  _DeepHandler(this.suite) : super('TestDartMethodHandler');
  final _DeepSuite suite;

  @override
  Future<dynamic> onMethodCall(String method, Map arguments) async {
    final id = arguments['requestId'] as String;
    suite.callbacks.update(id, (n) => n + 1, ifAbsent: () => 1);
    if (arguments['delayMs'] is int) {
      await Future<void>.delayed(Duration(milliseconds: arguments['delayMs'] as int));
    }
    if (method == 'error') {
      throw PlatformException(code: 'deep_dart_error', message: 'expected deep test error');
    }
    if (method != 'echo' && method != 'sum') {
      throw MissingPluginException('Unknown Dart deep test method');
    }
    if (method == 'sum') {
      return (arguments['a'] as num) + (arguments['b'] as num);
    }
    return <String, dynamic>{
      'value': arguments['value'],
      'requestId': arguments['requestId'],
      'callbackThread': 'dart',
    };
  }
}

class _DeepSuite with WidgetsBindingObserver {
  final runId = DateTime.now().microsecondsSinceEpoch.toString();
  final phase = ValueNotifier('starting');
  final groups = <String>[];
  final checks = <Map<String, dynamic>>[];
  final asyncErrors = <String>[];
  final lifecycle = <String>[];
  final callbacks = <String, int>{};
  final expectedCallbacks = <String>{};

  String get methodClass => Platform.isAndroid ? 'DeepMethodChannel' : _methodChannelClass;
  String get ffiClass => Platform.isAndroid ? 'DeepInvokeChannel' : _invokeChannelClass;
  String get sumDispatch => Platform.isAndroid ? 'reflection' : 'selector';
  String get echoDispatch => Platform.isAndroid ? 'reflection' : 'fallback';

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    lifecycle.add(state.name);
    debugPrintSynchronously('[SJInvokeLifecycle] $runId $state');
  }

  void check(bool condition, String name, [Object? details]) {
    final row = {'group': groups.last, 'name': name, 'passed': condition, if (details != null) 'details': details};
    checks.add(row);
    if (!condition) debugPrintSynchronously('[SJInvokeDeepFailure] ${jsonEncode(row)}');
  }

  Future<void> group(String name, Future<void> Function() body) async {
    groups.add(name);
    phase.value = name;
    final before = checks.length;
    try {
      await body();
      if (checks.length == before) check(false, '$name.no-checks');
    } catch (error, stack) {
      check(false, '$name.unexpected', '$error\n$stack');
    }
  }

  Future<void> expectError(String name, FutureOr<Object?> Function() action, String code, {String? caseId}) async {
    try {
      await Future.sync(action).timeout(const Duration(seconds: 10));
      check(false, name, 'no exception');
    } on PlatformException catch (error) {
      final details = error.details;
      final correlated = caseId == null || (details is Map && details['caseId'] == caseId);
      check(error.code == code && correlated, name, error.code);
    } on MissingPluginException {
      check(code == 'notImplemented', name, 'notImplemented');
    }
  }

  // Publish only complete files. The host matches the ready and report run IDs.
  Future<void> write(String name, Map<String, dynamic> data) async {
    final path = '${Directory.systemTemp.path}/sj-invoke-$name.json';
    final tmp = File('$path.$runId');
    await tmp.writeAsString(jsonEncode({'runId': runId, 'platform': Platform.operatingSystem, ...data}), flush: true);
    await tmp.rename(path);
    debugPrintSynchronously('[SJInvokeFile] $runId $path');
  }

  Future<void> run() async {
    final binding = WidgetsBinding.instance;
    final oldFlutterError = FlutterError.onError;
    final oldDispatcherError = binding.platformDispatcher.onError;
    binding.addObserver(this);
    FlutterError.onError = (details) {
      asyncErrors.add(details.exceptionAsString());
      oldFlutterError?.call(details);
    };
    binding.platformDispatcher.onError = (error, stack) {
      asyncErrors.add('$error\n$stack');
      return true;
    };
    try {
      SJMethodChannelPlugin.printDebugLog = true;
      await group('method', _methodCases);
      await group('ffi', _invokeCases);
      await group('callbacks', _dartRoundTrips);
      await group('codec', _codecCases);
      await group('errors', _boundaryCases);
      await group('concurrent', _concurrentCases);
      await group('worker', _workerCases);
      await group('lifecycle', _lifecycleCases);
      if (Platform.isAndroid) await group('detach', _detachCases);
      await group('pressure', _pressureCases);
      await group('cleanup', () async {
        await Future<void>.delayed(const Duration(milliseconds: 350));
        check(setEquals(callbacks.keys.toSet(), expectedCallbacks) && callbacks.values.every((count) => count == 1), 'dart.exactly-once',
            {'expected': expectedCallbacks.length, 'received': callbacks});
        check(asyncErrors.isEmpty, 'suite.no-async-errors', asyncErrors);
      });
    } finally {
      binding.removeObserver(this);
      FlutterError.onError = oldFlutterError;
      binding.platformDispatcher.onError = oldDispatcherError;
    }
    final failed = checks.where((row) => row['passed'] != true).length;
    final summary = {
      'groups': groups.length,
      'passed': checks.length - failed,
      'failed': failed,
      'dartCallbacks': callbacks.values.fold<int>(0, (a, b) => a + b),
      'lifecycle': lifecycle,
      'asyncErrors': asyncErrors,
    };
    await write('report', {...summary, 'groupNames': groups, 'checks': checks});
    phase.value = 'PASS ${checks.length - failed}  FAIL $failed';
    debugPrintSynchronously('[SJInvokeDeepReport] ${jsonEncode({'runId': runId, ...summary})}');
  }

  Future<Map?> method(String name, [Map<String, dynamic> args = const {}]) =>
      SJMethodChannel.invokeMap(clazz: methodClass, method: name, arguments: args).timeout(const Duration(seconds: 10));

  Map? ffi(String name, [Map<String, dynamic> args = const {}]) => SJInvokeChannel.invoke(clazz: ffiClass, method: name, arguments: args);

  bool envelope(Map? result, String id, String dispatch, {bool synchronous = false}) =>
      result != null &&
      result['caseId'] == id &&
      result['dispatch'] == dispatch &&
      (synchronous && Platform.isAndroid ? result['nativeMainThread'] is bool : result['nativeMainThread'] == true) &&
      (result['nativeElapsedUs'] as num? ?? -1) >= 0;

  Future<void> _methodCases() async {
    for (final entry in {'testMethodChannel': '123', 'testMapMethodChannel': '456'}.entries) {
      final value = await SJMethodChannel.invokeMap(clazz: _methodChannelClass, method: entry.key).timeout(const Duration(seconds: 10));
      check(value?['bbb'] == entry.value, 'method.${entry.key}');
    }
    final text = await SJMethodChannel.invokeString(clazz: _methodChannelClass, method: 'testStringMethodChannel').timeout(const Duration(seconds: 10));
    check(text == 'bbb, 789', 'method.fixed-string');
    await SJMethodChannel.invokeVoid(clazz: _methodChannelClass, method: 'testMethodChannel').timeout(const Duration(seconds: 10));
    final sum = await method('sum', {'caseId': 'm', 'a': -0.5, 'b': 42.5});
    check(envelope(sum, 'm', sumDispatch) && sum?['sum'] == 42, 'method.sum', sum);
    for (final name in [
      'unknown',
      if (Platform.isAndroid) ...['echo', 'roundTripDart']
    ]) {
      await expectError('legacy.missing.$name', () => SJMethodChannel.invoke(clazz: _methodChannelClass, method: name), 'notImplemented');
    }
  }

  Future<void> _invokeCases() async {
    final fallback = SJInvokeChannel.invoke(clazz: _invokeChannelClass, method: 'unknown');
    check(fallback?['aaa'] == '123', 'ffi.legacy-fallback', fallback);
    final sum = ffi('sum', {'caseId': 'f', 'a': 1.25, 'b': -3});
    check(envelope(sum, 'f', sumDispatch, synchronous: true) && sum?['sum'] == -1.75, 'ffi.sum', sum);
    final invalid = ffi('sum', {'a': 'wrong', 'b': 1});
    check(invalid?['Error'] == 'a and b must be numbers', 'ffi.invalid-sum', invalid);
    for (final length in [0, 1, 255, 65536, 0xffffffff]) {
      final data = encodeMessageLength(length);
      check(data.lengthInBytes == 4 && data.getUint32(0, Endian.little) == length, 'ffi.header.$length');
    }
    for (final length in [-1, 0x100000000]) {
      try {
        encodeMessageLength(length);
        check(false, 'ffi.reject.$length');
      } on RangeError {
        check(true, 'ffi.reject.$length');
      }
    }
  }

  Future<Map?> roundTrip(String id, String dartMethod, [Map<String, dynamic> args = const {}]) {
    expectedCallbacks.add(id);
    return method('roundTripDart', {'caseId': id, 'requestId': id, 'dartMethod': dartMethod, ...args});
  }

  bool callback(Map? value, String id, String status) =>
      envelope(value, id, 'fallback') && value?['nativeStatus'] == status && value?['nativeCallbackCount'] == 1 && callbacks[id] == 1;

  Future<void> _dartRoundTrips() async {
    try {
      SJMethodHandlers.addMethodHandler(_DeepHandler(this));
      check(false, 'dart.duplicate-registration');
    } on Exception catch (error) {
      check(error.toString().contains('already exists'), 'dart.duplicate-registration', '$error');
    }
    final success = await roundTrip('success', 'echo', {
      'value': {'text': '回调'}
    });
    check(
        callback(success, 'success', 'success') &&
            _same(success?['dartResult'], {
              'requestId': 'success',
              'value': {'text': '回调'},
              'callbackThread': 'dart',
            }),
        'roundtrip.echo',
        success);
    final error = await roundTrip('error', 'error');
    check(callback(error, 'error', 'error') && error?['errorCode'] == 'deep_dart_error' && error?['errorMessage'] == 'expected deep test error',
        'roundtrip.error', error);
    final missing = await roundTrip('missing', 'missing');
    check(callback(missing, 'missing', 'notImplemented'), 'roundtrip.not-implemented', missing);
    final sum = await roundTrip('sum', 'sum', {'a': 20, 'b': 22});
    check(callback(sum, 'sum', 'success') && sum?['dartResult'] == 42, 'roundtrip.sum-after-error', sum);
  }

  Future<void> _codecCases() async {
    final cases = <String, Object?>{
      'null': null,
      'empty': '',
      'unicode': '中文 % \u0000 \u{1f600}',
      'nested': {
        '空': null,
        'values': [true, false, -2.25, 9007199254740993],
        'items': <String, dynamic>{}
      },
      'i32': Int32List.fromList([-2147483648, 0, 2147483647]),
      'i64': Int64List.fromList([-9007199254740993, 9007199254740993]),
      'f32': Float32List.fromList([1.25, -1.5]),
      'f64': Float64List.fromList([-1e100, 1e-100]),
      for (final size in [0, 253, 254, 65535, 65536, 262144]) 'bytes.$size': _bytes(size, size),
    };
    for (final item in cases.entries) {
      final args = {'caseId': item.key, 'value': item.value};
      final m = await method('echo', args);
      final f = ffi('echo', args);
      check(envelope(m, item.key, echoDispatch) && m!.containsKey('value') && _same(m['value'], item.value), 'method.${item.key}');
      check(envelope(f, item.key, echoDispatch, synchronous: true) && f!.containsKey('value') && _same(f['value'], item.value), 'ffi.${item.key}');
    }
  }

  Future<void> _boundaryCases() async {
    const wire = MethodChannel('sijia_invoke/MethodChannel');
    const invalid = 'sijia_invoke_invalid_arguments';
    await expectError('method.wire', () => wire.invokeMethod('other'), 'notImplemented');
    await expectError('method.invalid-class', () => SJMethodChannel.invoke(clazz: 'MissingClass', method: 'echo'), 'notImplemented');
    await expectError('method.empty-class', () => SJMethodChannel.invoke(clazz: '', method: 'echo'), invalid);
    await expectError('method.empty-method', () => method(''), invalid);
    await expectError('method.invalid-sum', () => method('sum', {'a': 'not a number'}), 'example_invalid_arguments');
    await expectError('method.missing-dart-method', () => method('roundTripDart'), 'example_invalid_arguments');
    await expectError('method.native-error', () => method('testError', {'caseId': 'err'}), 'example_native_error', caseId: 'err');
    const codec = StandardMethodCodec();
    Object? raw(String channel, String name, Object args) =>
        codec.decodeEnvelope(SendMessageWrapper.sendMessageToPlatform(channel, codec.encodeMethodCall(MethodCall(name, args)))!);
    await expectError(
        'ffi.error-envelope', () => raw('MissingClass', 'echo', {}), Platform.isAndroid ? 'sijia_invoke_channel_not_found' : 'SJInvokeChannelRegistrar');
    await expectError('ffi.invalid-arguments', () => raw(ffiClass, 'echo', []), invalid);
    await expectError('ffi.empty-method', () => raw(ffiClass, '', {}), invalid);
    check(SJInvokeChannel.invoke(clazz: 'MissingClass', method: 'echo') == null, 'ffi.missing-class-null');
    check(SJInvokeChannel.invoke(clazz: '$ffiClass\u0000suffix', method: 'echo') == null, 'ffi.no-nul-truncation');
    if (Platform.isAndroid) {
      await expectError('method.bad-wire-payload', () => wire.invokeMethod('invoke', []), invalid);
      await expectError('method.handler-threw', () => method('throwHandler'), 'sijia_invoke_handler_error');
      await expectError('ffi.handler-threw', () => raw(ffiClass, 'throwHandler', {}), 'sijia_invoke_handler_error');
    } else {
      await expectError('method.selector-colon', () => method('sum:'), invalid);
      await expectError('ffi.selector-colon', () => raw(ffiClass, 'sum:', {}), invalid);
    }
    check(ffi('echo', {'value': 'after'})?['value'] == 'after', 'ffi.recovers');
    check((await method('echo', {'value': 'after'}))?['value'] == 'after', 'method.recovers');
  }

  Future<void> _concurrentCases() async {
    await Future.wait(List.generate(24, (i) async {
      final id = 'parallel-$i';
      final args = {
        'value': {
          'index': i,
          'nested': [i, null]
        },
        'caseId': id
      };
      final response = await method('echo', args);
      check(envelope(response, id, echoDispatch) && _same(response?['value'], args['value']), 'method.$id');
      final reply = await roundTrip(id, 'echo', {...args, 'delayMs': (23 - i) * 4});
      final result = reply?['dartResult'];
      check(callback(reply, id, 'success') && result is Map && result['requestId'] == id && _same(result['value'], args['value']), 'callback.$id');
    }));
  }

  Future<void> _workerCases() async {
    final channel = ffiClass;
    final responses = await Future.wait(List.generate(4, (i) => Isolate.run(() => _worker(channel, i)))).timeout(const Duration(seconds: 20));
    for (final item in responses.asMap().entries) {
      check(item.value, 'ffi.worker.${item.key}');
    }
  }

  Future<void> _lifecycleCases() async {
    final start = lifecycle.length;
    await write('ready', {'state': WidgetsBinding.instance.lifecycleState?.name});
    final timer = Stopwatch()..start();
    while (timer.elapsed < const Duration(seconds: 60)) {
      final events = lifecycle.skip(start).toList();
      final hidden = events.indexOf('hidden');
      if (hidden >= 0 && events.skip(hidden + 1).contains('resumed')) break;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final events = lifecycle.skip(start).toList();
    final hidden = events.indexOf('hidden');
    check(hidden >= 0 && events.skip(hidden + 1).contains('resumed'), 'lifecycle.hidden-resumed', events);
    if (!Platform.isMacOS) check(events.contains('paused'), 'lifecycle.paused', events);
    final reply = await roundTrip('resume', 'sum', {'a': 7, 'b': 6});
    check(callback(reply, 'resume', 'success') && reply?['dartResult'] == 13, 'resume.roundtrip');
    check(ffi('sum', {'a': 7, 'b': 6})?['sum'] == 13, 'resume.ffi');
  }

  Future<void> _detachCases() async {
    expectedCallbacks.add('detach');
    final result = await method('detachPending');
    check(result?['errorCode'] == 'sijia_invoke_engine_detached' && result?['callbackCount'] == 1 && callbacks['detach'] == 1, 'detach.pending-cancelled-once',
        result);
    final rebound = await roundTrip('rebound', 'sum', {'a': 11, 'b': 12});
    check(callback(rebound, 'rebound', 'success') && rebound?['dartResult'] == 23, 'detach.rebind');
  }

  Future<void> _pressureCases() async {
    const codec = StandardMethodCodec();
    final original = _bytes(8192, 17);
    final retained = SendMessageWrapper.sendMessageToPlatform(ffiClass, codec.encodeMethodCall(MethodCall('echo', {'value': original})));
    for (var i = 0; i < 64; i++) {
      final id = 'pressure-$i';
      final value = {'index': i, 'text': 'pressure 中文', 'bytes': _bytes(8192, i)};
      final args = {'caseId': id, 'value': value};
      final f = ffi('echo', args);
      check(f?['caseId'] == id && _same(f?['value'], value), 'ffi.$id');
      final m = await method('echo', args);
      check(m?['caseId'] == id && _same(m?['value'], value), 'method.$id');
      final reply = await roundTrip(id, 'sum', {'a': i, 'b': -2});
      check(callback(reply, id, 'success') && reply?['dartResult'] == i - 2, 'roundtrip.$id');
    }
    // Decode the first envelope only after subsequent calls have reused native buffers.
    final first = codec.decodeEnvelope(retained!);
    check(first is Map && _same(first['value'], original), 'ffi.retained-copy');
  }
}

Uint8List _bytes(int size, int seed) => Uint8List.fromList(List.generate(size, (j) => (seed + j) & 255));

bool _same(dynamic a, dynamic b) {
  if (a is Map && b is Map) return a.length == b.length && a.keys.every((k) => b.containsKey(k) && _same(a[k], b[k]));
  if (a is TypedData || b is TypedData) {
    if (a is! TypedData || b is! TypedData || a.elementSizeInBytes != b.elementSizeInBytes) return false;
    return (a is Uint8List && b is Uint8List && listEquals(a, b)) ||
        (a is Int32List && b is Int32List && listEquals(a, b)) ||
        (a is Int64List && b is Int64List && listEquals(a, b)) ||
        (a is Float32List && b is Float32List && listEquals(a, b)) ||
        (a is Float64List && b is Float64List && listEquals(a, b));
  }
  if (a is List && b is List) return a.length == b.length && a.asMap().entries.every((e) => _same(e.value, b[e.key]));
  return a.runtimeType == b.runtimeType && a == b;
}

bool _worker(String channel, int worker) {
  for (var i = 0; i < 16; i++) {
    final id = 'worker-$worker-$i';
    final value = _bytes(4096, worker * 16 + i);
    final result = SJInvokeChannel.invoke(clazz: channel, method: 'echo', arguments: {'caseId': id, 'value': value});
    if (result?['caseId'] != id || !_same(result?['value'], value) || result?['nativeMainThread'] != !Platform.isAndroid) return false;
  }
  return true;
}

class _DeepView extends StatelessWidget {
  const _DeepView(this.suite);
  final _DeepSuite suite;

  @override
  Widget build(BuildContext context) => MaterialApp(
        initialRoute: '/',
        home: Scaffold(
          appBar: AppBar(title: const Text('sijia_invoke deep test')),
          body: ValueListenableBuilder<String>(
            valueListenable: suite.phase,
            builder: (_, phase, child) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(phase),
                for (final row in suite.checks) Text("${row['passed'] == true ? 'PASS' : 'FAIL'} ${row['name']}"),
              ],
            ),
          ),
        ),
      );
}
