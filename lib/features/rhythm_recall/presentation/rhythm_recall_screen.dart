import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../core/services/audio_cue_service.dart';
import '../../../core/services/haptics_service.dart';
import '../../../database/local_database.dart';
import '../../../repositories/settings_repository.dart';
import '../../../repositories/sqlite_benchmark_repository.dart';
import '../application/rhythm_recall_controller.dart';

class RhythmRecallScreen extends StatefulWidget {
  const RhythmRecallScreen({super.key});
  @override
  State<RhythmRecallScreen> createState() => _RhythmRecallScreenState();
}

class _RhythmRecallScreenState extends State<RhythmRecallScreen>
    with WidgetsBindingObserver {
  RhythmRecallController? _controller;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
  }

  Future<void> _initialize() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final settings = SettingsRepository(prefs);
    final seed = DateTime.now().millisecondsSinceEpoch;
    _controller = RhythmRecallController(
        clock: ProductionBenchmarkClock(),
        random: RandomSeeded(seed),
        repository: SqliteBenchmarkRepository(LocalDatabase()),
        idGenerator: const UuidBenchmarkSessionIdGenerator(),
        audio: settings.soundEnabled
            ? AudioplayersCueService()
            : const NoOpAudioCueService(),
        haptics: settings.hapticsEnabled
            ? const SystemHapticsService()
            : const NoOpHapticsService(),
        seed: seed)
      ..addListener(_changed);
    setState(() {});
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _controller?.handleLifecycleInterruption();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.removeListener(_changed);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final state = controller.state;
    return Scaffold(
        appBar: AppBar(title: const Text('Rhythm Recall')),
        body: SafeArea(
            child: switch (state.phase) {
          RhythmPhase.instructions => _instructions(controller),
          RhythmPhase.ready => _ready(controller, state),
          RhythmPhase.completed => _result(state),
          RhythmPhase.playback => _playback(state),
          RhythmPhase.input => _input(controller, state),
          RhythmPhase.feedback => _feedback(state)
        }));
  }

  Widget _instructions(RhythmRecallController controller) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.graphic_eq, size: 64),
        const SizedBox(height: 20),
        Text('Listen, then tap the rhythm',
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center),
        const SizedBox(height: 12),
        const Text(
            'A practice pattern comes first. Relative gaps matter more than matching the exact starting time. Visual pulses are also shown for accessibility; this changes the sensory mode.',
            textAlign: TextAlign.center),
        const SizedBox(height: 24),
        FilledButton(
            onPressed: controller.startPractice,
            child: const Text('Start calibration'))
      ]));
  Widget _ready(RhythmRecallController controller, RhythmRecallState state) =>
      Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Calibration complete',
            style: Theme.of(context).textTheme.headlineSmall),
        if (!state.audioAvailable)
          const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                  'Audio is unavailable. Visual and haptic cues remain active.',
                  textAlign: TextAlign.center)),
        const SizedBox(height: 20),
        FilledButton(
            onPressed: controller.startSession,
            child: const Text('Begin patterns'))
      ]));
  Widget _playback(RhythmRecallState state) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        AnimatedScale(
            scale: 1 + (state.playbackBeat.isOdd ? .25 : 0),
            duration: const Duration(milliseconds: 120),
            child: const Icon(Icons.circle, size: 120)),
        const SizedBox(height: 20),
        Text('Listen and watch',
            style: Theme.of(context).textTheme.headlineSmall),
        const Text('Input is locked during playback')
      ]));
  Widget _input(RhythmRecallController controller, RhythmRecallState state) =>
      Semantics(
          button: true,
          label: 'Tap rhythm area',
          child: InkWell(
              onTap: controller.tap,
              child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(children: [
                    const Spacer(),
                    const Icon(Icons.touch_app, size: 80),
                    const SizedBox(height: 16),
                    Text('Your turn',
                        style: Theme.of(context).textTheme.headlineSmall),
                    Text('${state.tapCount} taps recorded'),
                    const Spacer(),
                    FilledButton(
                        onPressed:
                            state.tapCount == 0 ? null : controller.submit,
                        child: const Text('Finish pattern'))
                  ]))));
  Widget _feedback(RhythmRecallState state) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('${((state.lastMatch?.accuracy ?? 0) * 100).round()}%',
            style: Theme.of(context).textTheme.displaySmall),
        const Text('Pattern accuracy'),
        const SizedBox(height: 12),
        const Text('Preparing the next pattern…')
      ]));
  Widget _result(RhythmRecallState state) {
    final result = state.result!;
    return ListView(padding: const EdgeInsets.all(24), children: [
      Text('${result.primaryMetric.numericValue.toStringAsFixed(1)}%',
          style: Theme.of(context).textTheme.displaySmall,
          textAlign: TextAlign.center),
      const Text('Rhythm accuracy', textAlign: TextAlign.center),
      const SizedBox(height: 16),
      Text(result.summary, textAlign: TextAlign.center),
      for (final metric in result.secondaryMetrics)
        ListTile(
            title: Text(metric.displayName),
            trailing: Text(metric.unit == '%'
                ? '${metric.numericValue.toStringAsFixed(1)}%'
                : metric.numericValue.toStringAsFixed(metric.precision))),
      ListTile(
          title: const Text('Game score'),
          trailing: Text(result.gameScore.round().toString())),
      const SizedBox(height: 20),
      FilledButton(
          onPressed: () => context.pop(true),
          child: const Text('Return to Tests'))
    ]);
  }
}
