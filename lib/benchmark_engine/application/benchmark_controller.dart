import 'package:flutter/foundation.dart';

import 'benchmark_services.dart';
import '../domain/benchmark_models.dart';

/// Immutable view state emitted by a benchmark controller.
@immutable
class BenchmarkState {
  const BenchmarkState({
    required this.status,
    this.session,
    this.errorMessage,
    this.progress = 0,
  });
  final BenchmarkStatus status;
  final BenchmarkSession? session;
  final String? errorMessage;
  final double progress;
}

/// Explicit lifecycle controller shared by activity modules.
class BenchmarkController extends ChangeNotifier {
  BenchmarkController({
    required this.definition,
    required this.clock,
    required this.idGenerator,
    required this.repository,
    required this.seed,
    required this.calculator,
    DateTime Function()? now,
  })  : _now = now ?? DateTime.now,
        _state = const BenchmarkState(status: BenchmarkStatus.instructions);
  final BenchmarkDefinition definition;
  final BenchmarkClock clock;
  final BenchmarkSessionIdGenerator idGenerator;
  final BenchmarkRepository repository;
  final int seed;
  final ResultCalculator calculator;
  final DateTime Function() _now;
  BenchmarkState _state;
  BenchmarkState get state => _state;

  static const _transitions = <BenchmarkStatus, Set<BenchmarkStatus>>{
    BenchmarkStatus.instructions: {
      BenchmarkStatus.ready,
      BenchmarkStatus.cancelled,
      BenchmarkStatus.error,
    },
    BenchmarkStatus.ready: {
      BenchmarkStatus.countdown,
      BenchmarkStatus.cancelled,
      BenchmarkStatus.error,
    },
    BenchmarkStatus.countdown: {
      BenchmarkStatus.active,
      BenchmarkStatus.paused,
      BenchmarkStatus.cancelled,
      BenchmarkStatus.error,
    },
    BenchmarkStatus.active: {
      BenchmarkStatus.paused,
      BenchmarkStatus.completed,
      BenchmarkStatus.cancelled,
      BenchmarkStatus.error,
    },
    BenchmarkStatus.paused: {
      BenchmarkStatus.active,
      BenchmarkStatus.cancelled,
      BenchmarkStatus.error,
    },
    BenchmarkStatus.completed: {},
    BenchmarkStatus.cancelled: {},
    BenchmarkStatus.error: {},
  };
  bool transitionTo(BenchmarkStatus next) {
    if (!(_transitions[_state.status]?.contains(next) ?? false)) return false;
    final session = next == BenchmarkStatus.ready
        ? _ensureSession().copyWith(status: next)
        : _state.session;
    _state = BenchmarkState(
      status: next,
      session: session,
      errorMessage: next == BenchmarkStatus.error ? _state.errorMessage : null,
      progress: _state.progress,
    );
    notifyListeners();
    return true;
  }

  void ready() => transitionTo(BenchmarkStatus.ready);
  void startCountdown() => transitionTo(BenchmarkStatus.countdown);
  void beginActivity() => transitionTo(BenchmarkStatus.active);
  void pause() => transitionTo(BenchmarkStatus.paused);
  void resume() => transitionTo(BenchmarkStatus.active);
  void setProgress(double value) {
    _state = BenchmarkState(
      status: _state.status,
      session: _state.session,
      errorMessage: _state.errorMessage,
      progress: value.clamp(0, 1),
    );
    notifyListeners();
  }

  void cancel() {
    if (transitionTo(BenchmarkStatus.cancelled)) {
      _save(status: BenchmarkStatus.cancelled);
    }
  }

  Future<void> complete(List<BenchmarkAttempt> attempts) async {
    if (!transitionTo(BenchmarkStatus.completed)) return;
    final session = _ensureSession().copyWith(
      status: BenchmarkStatus.completed,
      completedAt: _now(),
      attempts: attempts,
      result: calculator.calculate(
        definition,
        attempts.where((a) => a.validity == AttemptValidity.valid).toList(),
      ),
    );
    _state = BenchmarkState(
      status: BenchmarkStatus.completed,
      session: session,
      progress: 1,
    );
    notifyListeners();
    await repository.save(session);
  }

  void fail(String message) {
    if (!transitionTo(BenchmarkStatus.error)) return;
    _state = BenchmarkState(
      status: BenchmarkStatus.error,
      session: _state.session,
      errorMessage: message,
    );
    notifyListeners();
  }

  BenchmarkSession _ensureSession() =>
      _state.session ??
      BenchmarkSession(
        sessionId: idGenerator.generate(),
        benchmarkId: definition.id,
        benchmarkVersion: definition.version,
        startedAt: _now(),
        status: _state.status,
        seed: seed,
      );
  Future<void> _save({required BenchmarkStatus status}) async {
    final session = _ensureSession().copyWith(
      status: status,
      completedAt: _now(),
    );
    _state = BenchmarkState(status: status, session: session);
    notifyListeners();
    await repository.save(session);
  }
}
