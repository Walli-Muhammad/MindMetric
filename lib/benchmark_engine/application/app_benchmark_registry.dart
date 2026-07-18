import '../domain/benchmark_models.dart';
import 'benchmark_services.dart';

/// Stable IDs used by persistence, routing, and feature modules.
abstract final class BenchmarkIds {
  static const reactionTime = 'reaction_time';
  static const sequenceMemory = 'sequence_memory';
  static const numberMemory = 'number_memory';
  static const visualMemory = 'visual_memory';
  static const verbalMemory = 'verbal_memory';
  static const chimpTest = 'chimp_test';
  static const timeSense = 'time_sense';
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

const numberMemoryDefinition = BenchmarkDefinition(
  id: BenchmarkIds.numberMemory,
  name: 'Number Memory',
  description: 'Recall increasingly long numbers after a brief reveal.',
  category: 'Memory',
  instructions:
      'Remember the number before it disappears, then enter every digit in order. Each correct round adds one digit. The first incorrect answer ends the session.',
  estimatedDuration: Duration(minutes: 2),
  supportedMetrics: [
    'highest_level',
    'correct_rounds',
    'total_digits',
    'session_duration_ms',
  ],
  minimumRecommendedAttempts: 1,
  version: 1,
);

const visualMemoryDefinition = BenchmarkDefinition(
  id: BenchmarkIds.visualMemory,
  name: 'Visual Memory',
  description: 'Recall briefly marked tiles on progressively larger boards.',
  category: 'Memory',
  instructions:
      'Watch the marked tiles, then select every marked position after they hide. Incorrect tiles cost one of three lives. Boards grow as levels increase.',
  estimatedDuration: Duration(minutes: 2),
  supportedMetrics: [
    'highest_level',
    'correct_tiles',
    'mistakes',
    'session_duration_ms',
  ],
  minimumRecommendedAttempts: 1,
  version: 1,
);

const verbalMemoryDefinition = BenchmarkDefinition(
  id: BenchmarkIds.verbalMemory,
  name: 'Verbal Memory',
  description: 'Decide whether each word appeared earlier in the session.',
  category: 'Memory',
  instructions:
      'Classify each word as Seen before or First time. Correct decisions increase your score. Three mistakes end the session.',
  estimatedDuration: Duration(minutes: 1),
  supportedMetrics: [
    'correct_decisions',
    'accuracy',
    'unique_words',
    'mistakes',
  ],
  minimumRecommendedAttempts: 1,
  version: 1,
);

const chimpTestDefinition = BenchmarkDefinition(
  id: BenchmarkIds.chimpTest,
  name: 'Chimp Test',
  description: 'Recall numbered tile positions and clear them in order.',
  category: 'Focus',
  instructions:
      'Study the numbered positions, then tap 1 to hide the remaining labels. Clear every tile in numerical order. Successful boards add one number and mistakes cost a life.',
  estimatedDuration: Duration(minutes: 2),
  supportedMetrics: [
    'highest_span',
    'boards_completed',
    'correct_taps',
    'mistakes',
  ],
  minimumRecommendedAttempts: 1,
  version: 1,
);

const timeSenseDefinition = BenchmarkDefinition(
    id: BenchmarkIds.timeSense,
    name: 'Time Sense',
    description: 'Estimate the duration between two hidden beat cues.',
    category: 'Timing',
    instructions:
        'Listen for a start beat and a stop beat, then enter how many seconds you believe passed. No running countdown is shown. Each interval is under 15 seconds.',
    estimatedDuration: Duration(minutes: 1),
    supportedMetrics: [
      'mean_absolute_error_seconds',
      'mean_percentage_error',
      'signed_error_seconds',
      'variability_seconds'
    ],
    minimumRecommendedAttempts: 3,
    version: 2);

/// Registry available to catalogue and feature composition code.
final appBenchmarkRegistry = BenchmarkRegistry(const [
  reactionTimeDefinition,
  sequenceMemoryDefinition,
  numberMemoryDefinition,
  visualMemoryDefinition,
  verbalMemoryDefinition,
  chimpTestDefinition,
  timeSenseDefinition,
]);
