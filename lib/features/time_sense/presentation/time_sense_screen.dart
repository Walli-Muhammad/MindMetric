import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../core/services/audio_cue_service.dart';
import '../../../core/services/haptics_service.dart';
import '../../../database/local_database.dart';
import '../../../repositories/settings_repository.dart';
import '../../../repositories/sqlite_benchmark_repository.dart';
import '../application/time_sense_controller.dart';
import '../domain/time_sense_logic.dart';

class TimeSenseScreen extends StatefulWidget {
  const TimeSenseScreen({super.key});
  @override
  State<TimeSenseScreen> createState() => _TimeSenseScreenState();
}

class _TimeSenseScreenState extends State<TimeSenseScreen>
    with WidgetsBindingObserver {
  TimeSenseController? _controller;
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
    _controller = TimeSenseController(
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
        appBar: AppBar(title: const Text('Time Sense')),
        body: SafeArea(
            child: switch (state.phase) {
          TimeSensePhase.instructions => _instructions(controller),
          TimeSensePhase.completed => _result(state),
          TimeSensePhase.demonstration => _message(Icons.visibility,
              'Observe this duration', 'A second cue marks its end.'),
          TimeSensePhase.ready => _ready(controller, state),
          TimeSensePhase.estimating => Semantics(
              button: true,
              label: 'Tap to finish your estimate',
              child: InkWell(
                  onTap: controller.tapEstimate,
                  child: _message(
                      Icons.touch_app,
                      'Tap when the duration has passed',
                      'No timer is shown.'))),
          TimeSensePhase.feedback => _feedback(state)
        }));
  }

  Widget _instructions(TimeSenseController controller) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.timelapse, size: 64),
        const SizedBox(height: 20),
        Text('Estimate time without a clock',
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center),
        const SizedBox(height: 12),
        const Text(
            'Some trials ask you to produce a duration. Others demonstrate it first. A cue marks the start, but no running countdown appears.',
            textAlign: TextAlign.center),
        const SizedBox(height: 24),
        FilledButton(onPressed: controller.start, child: const Text('Start'))
      ]));
  Widget _ready(TimeSenseController controller, TimeSenseState state) {
    final trial = state.trial!;
    return Center(
        child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                  trial.mode == TimeSenseMode.produce
                      ? 'Produce duration'
                      : 'Reproduce duration',
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 16),
              Text(
                  'Tap when you believe ${trial.target.inSeconds} seconds have passed.',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton(
                  onPressed: controller.beginEstimate,
                  child: const Text('Start timing'))
            ])));
  }

  Widget _feedback(TimeSenseState state) {
    final outcome = state.lastOutcome!;
    return _message(
        outcome.invalidReason == null
            ? Icons.check_circle
            : Icons.warning_amber,
        outcome.invalidReason == null
            ? 'Estimate recorded'
            : 'That tap was too immediate',
        outcome.invalidReason == null
            ? 'Error: ${outcome.signedErrorMs.round()} ms'
            : 'The trial was marked invalid.');
  }

  Widget _message(IconData icon, String title, String subtitle) => Center(
      child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 72),
            const SizedBox(height: 18),
            Text(title,
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center),
            const SizedBox(height: 10),
            Text(subtitle, textAlign: TextAlign.center)
          ])));
  Widget _result(TimeSenseState state) {
    final result = state.result!;
    return ListView(padding: const EdgeInsets.all(24), children: [
      Text('${result.primaryMetric.numericValue.round()} ms',
          style: Theme.of(context).textTheme.displaySmall,
          textAlign: TextAlign.center),
      const Text('Average absolute error', textAlign: TextAlign.center),
      const SizedBox(height: 16),
      Text(result.summary, textAlign: TextAlign.center),
      for (final metric in result.secondaryMetrics)
        ListTile(
            title: Text(metric.displayName),
            trailing: Text(metric.unit == '%'
                ? '${metric.numericValue.toStringAsFixed(1)}%'
                : '${metric.numericValue.round()} ms')),
      ListTile(
          title: const Text('Consistency'),
          trailing: Text('${(result.consistencyScore * 100).round()}%')),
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
