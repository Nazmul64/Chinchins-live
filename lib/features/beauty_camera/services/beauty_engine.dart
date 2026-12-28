/// Abstract interface for the on-device Real-Time Beauty Camera Engine
/// (implemented by Banuba Native Bridge on Android/iOS with safe fallback).
abstract class BeautyEngine {
  Future<void> initialize();
  Future<void> startCamera();
  Future<void> stopCamera();
  Future<void> loadEffect(String effectId);
  Future<void> removeEffect();
  Future<void> setBeautyValue({required String parameter, required double value});
  Future<void> setMakeup({required String effectId, String? colorHex, double intensity = 50});
  Future<void> setFilter(String filterId, {double intensity = 50});
  Future<void> setBackground(String? backgroundId);
  Future<void> switchCamera();
  Future<void> resetEffects();
  Future<void> dispose();
}
