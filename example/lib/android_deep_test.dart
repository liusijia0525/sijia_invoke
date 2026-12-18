import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sijia_base_kit/sijia_base_kit.dart' show SJBaseKit;
import 'package:sijia_invoke/ffi/ffi.dart';
import 'package:sijia_invoke/sijia_invoke_channel.dart';
import 'package:sijia_invoke/sijia_method_channel.dart';

import 'TestDartMethodHandler.dart';

const _package = 'sijia_invoke';
const _host = MethodChannel('sj_deep_test/host');
const _wire = MethodChannel('sijia_invoke/MethodChannel');
const _codec = StandardMethodCodec();
final _suite = _InvokeSuite();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SJBaseKit.initialize();
  _suite.install();
  runApp(_DeepView(_suite));
  WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_suite.boot(false)));
}

@pragma('vm:entry-point')
void deepChildMain() {
  WidgetsFlutterBinding.ensureInitialized();
  SJBaseKit.initialize();
  _suite.install();
  unawaited(_suite.boot(true));
}

Map<dynamic, dynamic> _map(dynamic value) {
  if (value is! Map) throw StateError('Expected Map, got ${value.runtimeType}');
  return value;
}

String _typedKind(Object? value) {
  if (value is Uint8List) return 'u8';
  if (value is Int32List) return 'i32';
  if (value is Int64List) return 'i64';
  if (value is Float32List) return 'f32';
  if (value is Float64List) return 'f64';
  return value is List ? 'list' : '';
}

bool _same(dynamic a, dynamic b) {
  if (a is Map && b is Map) {
    return a.length == b.length && a.keys.every((key) => b.containsKey(key) && _same(a[key], b[key]));
  }
  if (a is List && b is List) {
    return _typedKind(a) == _typedKind(b) && a.length == b.length && List.generate(a.length, (i) => i).every((i) => _same(a[i], b[i]));
  }
  if (a is double && b is double && a.isNaN && b.isNaN) return true;
  return a == b;
}

Map<String, dynamic> _ffiWorker(Map<String, dynamic> input) {
  final count = input['iterations'] as int? ?? 1;
  var success = 0;
  var rejected = 0;
  var wrong = 0;
  for (var i = 0; i < count; i++) {
    final value = {'marker': input['marker'], 'index': i, 'text': 'worker 中文 100% 😀'};
    final response = SJInvokeChannel.invoke(clazz: 'DeepInvokeChannel', method: 'echo', arguments: {'value': value});
    if (response == null) {
      rejected++;
    } else {
      success++;
      if (!_same(response['value'], value) || response['nativeMainThread'] != false || response['nativeThreadId'] is! int) wrong++;
    }
  }
  return {'success': success, 'rejected': rejected, 'wrong': wrong, 'iterations': count};
}

// Track the existing MainActivity's real delayed callback; it is independent
// of this suite's probe requests and must finish before quiescent assertions.
class _TrackedLegacyHandler extends TestDartMethodHandler {
  _TrackedLegacyHandler(this.owner);
  final _InvokeSuite owner;
  @override
  Future<dynamic> onMethodCall(String method, Map arguments) async {
    final scheduled = arguments['caseId'] == 'android.native.sum';
    if (scheduled) owner.scheduledLegacyActive++;
    try {
      final value = await super.onMethodCall(method, arguments);
      if (scheduled) owner.scheduledLegacyResult = value;
      return value;
    } finally {
      if (scheduled) {
        owner.scheduledLegacyActive--;
        owner.scheduledLegacyCompleted++;
      }
    }
  }
}

class _DeepDartHandler extends SJMethodHandler {
  _DeepDartHandler(this.owner) : super('DeepDartHandler');
  final _InvokeSuite owner;
  @override
  Future<dynamic> onMethodCall(String method, Map arguments) async {
    owner.dartReceived++;
    final sequence = arguments['sequence'];
    if (arguments['ordered'] == true && sequence is int) owner.arrivalOrder.add(sequence);
    final requestId = arguments['requestId'];
    if (requestId is int) await _host.invokeMethod<void>('probe.dartReceived', {'requestId': requestId});
    final delay = arguments['delayMs'];
    if (delay is int && delay > 0) await Future<void>.delayed(Duration(milliseconds: delay));
    if (method == 'error') {
      throw PlatformException(code: 'deep_expected_dart_error', message: 'Expected diagnostic error', details: {'engineId': owner.engineId});
    }
    if (method == 'nativeEcho') {
      final native =
          _map(await SJMethodChannel.invokeMap(clazz: 'DeepMethodChannel/${owner.engineId}', method: 'echo', arguments: {'value': arguments['value']}));
      return {'engineId': owner.engineId, 'nativeEngineId': native['engineId'], 'value': native['value']};
    }
    if (method != 'echo' && method != 'delay') throw MissingPluginException('Expected diagnostic unknown method');
    return {'engineId': owner.engineId, 'sequence': sequence, 'value': arguments['value'], 'requestId': requestId};
  }
}

