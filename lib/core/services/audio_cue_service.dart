import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

/// Disposable audio boundary used by timing activities.
abstract interface class AudioCueService {
  Future<bool> initialize();
  Future<void> pulse();
  Future<void> dispose();
}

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
      await _player.play(BytesSource(_clickWav));
    } catch (_) {}
  }

  @override
  Future<void> dispose() => _player.dispose();

  static final Uint8List _clickWav = _buildClick();
  static Uint8List _buildClick() {
    const sampleRate = 8000, samples = 320;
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
      final phase = (i * 1100 * 6.283185307179586 / sampleRate);
      final envelope = 1 - i / samples;
      data.setInt16(
          44 + i * 2, (12000 * envelope * _sin(phase)).round(), Endian.little);
    }
    return data.buffer.asUint8List();
  }

  static double _sin(double x) {
    var value = x % (2 * 3.141592653589793);
    if (value > 3.141592653589793) value -= 2 * 3.141592653589793;
    final x2 = value * value;
    return value * (1 - x2 / 6 + x2 * x2 / 120 - x2 * x2 * x2 / 5040);
  }
}

class NoOpAudioCueService implements AudioCueService {
  const NoOpAudioCueService();
  @override
  Future<bool> initialize() async => false;
  @override
  Future<void> pulse() async {}
  @override
  Future<void> dispose() async {}
}
