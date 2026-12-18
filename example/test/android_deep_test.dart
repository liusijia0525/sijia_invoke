import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:sijia_invoke_example/main.dart' as example;

import 'invoke_deep_test.dart' as deep;

// The debug APK also contains the normal launcher. Only DeepTestActivity opts in.
void main() {
  if (Platform.environment['FLUTTER_TEST'] == 'true') return;
  if (PlatformDispatcher.instance.defaultRouteName == '/sj-invoke-deep') {
    deep.main();
  } else {
    example.main();
  }
}
