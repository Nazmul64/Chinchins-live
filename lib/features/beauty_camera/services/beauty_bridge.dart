import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'beauty_engine.dart';

/// MethodChannel bridge connecting Flutter Beauty UI to native Banuba SDK
/// (Android Java/Kotlin & iOS Swift). Zero video frames cross Dart.
class BeautyBridge implements BeautyEngine {
  BeautyBridge._();
  static final BeautyBridge instance = BeautyBridge._();

  static const MethodChannel _channel = MethodChannel('com.chinchins.live/beauty_camera');
  bool _initialized = false;

  Future<void> _invoke(String method, [Map<String, dynamic>? args]) async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod(method, args);
    } catch (_) {
      // Graceful fallback when running on platforms without native Banuba license attached
    }
  }

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    await _invoke('initialize');
  }

  @override
  Future<void> startCamera() => _invoke('startCamera');

  @override
  Future<void> stopCamera() => _invoke('stopCamera');

  @override
  Future<void> loadEffect(String effectId) => _invoke('loadEffect', {'effectId': effectId});

  @override
  Future<void> removeEffect() => _invoke('removeEffect');

  @override
  Future<void> setBeautyValue({required String parameter, required double value}) =>
      _invoke('setBeautyValue', {'parameter': parameter, 'value': value});

  @override
  Future<void> setMakeup({required String effectId, String? colorHex, double intensity = 50}) =>
      _invoke('setMakeup', {
        'effectId': effectId,
        'colorHex': colorHex,
        'intensity': intensity,
      });

  @override
  Future<void> setFilter(String filterId, {double intensity = 50}) =>
      _invoke('setFilter', {'effectId': filterId, 'intensity': intensity});

  @override
  Future<void> setBackground(String? backgroundId) =>
      _invoke('setBackground', {'effectId': backgroundId});

  @override
  Future<void> switchCamera() => _invoke('switchCamera');

  @override
  Future<void> resetEffects() => _invoke('resetEffects');

  @override
  Future<void> dispose() async {
    _initialized = false;
    await _invoke('dispose');
  }
}
