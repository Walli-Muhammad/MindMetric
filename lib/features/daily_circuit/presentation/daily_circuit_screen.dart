import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../database/local_database.dart';
import '../../../database/local_models.dart';
import '../../../repositories/sqlite_benchmark_repository.dart';
import '../../../core/widgets/shareable_result_card.dart';
import '../application/daily_circuit_controller.dart';
import '../data/shared_preferences_streak_store.dart';
import '../domain/daily_circuit_logic.dart';
import 'daily_context_sheet.dart';

class DailyCircuitScreen extends StatefulWidget {
  const DailyCircuitScreen({super.key});
  @override
  State<DailyCircuitScreen> createState() => _DailyCircuitScreenState();
}

class _DailyCircuitScreenState extends State<DailyCircuitScreen>
    with WidgetsBindingObserver {
  DailyCircuitController? _controller;
  SqliteBenchmarkRepository? _repository;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
  }

  Future<void> _initialize() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    final repository = SqliteBenchmarkRepository(LocalDatabase());
    final controller = DailyCircuitController(
        repository: repository,
        sessionRepository: repository,
        streakStore: SharedPreferencesCircuitStreakStore(preferences))
      ..addListener(_changed);
    _repository = repository;
    _controller = controller;
    await controller.initialize();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _controller?.refreshForDateChange();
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
        appBar: AppBar(title: const Text('Daily Circuit')),
        body: SafeArea(
            child: switch (state.phase) {
          DailyCircuitPhase.loading =>
            const Center(child: CircularProgressIndicator()),
          DailyCircuitPhase.error => Center(
              child:
                  Text(state.errorMessage ?? 'Unable to load today’s circuit')),
          DailyCircuitPhase.overview => _overview(controller, state.circuit!),
          DailyCircuitPhase.transition =>
            _transition(controller, state.circuit!),
          DailyCircuitPhase.completed => _summary(state.summary, state.circuit!)
        }));
  }

  Widget _overview(DailyCircuitController controller, DailyCircuit circuit) =>
      ListView(padding: const EdgeInsets.all(20), children: [
        Text('Today’s circuit',
            style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text(
            '${circuit.completedBenchmarkIds.length} of ${circuit.benchmarkIds.length} complete · about 3–5 minutes total'),
        const SizedBox(height: 16),
        LinearProgressIndicator(value: circuit.completionPercentage),
        const SizedBox(height: 20),
        for (var i = 0; i < circuit.benchmarkIds.length; i++)
          Card(
              child: ListTile(
                  leading: CircleAvatar(
                      child: circuit.completedBenchmarkIds
                              .contains(circuit.benchmarkIds[i])
                          ? const Icon(Icons.check)
                          : Text('${i + 1}')),
                  title: Text(benchmarkName(circuit.benchmarkIds[i])),
                  subtitle: Text(benchmarkCategory(circuit.benchmarkIds[i])))),
        const SizedBox(height: 12),
        OutlinedButton.icon(
            onPressed: () => _context(controller, circuit),
            icon: const Icon(Icons.notes),
            label: Text(circuit.context == null
                ? 'Add optional context'
                : 'Edit daily context')),
        const SizedBox(height: 12),
        FilledButton(
            onPressed: controller.nextBenchmarkId == null
                ? null
                : () => _runNext(controller),
            child: Text(circuit.completedBenchmarkIds.isEmpty
                ? 'Start circuit'
                : 'Resume circuit'))
      ]);
  Widget _transition(DailyCircuitController controller, DailyCircuit circuit) =>
      Center(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.check_circle, size: 72),
                const SizedBox(height: 16),
                Text('${circuit.completedBenchmarkIds.length} of 4 complete',
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text('Next: ${benchmarkName(controller.nextBenchmarkId!)}'),
                const SizedBox(height: 24),
                FilledButton(
                    onPressed: () {
                      controller.continueFromTransition();
                      _runNext(controller);
                    },
                    child: const Text('Continue'))
              ])));
  Widget _summary(CircuitSummary? summary, DailyCircuit circuit) {
    if (summary == null) return const Center(child: Text('Circuit complete'));
    return ListView(padding: const EdgeInsets.all(24), children: [
      const Icon(Icons.emoji_events, size: 72),
      Text('Daily circuit complete',
          style: Theme.of(context).textTheme.headlineMedium,
          textAlign: TextAlign.center),
      const SizedBox(height: 20),
      ListTile(
          title: const Text('Activities completed'),
          trailing: Text('${summary.activitiesCompleted}')),
      ListTile(
          title: const Text('Strongest category today'),
          trailing: Text(summary.strongestCategory)),
      ListTile(
          title: const Text('Most consistent activity'),
          trailing: Text(summary.mostConsistentActivity)),
      ListTile(
          title: const Text('Recent baseline'),
          subtitle: Text(summary.baselineMessage)),
      ListTile(
          title: const Text('Total circuit game score'),
          trailing: Text(summary.totalGameScore.round().toString())),
      ListTile(
          title: const Text('Current streak'),
          trailing: Text('${summary.streak} days')),
      if (summary.contextNote != null)
        ListTile(
            title: const Text('Context note'),
            subtitle: Text(summary.contextNote!)),
      const SizedBox(height: 16),
      OutlinedButton.icon(
          onPressed: () => showShareCard(
              context,
              ShareCardData(
                  kind: ShareCardKind.dailySummary,
                  title: 'Daily Circuit',
                  headline: '${summary.activitiesCompleted} activities',
                  metrics: {
                    'Game score': summary.totalGameScore.round().toString(),
                    'Streak': '${summary.streak} days',
                    'Strongest category': summary.strongestCategory
                  },
                  dateLabel: circuit.utcDateKey)),
          icon: const Icon(Icons.share_outlined),
          label: const Text('Share daily summary')),
      const SizedBox(height: 8),
      FilledButton(
          onPressed: () => context.pop(), child: const Text('Return home'))
    ]);
  }

  Future<void> _context(
      DailyCircuitController controller, DailyCircuit circuit) async {
    final value = await showModalBottomSheet<SelfReportContext>(
        context: context,
        isScrollControlled: true,
        builder: (_) => DailyContextSheet(initial: circuit.context));
    if (value != null) await controller.saveContext(value);
  }

  Future<void> _runNext(DailyCircuitController controller) async {
    final id = controller.nextBenchmarkId;
    if (id == null) return;
    final completed = await context.push<bool>(benchmarkRoute(id)) ?? false;
    if (!completed || !mounted) {
      await controller.activityReturned(benchmarkId: id, completed: false);
      return;
    }
    final sessions = await _repository!.listSessionsForBenchmark(id, limit: 1);
    final sessionId = sessions.isEmpty ? null : sessions.first.sessionId;
    await controller.activityReturned(
        benchmarkId: id, completed: true, sessionId: sessionId);
  }
}
