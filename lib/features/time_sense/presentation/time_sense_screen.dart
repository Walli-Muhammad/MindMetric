import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../core/services/audio_cue_service.dart';
import '../../../core/services/haptics_service.dart';
import '../../../database/local_database.dart';
import '../../../repositories/settings_repository.dart';
import '../../../repositories/sqlite_benchmark_repository.dart';
import '../application/time_sense_controller.dart';

class TimeSenseScreen extends StatefulWidget {
  const TimeSenseScreen({super.key});

  @override
  State<TimeSenseScreen> createState() => _TimeSenseScreenState();
}

class _TimeSenseScreenState extends State<TimeSenseScreen>
    with WidgetsBindingObserver {
  final _guessController = TextEditingController();
  TimeSenseController? _controller;
  TimeSensePhase? _previousPhase;
  String? _inputError;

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
    if (!mounted) return;
    final phase = _controller!.state.phase;
    if (phase == TimeSensePhase.enterGuess && _previousPhase != phase) {
      _guessController.clear();
      _inputError = null;
    }
    _previousPhase = phase;
    setState(() {});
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
    _guessController.dispose();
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
          TimeSensePhase.playingInterval => _playing(state),
          TimeSensePhase.enterGuess => _guess(state),
          TimeSensePhase.feedback => _feedback(state),
          TimeSensePhase.completed => _result(state),
        }));
  }

  Widget _instructions(TimeSenseController controller) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.graphic_eq, size: 72),
        const SizedBox(height: 20),
        Text('How long was the beat interval?',
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center),
        const SizedBox(height: 12),
        const Text(
            'A beat starts each interval and another beat stops it. No timer is shown. Enter your estimate to the nearest hundredth of a second. Each interval is under 15 seconds.',
            textAlign: TextAlign.center),
        const SizedBox(height: 24),
        FilledButton(
            onPressed: controller.start,
            child: const Text('Start first interval'))
      ]));

  Widget _playing(TimeSenseState state) => _message(
      Icons.multitrack_audio,
      'Interval running',
      'Listen for the stop beat - no timer will be shown.\nRound ${state.trialNumber} of 3');

  Widget _guess(TimeSenseState state) => Center(
      child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.edit_outlined, size: 64),
            const SizedBox(height: 16),
            Text('How many seconds passed?',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text('Round ${state.trialNumber} of 3 - use two decimal places'),
            const SizedBox(height: 20),
            ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: TextField(
                    controller: _guessController,
                    autofocus: true,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
                    ],
                    decoration: InputDecoration(
                        labelText: 'Your estimate',
                        suffixText: 'seconds',
                        hintText: 'Enter your estimate',
                        errorText: _inputError),
                    onSubmitted: (_) => _submitGuess())),
            const SizedBox(height: 20),
            FilledButton(
                onPressed: _submitGuess, child: const Text('Lock in estimate'))
          ])));

  void _submitGuess() {
    final seconds = double.tryParse(_guessController.text.replaceAll(',', '.'));
    if (seconds == null || !seconds.isFinite || seconds <= 0 || seconds >= 15) {
      setState(() => _inputError = 'Enter a value between 0.01 and 14.99');
      return;
    }
    final accepted = _controller!.submitGuess(Duration(
        microseconds: (seconds * Duration.microsecondsPerSecond).round()));
    if (!accepted) {
      setState(() => _inputError = 'That estimate could not be recorded');
    }
  }

  Widget _feedback(TimeSenseState state) {
    final outcome = state.lastOutcome!;
    if (outcome.invalidReason != null) {
      return _message(Icons.warning_amber, 'Round interrupted',
          'This round was not scored. The next interval will start shortly.');
    }
    final early = outcome.signedErrorMs < 0;
    return _message(
        Icons.check_circle,
        '${_seconds(outcome.estimated)} s',
        'Actual interval: ${_seconds(outcome.trial.target)} s\n'
            'You were ${(outcome.absoluteErrorMs / 1000).toStringAsFixed(2)} s ${early ? 'early' : 'late'}.');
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
      Text(
          '${result.primaryMetric.numericValue.toStringAsFixed(result.primaryMetric.precision)} s',
          style: Theme.of(context).textTheme.displaySmall,
          textAlign: TextAlign.center),
      const Text('Average absolute error', textAlign: TextAlign.center),
      const SizedBox(height: 16),
      Text(result.summary, textAlign: TextAlign.center),
      for (final metric in result.secondaryMetrics)
        ListTile(
            title: Text(metric.displayName),
            trailing: Text(
                '${metric.numericValue.toStringAsFixed(metric.precision)} ${metric.unit}')),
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

  static String _seconds(Duration value) =>
      (value.inMicroseconds / Duration.microsecondsPerSecond)
          .toStringAsFixed(2);
}
