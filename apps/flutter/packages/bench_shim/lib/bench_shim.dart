import 'package:flutter/services.dart';

/// Dart side of the Lens bench shim (a local Flutter plugin in Swift).
class BenchShim {
  BenchShim._();

  static const MethodChannel _channel = MethodChannel('dev.lens/bench_shim');

  static Future<void> event(String name) =>
      _channel.invokeMethod('event', {'name': name});

  static Future<void> beginInterval(String name, {bool animation = false}) =>
      _channel.invokeMethod('beginInterval', {'name': name, 'animation': animation});

  static Future<void> endInterval(String name) =>
      _channel.invokeMethod('endInterval', {'name': name});

  static Future<int> thermalState() async =>
      await _channel.invokeMethod<int>('thermalState') ?? 0;

  static Future<int> memoryFootprintMB() async =>
      await _channel.invokeMethod<int>('memoryFootprintMB') ?? -1;

  static Future<String?> launchString(String name) =>
      _channel.invokeMethod<String>('launchString', {'name': name});

  static Future<bool> launchFlag(String name) async =>
      await _channel.invokeMethod<bool>('launchFlag', {'name': name}) ?? false;

  static Future<void> stallMainThread(int ms) =>
      _channel.invokeMethod('stallMainThread', {'ms': ms});
}
