import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

/// Supported privacy-safe share card templates.
enum ShareCardKind { benchmarkResult, dailySummary, fingerprint, personalBest }

/// Data intentionally limited to user-selected performance metrics.
///
/// Optional daily context is absent by design and is never shared by default.
class ShareCardData {
  const ShareCardData({
    required this.kind,
    required this.title,
    required this.headline,
    this.metrics = const {},
    this.dateLabel,
  });

  final ShareCardKind kind;
  final String title, headline;
  final Map<String, String> metrics;
  final String? dateLabel;

  Map<String, Object?> toMap() => {
        'kind': kind.name,
        'title': title,
        'headline': headline,
        'metrics': metrics,
        'dateLabel': dateLabel,
      };
}

/// A locally rendered MindMetric result image.
class ShareableResultCard extends StatelessWidget {
  const ShareableResultCard({required this.data, super.key});
  final ShareCardData data;

  @override
  Widget build(BuildContext context) => Container(
        width: 360,
        padding: const EdgeInsets.all(28),
        color: const Color(0xff111827),
        child: DefaultTextStyle(
          style: const TextStyle(color: Colors.white),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('MINDMETRIC',
                  style: TextStyle(
                      color: Color(0xff67e8f9),
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5)),
              const SizedBox(height: 24),
              Text(data.title,
                  style: const TextStyle(fontSize: 20, color: Colors.white70)),
              const SizedBox(height: 8),
              Text(data.headline,
                  style: const TextStyle(
                      fontSize: 34, fontWeight: FontWeight.w800)),
              const SizedBox(height: 22),
              for (final metric in data.metrics.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    Expanded(
                        child: Text(metric.key,
                            style: const TextStyle(color: Colors.white70))),
                    Text(metric.value,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ]),
                ),
              if (data.dateLabel != null) ...[
                const SizedBox(height: 16),
                Text(data.dateLabel!,
                    style: const TextStyle(color: Colors.white60)),
              ],
              const SizedBox(height: 24),
              const Text('Personal game performance, not a medical assessment.',
                  style: TextStyle(fontSize: 12, color: Colors.white60)),
            ],
          ),
        ),
      );
}

/// Captures a [RepaintBoundary] and opens the platform share sheet.
class ShareCardService {
  const ShareCardService();

  Future<void> captureAndShare(GlobalKey boundaryKey) async {
    final boundary = boundaryKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) throw StateError('Share card is not rendered.');
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) throw StateError('Unable to encode share card.');
    await SharePlus.instance.share(ShareParams(
      files: [
        XFile.fromData(bytes.buffer.asUint8List(), mimeType: 'image/png')
      ],
      fileNameOverrides: const ['mindmetric-result.png'],
      text: 'My MindMetric result',
    ));
  }
}

/// Previews a card and shares only after explicit confirmation.
Future<void> showShareCard(BuildContext context, ShareCardData data) async {
  final boundaryKey = GlobalKey();
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Share result card'),
      content: SingleChildScrollView(
        child: RepaintBoundary(
            key: boundaryKey, child: ShareableResultCard(data: data)),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel')),
        FilledButton.icon(
          onPressed: () async {
            await const ShareCardService().captureAndShare(boundaryKey);
            if (dialogContext.mounted) Navigator.pop(dialogContext);
          },
          icon: const Icon(Icons.share),
          label: const Text('Share image'),
        ),
      ],
    ),
  );
}
