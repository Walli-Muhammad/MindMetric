import 'package:flutter/services.dart';

/// Optional tactile feedback boundary for benchmark activities.
abstract interface class HapticsService {
  Future<void> selection();
  Future<void> error();
}

class SystemHapticsService implements HapticsService {
  const SystemHapticsService();
  @override
  Future<void> selection() => HapticFeedback.selectionClick();
  @override
  Future<void> error() => HapticFeedback.heavyImpact();
}

class NoOpHapticsService implements HapticsService {
  const NoOpHapticsService();
  @override
  Future<void> selection() async {}
  @override
  Future<void> error() async {}
}
