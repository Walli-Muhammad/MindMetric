import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';

/// One word decision with its correct previous-seen classification.
class VerbalMemoryTrial {
  const VerbalMemoryTrial({
    required this.index,
    required this.word,
    required this.seenBefore,
  });

  final int index;
  final String word;
  final bool seenBefore;
}

/// A player's classification for one word.
class VerbalMemoryOutcome {
  const VerbalMemoryOutcome({required this.trial, required this.choseSeen});

  final VerbalMemoryTrial trial;
  final bool choseSeen;
  bool get correct => choseSeen == trial.seenBefore;
}

/// Produces deterministic first-time and repeated words from a local pool.
class VerbalMemoryGenerator {
  VerbalMemoryGenerator(SeededRandom random) : _random = random;

  final SeededRandom _random;

  List<VerbalMemoryTrial> generate({int count = 100}) {
    if (count < 1) throw ArgumentError.value(count, 'count');
    final unused = [...words];
    for (var index = unused.length - 1; index > 0; index--) {
      final swap = _random.nextInt(index + 1);
      final value = unused[index];
      unused[index] = unused[swap];
      unused[swap] = value;
    }
    final introduced = <String>[];
    final trials = <VerbalMemoryTrial>[];
    var nextNew = 0;
    for (var index = 0; index < count; index++) {
      final shouldRepeat = introduced.isNotEmpty &&
          (nextNew >= unused.length || _random.nextInt(100) < 45);
      late final String word;
      if (shouldRepeat) {
        word = introduced[_random.nextInt(introduced.length)];
      } else {
        word = unused[nextNew++];
        introduced.add(word);
      }
      trials.add(VerbalMemoryTrial(
        index: index,
        word: word,
        seenBefore: shouldRepeat,
      ));
    }
    return List.unmodifiable(trials);
  }

  static const words = [
    'anchor',
    'apricot',
    'atlas',
    'bamboo',
    'banner',
    'beacon',
    'birch',
    'blossom',
    'breeze',
    'bridge',
    'bronze',
    'cabin',
    'cactus',
    'candle',
    'canvas',
    'cedar',
    'cinder',
    'cobalt',
    'comet',
    'compass',
    'coral',
    'crater',
    'crystal',
    'dawn',
    'delta',
    'drift',
    'ember',
    'falcon',
    'fern',
    'fjord',
    'flint',
    'forest',
    'fossil',
    'galaxy',
    'garden',
    'glacier',
    'granite',
    'harbor',
    'hazel',
    'horizon',
    'island',
    'jasmine',
    'lantern',
    'laurel',
    'linen',
    'lotus',
    'maple',
    'marble',
    'meadow',
    'meteor',
    'mosaic',
    'nectar',
    'oasis',
    'olive',
    'onyx',
    'orchid',
    'pebble',
    'pine',
    'plume',
    'prairie',
    'quartz',
    'raven',
    'reef',
    'river',
    'saffron',
    'shadow',
    'silver',
    'solstice',
    'sparrow',
    'summit',
    'thistle',
    'timber',
    'topaz',
    'valley',
    'velvet',
    'violet',
    'willow',
    'zephyr',
  ];
}

/// Version 1 result based on correct seen/first-time decisions.
class VerbalMemoryResultCalculator implements ResultCalculator {
  const VerbalMemoryResultCalculator();

  @override
  BenchmarkResult calculate(
    BenchmarkDefinition definition,
    List<BenchmarkAttempt> attempts,
  ) {
    final metrics = attempts.expand((attempt) => attempt.rawMetrics).toList();
    double value(String key) =>
        metrics
            .where((metric) => metric.key == key)
            .map((metric) => metric.numericValue)
            .firstOrNull ??
        0;
    final score = value('correct_decisions');
    final rounds = value('rounds_played');
    final accuracy = rounds == 0 ? 0.0 : score / rounds;
    return BenchmarkResult(
      primaryMetric: MetricValue(
        key: 'correct_decisions',
        displayName: 'Correct decisions',
        numericValue: score,
        unit: 'words',
      ),
      secondaryMetrics: [
        MetricValue(
          key: 'accuracy',
          displayName: 'Accuracy',
          numericValue: accuracy * 100,
          unit: '%',
          precision: 1,
        ),
        MetricValue(
          key: 'unique_words',
          displayName: 'Unique words shown',
          numericValue: value('unique_words'),
          unit: 'words',
        ),
        MetricValue(
          key: 'mistakes',
          displayName: 'Mistakes',
          numericValue: value('mistakes'),
          unit: 'words',
          lowerIsBetter: true,
        ),
      ],
      gameScore: score * 10 * (.6 + .4 * accuracy),
      consistencyScore: accuracy,
      validity: score >= 1 ? AttemptValidity.valid : AttemptValidity.invalid,
      summary: score >= 1
          ? 'You made ${score.round()} correct word decisions at ${(accuracy * 100).round()}% accuracy.'
          : 'Make at least one correct decision to record a valid result.',
      benchmarkVersion: definition.version,
    );
  }
}
