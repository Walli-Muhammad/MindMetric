import 'dart:async';

import 'package:flutter/foundation.dart';

abstract interface class TrialTask {
  void cancel();
}

abstract interface class TrialScheduler {
  TrialTask schedule(Duration delay, VoidCallback callback);
}

class TimerTrialScheduler implements TrialScheduler {
  const TimerTrialScheduler();
  @override
  TrialTask schedule(Duration delay, VoidCallback callback) =>
      _TimerTrialTask(Timer(delay, callback));
}

class _TimerTrialTask implements TrialTask {
  _TimerTrialTask(this.timer);
  final Timer timer;
  @override
  void cancel() => timer.cancel();
}