class _InvokeSuite {
  final revision = ValueNotifier<int>(0);
  String engineId = 'unbootstrapped';
  String sessionId = '';
  String phase = 'bootstrap';
  String? reportPath;
  bool child = false;
  bool running = false;
  bool ready = false;
  int runIndex = 0;
  int passed = 0;
  int failed = 0;
  int dartReceived = 0;
  int activeCases = 0;
  int scheduledLegacyActive = 0;
  int scheduledLegacyCompleted = 0;
  dynamic scheduledLegacyResult;
  final List<int> arrivalOrder = [];
  final List<Map<String, dynamic>> checks = [];
  final List<Map<String, dynamic>> cases = [];
  final List<Map<String, dynamic>> samples = [];
  final List<Map<String, dynamic>> expectedErrors = [];
  final List<String> asyncErrors = [];
  final Set<String> ownedChildren = {};
  Map<String, dynamic>? lastReport;

  void install() {
    SJMethodChannelPlugin.printDebugLog = true;
    SJMethodChannelPlugin.setMethodCallHandler();
    SJMethodHandlers.addMethodHandler(_TrackedLegacyHandler(this));
    SJMethodHandlers.addMethodHandler(_DeepDartHandler(this));
    _host.setMethodCallHandler(_control);
    if (!kReleaseMode) {
      for (final action in ['runAll', 'pressure', 'snapshot', 'heap']) {
        developer.registerExtension('ext.sj_deep_test.$action', (method, params) async {
          final result = await _control(MethodCall(action, params));
          return developer.ServiceExtensionResponse.result(jsonEncode(result));
        });
      }
      developer.registerExtension('ext.sj_deep_test.host', (method, params) async {
        final action = params['method'] ?? 'snapshot';
        if (!['snapshot', 'collect', 'heapSnapshot', 'closeRootAndSnapshot', 'closeRoot', 'detachPlugins', 'backgroundRoundTrip'].contains(action)) {
          return developer.ServiceExtensionResponse.error(developer.ServiceExtensionResponse.invalidParams, 'Unsupported host action: $action');
        }
        try {
          return developer.ServiceExtensionResponse.result(
              jsonEncode(await _host.invokeMethod<dynamic>(action, Map<String, String>.from(params)..remove('method'))));
        } catch (error) {
          return developer.ServiceExtensionResponse.error(developer.ServiceExtensionResponse.extensionError, '$error');
        }
      });
    }
    final oldFlutterError = FlutterError.onError;
    FlutterError.onError = (details) {
      asyncErrors.add(details.exceptionAsString());
      if (oldFlutterError != null) {
        oldFlutterError(details);
      } else {
        FlutterError.presentError(details);
      }
    };
    final oldPlatformError = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      asyncErrors.add(error.toString());
      return oldPlatformError?.call(error, stack) ?? false;
    };
  }

  Future<dynamic> _control(MethodCall call) async {
    final params = call.arguments is Map ? Map<String, dynamic>.from(call.arguments as Map) : <String, dynamic>{};
    switch (call.method) {
      case 'runAll':
      case 'pressure':
        if (ready && !child && !running) unawaited(run(params, pressureOnly: call.method == 'pressure'));
        return state();
      case 'snapshot':
      case 'identity':
        return state();
      case 'heap':
        return await _host.invokeMethod<dynamic>('heapSnapshot');
      default:
        throw MissingPluginException('Unknown test control action');
    }
  }

  Future<void> boot(bool isChild) async {
    child = isChild;
    try {
      Map bootstrap = {};
      for (var attempt = 0; attempt < 40; attempt++) {
        try {
          bootstrap = _map(await _host.invokeMethod<dynamic>('bootstrap'));
          break;
        } on MissingPluginException {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
      engineId = bootstrap['engineId'] as String;
      sessionId = bootstrap['sessionId'] as String;
      await _probe('markEngine', {'engineId': engineId});
      ready = true;
      phase = child ? 'child-ready' : 'ready';
      _log('ready', {'engineId': engineId, 'isChild': child});
      if (!child && const bool.fromEnvironment('SJ_DEEP_AUTORUN', defaultValue: true)) {
        await run({});
      }
    } catch (error, stack) {
      phase = 'bootstrap-error';
      asyncErrors.add('$error');
      _log('bootstrap.error', {'error': '$error', 'stack': '$stack'});
    }
    revision.value++;
  }

  Map<String, dynamic> state() => {
        'package': _package,
        'sessionId': sessionId,
        'engineId': engineId,
        'isChild': child,
        'ready': ready,
        'running': running,
        'phase': phase,
        'runIndex': runIndex,
        'passed': passed,
        'failed': failed,
        'caseCount': cases.length,
        'activeCases': activeCases,
        'dartReceived': dartReceived,
        'scheduledLegacyActive': scheduledLegacyActive,
        'scheduledLegacyCompleted': scheduledLegacyCompleted,
        'asyncErrors': asyncErrors.toList(),
        'reportPath': reportPath,
      };

  void _log(String event, Map<String, dynamic> data) {
    final entry = {'package': _package, 'runIndex': runIndex, 'event': event, ...data};
    debugPrint('[SJDeepTest] ${jsonEncode(entry)}');
    unawaited(_host.invokeMethod<void>('recordEvent', entry).catchError((Object error) {
      debugPrint('[SJDeepTest] recordEvent failed: $error');
    }));
  }

  void check(bool condition, String name, [Map<String, dynamic> data = const {}]) {
    checks.add({'case': name, 'passed': condition, ...data});
    if (condition) {
      passed++;
    } else {
      failed++;
      throw StateError(name);
    }
  }

  Future<void> test(String name, FutureOr<void> Function() action) async {
    activeCases++;
    final failuresBefore = failed;
    final watch = Stopwatch()..start();
    try {
      await Future<void>.sync(action).timeout(const Duration(seconds: 25));
      cases.add({'case': name, 'passed': true, 'elapsedMs': watch.elapsedMilliseconds});
      _log('case', {'case': name, 'passed': true, 'elapsedMs': watch.elapsedMilliseconds});
    } catch (error, stack) {
      if (failed == failuresBefore) {
        failed++;
        checks.add({'case': '$name.execution', 'passed': false, 'error': '$error'});
      }
      cases.add({'case': name, 'passed': false, 'error': '$error', 'stack': '$stack', 'elapsedMs': watch.elapsedMilliseconds});
      _log('case', {'case': name, 'passed': false, 'error': '$error'});
    } finally {
      activeCases--;
      revision.value++;
    }
  }

  Future<Map> _probe(String method, [Map<String, dynamic> args = const {}]) async {
    final value = await _host.invokeMethod<dynamic>('probe.$method', args);
    return value is Map ? value : {'value': value};
  }

  dynamic _ffiRaw(String clazz, String method, [Object? arguments = const <String, Object?>{}]) {
    final reply = SendMessageWrapper.sendMessageToPlatform(clazz, _codec.encodeMethodCall(MethodCall(method, arguments)));
    if (reply == null) throw StateError('JNI returned no response');
    return _codec.decodeEnvelope(reply);
  }

  Future<Map> _snapshot() async => _map(await _host.invokeMethod<dynamic>('snapshot'));
  Future<Map> _nativeEcho(Object? value, {int sequence = 0}) async =>
      _map(await SJMethodChannel.invokeMap(clazz: 'DeepMethodChannel/$engineId', method: 'echo', arguments: {'value': value, 'sequence': sequence}));
  Map _ffiEcho(Object? value, {int sequence = 0}) =>
      _map(SJInvokeChannel.invoke(clazz: 'DeepInvokeChannel', method: 'echo', arguments: {'value': value, 'sequence': sequence}));
  Future<Map> _dartEcho(Object? value, {String? target, int sequence = 0, int delayMs = 0, bool ordered = false, String method = 'echo'}) async =>
      _map(await _probe('invokeDart', {
        if (target != null) 'targetEngineId': target,
        'method': method,
        'arguments': {'value': value, 'sequence': sequence, 'delayMs': delayMs, 'ordered': ordered},
      }));

  Future<void> _expect(String name, Future<dynamic> Function() action, String code) async {
    try {
      await action();
    } catch (error) {
      final actual = error is PlatformException
          ? error.code
          : error is MissingPluginException
              ? 'notImplemented'
              : error.runtimeType.toString();
      check(actual == code, '$name.code', {'expected': code, 'actual': actual});
      expectedErrors.add({'case': name, 'code': actual});
      _log('expected.error', {'case': name, 'passed': true, 'expectedError': actual});
      return;
    }
    check(false, '$name.expected-error');
  }

  Future<void> waitFor(Future<bool> Function() predicate, String label, {int millis = 7000}) async {
    final watch = Stopwatch()..start();
    while (!await predicate()) {
      if (watch.elapsedMilliseconds > millis) throw TimeoutException(label);
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
  }

  Future<void> run(Map<String, dynamic> options, {bool pressureOnly = false}) async {
    if (running || !ready || child) return;
    running = true;
    runIndex++;
    phase = 'tests';
    reportPath = null;
    passed = 0;
    failed = 0;
    checks.clear();
    cases.clear();
    samples.clear();
    expectedErrors.clear();
    arrivalOrder.clear();
    final started = DateTime.now().toUtc().toIso8601String();
    final cycles = _number(options['cycles'], 80, 1, 2000);
    final bytes = _number(options['payloadBytes'], 32768, 1024, 2 * 1024 * 1024);
    _log('run.start', {'cycles': cycles, 'payloadBytes': bytes, 'pressureOnly': pressureOnly});
    try {
      samples.add({'phase': 'before', 'snapshot': await _snapshot(), 'probe': await _probe('snapshot')});
      if (!pressureOnly) {
        await test('legacy.real-handlers', _legacy);
        await test('codec.empty-nested-unicode-int64-typed', _codecCases);
        await test('errors.protocol-native-dart', _errors);
        await test('dart.duplicate-registration', _duplicateDart);
        await test('method.concurrent-and-native-dart-order', _concurrent);
        await test('native.handler-remove-reregister', _reregister);
        await test('ffi.native-result-copy-ownership', _ownership);
        await test('ffi.large-payload', _largePayload);
        await test('ffi.worker-single-engine', _worker);
        await test('plugin.detach-pending-late-reply-rebind', _detachPending);
        await test('multi-engine-isolation-and-destroy-pending', _multiEngine);
      }
      phase = 'pressure';
      await test('pressure.real-method-ffi-callback', () => _pressure(cycles, bytes));
      phase = 'settling';
      await test('quiescent.pending-and-managed-engines', () async {
        await waitFor(() async {
          final sample = await _probe('snapshot');
          return sample['pendingCalls'] == 0 && sample['pluginPendingResults'] == 0 && scheduledLegacyActive == 0 && scheduledLegacyCompleted >= 1;
        }, 'suite and the normal MainActivity scheduled sum callback settle', millis: 7000);
        final probe = await _probe('snapshot');
        final host = await _snapshot();
        check(probe['pendingCalls'] == 0, 'quiescent.native-request-count');
        check(probe['duplicateCallbacks'] == 0, 'quiescent.native-duplicate-callbacks');
        check(probe['pluginPendingResults'] == 0, 'quiescent.actual-plugin-pending-results', {'actualPendingResults': probe['pluginPendingResults']});
        check(probe['diagnosticErrors'] is List && (probe['diagnosticErrors'] as List).isEmpty, 'quiescent.native-probe-diagnostics',
            {'errors': probe['diagnosticErrors']});
        check(scheduledLegacyCompleted == 1 && scheduledLegacyResult is Map && scheduledLegacyResult['sum'] == 42,
            'quiescent.normal-main-activity-scheduled-callback-completed-once');
        check(probe['nativeRegistryPluginCount'] == 1, 'quiescent.native-registry-only-root-plugin');
        check((probe['requests'] as List).every((row) => _map(row)['callbackCount'] == 1 && _map(row)['callbackMainThread'] == true),
            'quiescent.exact-one-main-thread-callback-per-request');
        if (runIndex > 1) check((host['backgrounds'] as num) >= 1 && (host['foregrounds'] as num) >= 2, 'lifecycle.actual-home-resume-before-second-run');
        check(host['managedChildren'] == 0, 'quiescent.child-ownership-empty');
        check(_same(host['engineIds'], ['root']), 'quiescent.only-root-attached');
        check(asyncErrors.isEmpty, 'quiescent.dart-async-errors');
        samples.add({'phase': 'after', 'snapshot': host, 'probe': probe});
      });
      // External driver performs real ART/Dart GC at this coordination event.
      final collected = await _host.invokeMethod<dynamic>('collect');
      samples.add({'phase': 'external-gc-checkpoint', 'snapshot': collected});
    } catch (error, stack) {
      failed++;
      cases.add({'case': 'suite', 'passed': false, 'error': '$error', 'stack': '$stack'});
    } finally {
      try {
        await _probe('attachPlugin');
      } catch (error) {
        failed++;
        asyncErrors.add('restore root plugin: $error');
      }
      for (final id in ownedChildren.toList()) {
        try {
          await _host.invokeMethod<dynamic>('destroyEngine', {'engineId': id});
        } catch (_) {}
        ownedChildren.remove(id);
      }
      phase = 'complete';
      final report = {
        ...state(),
        'running': false,
        'startedAt': started,
        'completedAt': DateTime.now().toUtc().toIso8601String(),
        'checks': checks.toList(),
        'cases': cases.toList(),
        'expectedErrors': expectedErrors.toList(),
        'samples': samples.toList(),
        'cycles': cycles,
        'payloadBytes': bytes,
        'notes': [
          'Production MethodChannel/FFI and actual child engines were used; host fixtures do not substitute their results.',
          'Both Dart and Android Java registrars have no public remove API; Dart duplicate-add rejection and fixture-owned Java entry removal/re-registration are tested. Java test removal uses exact-identity reflection only for its own handler entries.',
          'Android C ABI uses the actual JNI singleton and has no engine selector; multi-engine FFI is stateless, while per-engine qualified MethodChannel handlers verify exact callback ownership. JNI worker calls must succeed on the calling non-main Java thread.',
          'collect is an external-GC coordination event; actual post-GC weak/pending/JNI reference evidence requires device driver and heap analysis.',
          'The root FlutterEngine/View and stateless fixture handlers intentionally remain active; final detach/heap checks distinguish them from package-owned bindings and callbacks.',
        ],
      };
      lastReport = report;
      try {
        final saved = _map(await _host.invokeMethod<dynamic>('finish', report));
        reportPath = saved['reportPath'] as String?;
      } catch (error) {
        asyncErrors.add('finish: $error');
        failed++;
      }
      running = false;
      revision.value++;
      _log('run.finish', {'passed': passed, 'failed': failed, 'reportPath': reportPath, 'expectedErrors': expectedErrors.length});
    }
  }

  int _number(dynamic value, int fallback, int lower, int upper) =>
      (value is num ? value.toInt() : int.tryParse('$value') ?? fallback).clamp(lower, upper).toInt();

  Future<void> _legacy() async {
    // Complete the inherited example's scheduled callback before tests remove
    // the plugin, so its independent timer cannot collide with detach injection.
    await waitFor(() async => scheduledLegacyCompleted >= 1, 'normal MainActivity scheduled callback arrives', millis: 7000);
    final method = _map(await SJMethodChannel.invokeMap(clazz: 'TestMethodChannel', method: 'testMapMethodChannel'));
    final text = await SJMethodChannel.invokeString(clazz: 'TestMethodChannel', method: 'testStringMethodChannel');
    final ffi = _map(SJInvokeChannel.invoke(clazz: 'TestInvokeChannel', method: 'testInvokeChannel'));
    final callback = await _probe('invokeDart', {
      'clazz': 'TestDartMethodHandler',
      'method': 'sum',
      'arguments': {'a': 20, 'b': 22}
    });
    check(method['bbb'] == '456' && text == 'bbb, 789', 'legacy.method.production-fallbacks');
    check(ffi['aaa'] == '123', 'legacy.ffi.production-fallback');
    check(callback['sum'] == 42, 'legacy.native-to-dart.sum');
  }

  Future<void> _codecCases() async {
    final values = <String, Object?>{
      'null': null,
      'empty-text': '',
      'unicode-percent': '中文 😀 café e\u0301 100% %2F + \u0000 tail',
      'empty-collections': {'map': {}, 'list': [], 'bytes': Uint8List(0)},
      'nested': {
        'items': [
          null,
          true,
          false,
          0,
          -3,
          2.25,
          {'text': '深层%'}
        ]
      },
      'non-string-keys': <Object?, Object?>{null: 'null-key', 7: 'int-key', true: 'bool-key', '7': 'text-key'},
      'int64': [-0x8000000000000000, -9007199254740993, 9007199254740993, 0x7fffffffffffffff],
      'typed': {
        'u8': Uint8List.fromList([0, 127, 255]),
        'i32': Int32List.fromList([-2147483648, 2147483647]),
        'i64': Int64List.fromList([-9007199254740993, 9007199254740993]),
        'f32': Float32List.fromList([-1.5, 2.25]),
        'f64': Float64List.fromList([-1.5, 2.25])
      },
      'typed-offset': Uint8List.sublistView(Uint8List.fromList([99, 0, 127, 255, 99]), 1, 4),
      'float-special': [double.nan, double.infinity, double.negativeInfinity, -0.0],
    };
    final mainThreadId = (await _probe('snapshot'))['nativeMainThreadId'];
    for (final entry in values.entries) {
      final native = await _nativeEcho(entry.value);
      final ffi = _ffiEcho(entry.value);
      final dart = await _dartEcho(entry.value);
      check(native.containsKey('value') && _same(native['value'], entry.value), 'codec.method.${entry.key}');
      check(native['engineId'] == engineId && native['nativeMainThread'] == true, 'codec.method.identity.${entry.key}');
      check(ffi.containsKey('value') && _same(ffi['value'], entry.value), 'codec.ffi.${entry.key}', {
        'hasValue': ffi.containsKey('value'),
        'actualValueIsNull': ffi['value'] == null,
        'actualValueType': '${ffi['value'].runtimeType}',
        'expectedValueType': '${entry.value.runtimeType}',
        if (entry.key == 'null') 'actualPacket': Map<String, dynamic>.from(ffi),
      });
      check(ffi['nativeMainThread'] is bool && ffi['nativeThreadId'] is int && ffi['nativeMainThread'] == (ffi['nativeThreadId'] == mainThreadId),
          'codec.ffi.thread-consistency.${entry.key}', {
        'nativeMainThread': ffi['nativeMainThread'],
        'nativeThreadId': ffi['nativeThreadId'],
        'androidMainThreadId': mainThreadId,
        'note': 'The SDK may merge the root Dart UI and Android platform thread; worker isolate calls remain required to run off main.',
      });
      check(dart.containsKey('value') && _same(dart['value'], entry.value) && dart['engineId'] == engineId, 'codec.native-dart.${entry.key}');
    }
    const hex = '10000000000000000000000000'; // Native Java BigInteger(2^100) uses the codec's documented hex-string mapping.
    final bigMethod = _map(await SJMethodChannel.invokeMap(clazz: 'DeepMethodChannel/$engineId', method: 'nativeBigInt'));
    final bigFfi = _map(SJInvokeChannel.invoke(clazz: 'DeepInvokeChannel', method: 'nativeBigInt'));
    check(bigMethod['value'] == hex && bigFfi['value'] == hex, 'codec.native-bigint-hex');
    final before = await _probe('snapshot');
    var unsupportedRejected = false;
    try {
      unsupportedRejected = SJInvokeChannel.invoke(clazz: 'DeepInvokeChannel', method: 'echo', arguments: {'value': BigInt.one << 100}) == null;
    } on ArgumentError {
      unsupportedRejected = true;
    } on JsonUnsupportedObjectError {
      unsupportedRejected = true;
    }
    check(unsupportedRejected, 'codec.dart-bigint-explicit-rejection');
    final nul = SJInvokeChannel.invoke(clazz: 'DeepInvokeChannel\u0000suffix', method: 'echo');
    check(nul == null, 'codec.ffi-nul-channel-rejected');
    final after = await _probe('snapshot');
    check(before['ffiCalls'] == after['ffiCalls'], 'codec.rejected-input-never-native-dispatched');
    expectedErrors.add({'case': 'codec.dart-bigint-and-nul', 'code': 'client-rejected'});
  }

  Future<void> _errors() async {
    await _expect(
        'method.native-error', () => SJMethodChannel.invoke<dynamic>(clazz: 'DeepMethodChannel/$engineId', method: 'error'), 'deep_expected_native_error');
    await _expect(
        'method.native-throw', () => SJMethodChannel.invoke<dynamic>(clazz: 'DeepMethodChannel/$engineId', method: 'throw'), 'sijia_invoke_handler_error');
    await _expect('method.unknown-handler', () => SJMethodChannel.invoke<dynamic>(clazz: 'DeepMissingHandler', method: 'echo'), 'notImplemented');
    await _expect('method.unknown-method', () => SJMethodChannel.invoke<dynamic>(clazz: 'DeepMethodChannel/$engineId', method: 'unknown'), 'notImplemented');
    await _expect('wire.null-payload', () => _wire.invokeMethod<dynamic>('invoke'), 'sijia_invoke_invalid_arguments');
    await _expect(
        'wire.missing-method', () => _wire.invokeMethod<dynamic>('invoke', {'clazz': 'DeepMethodChannel/$engineId'}), 'sijia_invoke_invalid_arguments');
    await _expect('wire.unknown-entry', () => _wire.invokeMethod<dynamic>('unknown'), 'notImplemented');
    await _expect('native.dart-error', () => _dartEcho(null, method: 'error'), 'deep_expected_dart_error');
    await _expect('native.dart-unknown-method', () => _dartEcho(null, method: 'unknown'), 'notImplemented');
    await _expect('native.dart-unknown-handler', () => _probe('invokeDart', {'clazz': 'DeepMissingDartHandler', 'method': 'echo'}), 'error');
    for (final name in ['error', 'throw', 'unknown']) {
      await _expect('ffi.$name', () async => _ffiRaw('DeepInvokeChannel', name), 'sijia_invoke_handler_error');
    }
    await _expect('ffi.unknown-handler', () async => _ffiRaw('DeepMissingInvokeHandler', 'echo'), 'sijia_invoke_channel_not_found');
    await _expect('ffi.invalid-args', () async => _ffiRaw('DeepInvokeChannel', 'echo', []), 'sijia_invoke_invalid_arguments');
    check((await _nativeEcho('after-errors'))['value'] == 'after-errors', 'errors.next-method-recovers');
    check(_ffiEcho('after-errors')['value'] == 'after-errors', 'errors.next-ffi-recovers');
  }

  Future<void> _duplicateDart() async {
    var rejected = false;
    try {
      SJMethodHandlers.addMethodHandler(_DeepDartHandler(this));
    } catch (_) {
      rejected = true;
    }
    check(rejected, 'dart.duplicate-add-rejected');
    check((await _dartEcho('original-handler'))['engineId'] == engineId, 'dart.original-handler-still-bound');
  }

  Future<void> _concurrent() async {
    const count = 48;
    final methods = await Future.wait(List.generate(count, (i) => _nativeEcho({'index': i, 'text': '并发%'}, sequence: i)));
    for (var i = 0; i < count; i++) {
      check(methods[i]['sequence'] == i && _map(methods[i]['value'])['index'] == i, 'concurrent.method.$i');
    }
    arrivalOrder.clear();
    final callbacks = await Future.wait(List.generate(count, (i) => _dartEcho('callback-$i', sequence: i, delayMs: (count - i) % 8 * 3, ordered: true)));
    check(_same(arrivalOrder, List.generate(count, (i) => i)), 'concurrent.native-dart-fifo-arrival');
    for (var i = 0; i < count; i++) {
      check(callbacks[i]['sequence'] == i && callbacks[i]['value'] == 'callback-$i', 'concurrent.callback.$i');
    }
  }

  Future<void> _reregister() async {
    final before = await _nativeEcho('before');
    try {
      await _probe('removeHandlers');
      await _expect('handler.removed', () => _nativeEcho('removed'), 'notImplemented');
      check(_ffiEcho('still-global')['value'] == 'still-global', 'handler.method-removal-does-not-drop-ffi');
    } finally {
      await _probe('registerHandlers');
    }
    final after = await _nativeEcho('after');
    check((after['generation'] as num) > (before['generation'] as num), 'handler.recreated-generation');
    check(after['value'] == 'after' && after['engineId'] == engineId, 'handler.reregistered-current-engine');
  }

  Future<void> _ownership() async {
    final value = Uint8List.fromList(List.generate(128 * 1024, (i) => (i * 31 + 17) & 255));
    final copied = SendMessageWrapper.sendMessageToPlatform('DeepInvokeChannel', _codec.encodeMethodCall(MethodCall('echo', {'value': value})));
    check(copied != null, 'ffi.ownership.response');
    for (var i = 0; i < 64; i++) {
      _ffiEcho(Uint8List.fromList(List.generate(8192, (j) => (i + j) & 255)));
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final old = _map(_codec.decodeEnvelope(copied!));
    check(_same(old['value'], value), 'ffi.ownership.dart-copy-survives-native-reuse');
  }

  Future<void> _largePayload() async {
    for (final bytes in [256 * 1024, 1024 * 1024]) {
      final value = Uint8List.fromList(List.generate(bytes, (i) => i % 251));
      check(_same((await _nativeEcho(value))['value'], value), 'large.method.$bytes');
      check(_same(_ffiEcho(value)['value'], value), 'large.ffi.$bytes');
      check(_same((await _dartEcho(value))['value'], value), 'large.native-dart.$bytes');
    }
  }

  Future<void> _worker() async {
    final workers = await Future.wait(List.generate(4, (i) => Isolate.run(() => _ffiWorker({'iterations': 16, 'marker': 'single-$i'}))));
    for (var i = 0; i < workers.length; i++) {
      check(workers[i]['success'] == 16 && workers[i]['rejected'] == 0 && workers[i]['wrong'] == 0, 'worker.unique-bridge.$i');
    }
  }

  Future<Map> _enqueue({String? target, int delayMs = 800}) async => _probe('enqueueDart', {
        if (target != null) 'targetEngineId': target,
        'method': 'delay',
        'arguments': {'value': 'pending', 'delayMs': delayMs},
      });
  Future<Map> _request(int id) => _probe('request', {'requestId': id});

  Future<void> _detachPending() async {
    final id = (await _enqueue())['requestId'] as int;
    await waitFor(() async => (await _request(id))['delivered'] == true, 'pending delivered');
    try {
      await _probe('detachPlugin');
      final cancelled = await _request(id);
      check(cancelled['status'] == 'error' && cancelled['errorCode'] == 'sijia_invoke_engine_detached' && cancelled['callbackCount'] == 1,
          'detach.pending-cancelled-once');
      await _expect('detach.method-unavailable', () => _nativeEcho('detached'), 'notImplemented');
    } finally {
      final restored = await _probe('attachPlugin');
      check(restored['registered'] == true && restored['engineId'] == engineId, 'detach.finally-restores-root-plugin');
    }
    check((await _dartEcho('new-binding'))['value'] == 'new-binding', 'detach.new-binding-callback');
    check(_ffiEcho('new-binding')['value'] == 'new-binding', 'detach.new-native-ffi-binding');
    await Future<void>.delayed(const Duration(milliseconds: 950));
    check((await _request(id))['callbackCount'] == 1, 'detach.late-old-reply-does-not-repeat');
    check((await _probe('snapshot'))['pendingCalls'] == 0, 'detach.pending-fully-cleared');
  }

  Future<void> _multiEngine() async {
    final id = _map(await _host.invokeMethod<dynamic>('createEngine'))['engineId'] as String;
    ownedChildren.add(id);
    try {
      await waitFor(
          () async => (_map(await _probe('snapshot'))['engines'] as List)
              .any((item) => _map(item)['engineId'] == id && _map(item)['marked'] == true && _map(item)['destroyed'] == false),
          'child registered');
      final root = await _dartEcho('root-identity', method: 'nativeEcho');
      final childResult = await _dartEcho('child-identity', target: id, method: 'nativeEcho');
      check(root['engineId'] == engineId && root['nativeEngineId'] == engineId, 'multi.root-callback-and-method-owner');
      check(childResult['engineId'] == id && childResult['nativeEngineId'] == id && childResult['value'] == 'child-identity',
          'multi.child-callback-and-method-owner');
      final worker = await Isolate.run(() => _ffiWorker({'iterations': 8, 'marker': 'multi'}));
      check(worker['wrong'] == 0 && worker['success'] == 8 && worker['rejected'] == 0, 'multi.worker-stateless-jni-success');
      final requestId = (await _enqueue(target: id, delayMs: 1800))['requestId'] as int;
      await waitFor(() async => (await _request(requestId))['delivered'] == true, 'child pending delivered');
      await _host.invokeMethod<dynamic>('destroyEngine', {'engineId': id});
      ownedChildren.remove(id);
      await waitFor(() async => (await _request(requestId))['status'] != 'pending', 'child destroy callback cancelled');
      final record = await _request(requestId);
      check(record['errorCode'] == 'sijia_invoke_engine_detached' && record['callbackCount'] == 1, 'multi.destroy-pending-cancelled-once');
      await waitFor(() async => (_map(await _snapshot())['engineIds'] as List).length == 1, 'child actual engine detach');
      check((await _probe('request', {'requestId': requestId}))['callbackMainThread'] == true, 'multi.destroy-callback-on-main-thread');
      check((await _probe('snapshot'))['pluginPendingResults'] == 0, 'multi.actual-pending-results-cleared');
      check(_ffiEcho('root-survived')['value'] == 'root-survived', 'multi.root-ffi-survives-child-destroy');
      check((await _dartEcho('root-survived'))['engineId'] == engineId, 'multi.root-callback-survives-child-destroy');
    } finally {
      if (ownedChildren.remove(id)) await _host.invokeMethod<dynamic>('destroyEngine', {'engineId': id});
    }
  }

  Future<void> _pressure(int cycles, int bytes) async {
    final watch = Stopwatch()..start();
    for (var i = 0; i < cycles; i++) {
      final value = Uint8List.fromList(List.generate(bytes, (j) => (i + j) % 251));
      check(_same((await _nativeEcho(value, sequence: i))['value'], value), 'pressure.method.$i');
      check(_same(_ffiEcho(value, sequence: i)['value'], value), 'pressure.ffi.$i');
      if (i % 4 == 0) check(_same((await _dartEcho({'cycle': i, 'text': '压力 中文 %'}))['value'], {'cycle': i, 'text': '压力 中文 %'}), 'pressure.callback.$i');
      if (i % 20 == 0 || i == cycles - 1) {
        final sample = {'cycle': i, 'elapsedMs': watch.elapsedMilliseconds, 'snapshot': await _snapshot(), 'probe': await _probe('snapshot')};
        samples.add(sample);
        _log('pressure.sample', {'cycle': i, 'elapsedMs': watch.elapsedMilliseconds});
      }
    }
    final probe = await _probe('snapshot');
    check(probe['pendingCalls'] == 0 && probe['duplicateCallbacks'] == 0, 'pressure.native-pending-and-callbacks-settled');
  }
}

class _DeepView extends StatelessWidget {
  const _DeepView(this.suite);
  final _InvokeSuite suite;
  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.ltr,
        child: ColoredBox(
            color: const Color(0xfff6f7fa),
            child: SafeArea(
                child: Padding(
              padding: const EdgeInsets.all(20),
              child: ValueListenableBuilder<int>(
                valueListenable: suite.revision,
                builder: (context, value, child) => DefaultTextStyle(
                  style: const TextStyle(color: Color(0xff172033), fontSize: 16),
                  child: Text(
                      'sijia_invoke Android deep test\n${suite.phase}\nRun ${suite.runIndex}\nPASS ${suite.passed} / FAIL ${suite.failed}\n${suite.reportPath ?? ''}'),
                ),
              ),
            ))),
      );
}
