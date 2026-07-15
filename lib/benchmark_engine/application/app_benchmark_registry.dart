import '../domain/benchmark_models.dart';
import 'benchmark_services.dart';

/// Stable IDs used by persistence, routing, and feature modules.
abstract final class BenchmarkIds {
  static const reactionTime = 'reaction_time';
  static const sequenceMemory = 'sequence_memory';
}

const reactionTimeDefinition = BenchmarkDefinition(
  id: BenchmarkIds.reactionTime,
  name: 'Reaction Time',
  description: 'Measure how quickly you respond to a visual signal.',
  category: 'Speed',
  instructions:
      'Complete five valid trials. Wait for the response signal, then tap once as quickly as you can. Early taps are recorded as false starts. Screen hardware and display refresh rate can affect absolute times.',
  estimatedDuration: Duration(minutes: 1),
  supportedMetrics: [
    'median_ms',
    'mean_ms',
    'fastest_ms',
    'slowest_ms',
    'false_starts'
  ],
  minimumRecommendedAttempts: 5,
  version: 1,
);

const sequenceMemoryDefinition = BenchmarkDefinition(
  id: BenchmarkIds.sequenceMemory,
  name: 'Sequence Memory',
  description: 'Recall an expanding sequence on a 3×3 grid.',
  category: 'Memory',
  instructions:
      'Watch the tiles play in order. When playback ends, reproduce the sequence. Each successful level adds one tile. Input is locked during playback.',
  estimatedDuration: Duration(minutes: 2),
  supportedMetrics: [
    'highest_level',
    'correct_inputs',
    'first_error_position',
    'playback_speed_ms'
  ],
  minimumRecommendedAttempts: 1,
  version: 1,
);

/// Registry available to catalogue and feature composition code.
final appBenchmarkRegistry =
    BenchmarkRegistry(const [reactionTimeDefinition, sequenceMemoryDefinition]);
