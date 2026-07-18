import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

/// Disposable audio boundary used by timing activities.
abstract interface class AudioCueService {
  Future<bool> initialize();
  Future<void> pulse();
  Future<void> dispose();
}

/// Plays a short, self-contained WAV cue without requiring a bundled asset.
class AudioplayersCueService implements AudioCueService {
  final AudioPlayer _player = AudioPlayer();
  bool _ready = false;
  @override
  Future<bool> initialize() async {
    try {
      await _player.setReleaseMode(ReleaseMode.stop);
      _ready = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> pulse() async {
    if (!_ready) return;
    try {
      await _player.stop();
      await _player.play(BytesSource(_beepWav), volume: 1);
    } catch (_) {}
  }

  @override
  Future<void> dispose() => _player.dispose();

  static final Uint8List _beepWav = _buildBeep();
  static Uint8List _buildBeep() {
    const sampleRate = 44100;
    const samples = 6615; // 150 ms: audible without delaying gameplay.
    final data = ByteData(44 + samples * 2);
    void text(int offset, String value) {
      for (var i = 0; i < value.length; i++) {
        data.setUint8(offset + i, value.codeUnitAt(i));
      }
    }

    text(0, 'RIFF');
    data.setUint32(4, 36 + samples * 2, Endian.little);
    text(8, 'WAVE');
    text(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, sampleRate, Endian.little);
    data.setUint32(28, sampleRate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    text(36, 'data');
    data.setUint32(40, samples * 2, Endian.little);
    for (var i = 0; i < samples; i++) {
      final phase = i * 880 * 2 * math.pi / sampleRate;
      final attack = math.min(1.0, i / 220);
      final release = math.min(1.0, (samples - i) / 880);
      final envelope = math.min(attack, release);
      data.setInt16(44 + i * 2, (22000 * envelope * math.sin(phase)).round(),
          Endian.little);
    }
    return data.buffer.asUint8List();
  }
}

/// Silent fallback used when sound is disabled or unavailable.
class NoOpAudioCueService implements AudioCueService {
  const NoOpAudioCueService();
  @override
  Future<bool> initialize() async => false;
  @override
  Future<void> pulse() async {}
  @override
  Future<void> dispose() async {}
}
