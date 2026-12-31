import 'dart:async';
import 'dart:io';

import 'package:countdown_days/features/countdowns/presentation/countdown_audio_player.dart';
import 'package:flutter/widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  unawaited(_runProbe());
}

Future<void> _runProbe() async {
  await Future<void>.delayed(const Duration(seconds: 2));
  final source = File('assets/audio/library/sample_chime.wav').absolute;
  final player = createCountdownAudioPlayer();
  try {
    await player.playFile(source.path, volume: 0.05);
    await Future<void>.delayed(const Duration(seconds: 2));
    stdout.writeln('AUDIO_PLAYBACK_PROBE=PASS path=${source.path}');
  } finally {
    await player.stop();
    await player.dispose();
  }
  await Future<void>.delayed(const Duration(milliseconds: 500));
  exit(0);
}
