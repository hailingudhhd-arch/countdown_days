// Runtime gate for the ACTUAL countdown rendering core, not the separate demo.
// All repositories below are memory-only. No user settings/audio/databases are
// opened, replaced or deleted while capturing the application UI.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/glass_settings.dart';
import 'package:countdown_days/app/launch_at_startup_service.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/app/liquid_glass_sampled.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

const _output = String.fromEnvironment('VERIFY_DIR');
const _auto = bool.fromEnvironment('GLASS_VERIFY');
const _sceneSize = Size(820, 560);
const _glassRect = Rect.fromLTWH(140, 110, 420, 250);

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  registerLiquidGlassLicenses();
  if (args.contains('--app')) {
    await _runApplicationProbe();
  } else {
    runApp(
      const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: _OpticalGate(),
      ),
    );
  }
}

Future<void> _frames(int count) async {
  for (var i = 0; i < count; i++) {
    SchedulerBinding.instance.scheduleFrame();
    await SchedulerBinding.instance.endOfFrame;
  }
}

class _Pixels {
  const _Pixels(this.bytes, this.width);
  final Uint8List bytes;
  final int width;
}

Future<_Pixels> _capture(GlobalKey key, String name) async {
  await _frames(6);
  final boundary =
      key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 1);
  try {
    final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$_output/$name.png').writeAsBytes(png!.buffer.asUint8List());
    return _Pixels(raw!.buffer.asUint8List(), image.width);
  } finally {
    image.dispose();
  }
}

Map<String, double> _difference(_Pixels a, _Pixels b) {
  var edge = 0.0, center = 0.0;
  var en = 0, cn = 0;
  for (var y = 112; y < 358; y++) {
    for (var x = 142; x < 558; x++) {
      final isEdge = x < 155 || x > 545 || y < 125 || y > 345;
      final isCenter = x > 240 && x < 440 && y > 210 && y < 270;
      if (!isEdge && !isCenter) continue;
      final offset = (y * a.width + x) * 4;
      for (var c = 0; c < 3; c++) {
        final d = (a.bytes[offset + c] - b.bytes[offset + c]).abs();
        if (isEdge) {
          edge += d;
          en++;
        }
        if (isCenter) {
          center += d;
          cn++;
        }
      }
    }
  }
  return {'edgeMeanDifference': edge / en, 'centerMeanDifference': center / cn};
}

class _OpticalGate extends StatefulWidget {
  const _OpticalGate();
  @override
  State<_OpticalGate> createState() => _OpticalGateState();
}

class _OpticalGateState extends State<_OpticalGate> {
  final _scene = GlobalKey();
  final List<FrameTiming> _timings = [];
  var _controls = const SampledGlassControls();
  bool _lens = false;
  bool _sceneMounted = true;
  String _status = 'Loading actual countdown shader';

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_record);
    if (_auto) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_verify()));
    }
  }

  void _record(List<FrameTiming> frames) {
    _timings.addAll(frames);
    if (_timings.length > 2048) _timings.removeRange(0, _timings.length - 2048);
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_record);
    super.dispose();
  }

  Future<void> _verify() async {
    final directory = Directory(_output);
    await directory.create(recursive: true);
    final checks = <String, Object?>{};
    try {
      // Timeouts bound asynchronous GPU work. Delays are QA-only; production
      // interaction uses the existing ticker, never a delayed press handler.
      for (var i = 0; !SampledGlassRuntime.hasPainted && i < 150; i++) {
        await _frames(1);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      if (!SampledGlassRuntime.hasPainted) {
        throw StateError(
          'Shader never painted: ${SampledGlassRuntime.failure}',
        );
      }
      final beforeCaptures = SampledGlassRuntime.captures;
      final baseline = await _capture(_scene, 'final');
      final variants = <String, SampledGlassControls>{
        'refraction-off': const SampledGlassControls(refraction: 0),
        'dispersion-off': const SampledGlassControls(dispersion: 0),
        'blur-off': const SampledGlassControls(blur: 0),
        'fresnel-off': const SampledGlassControls(fresnel: 0),
        'specular-off': const SampledGlassControls(specular: 0),
      };
      for (final entry in variants.entries) {
        setState(() => _controls = entry.value);
        final diff = _difference(baseline, await _capture(_scene, entry.key));
        checks[entry.key] = {
          ...diff,
          'pass':
              diff['edgeMeanDifference']! > 0.01 &&
              (entry.key == 'blur-off' || diff['centerMeanDifference']! < 0.01),
        };
      }
      for (var debug = 1; debug <= 6; debug++) {
        setState(() => _controls = SampledGlassControls(debugMode: debug));
        await _capture(_scene, 'debug-$debug');
      }
      setState(() => _controls = const SampledGlassControls());
      await _frames(120);
      final raster =
          _timings.map((t) => t.rasterDuration.inMicroseconds / 1000).toList()
            ..sort();
      checks['cache'] = {
        'capturesBeforeVariants': beforeCaptures,
        'capturesAfterVariants': SampledGlassRuntime.captures,
        'liveTextures': SampledGlassRuntime.liveTextures,
        'liveShaders': SampledGlassRuntime.liveShaders,
        'pass':
            SampledGlassRuntime.captures == beforeCaptures &&
            SampledGlassRuntime.liveTextures == 2 &&
            SampledGlassRuntime.liveShaders == 2,
      };
      // Detaching both surfaces must release their two shaders and the two
      // shared images. Re-mount exercises shader reuse and fresh cache capture.
      setState(() => _sceneMounted = false);
      await _frames(8);
      checks['disposal'] = {
        'liveTextures': SampledGlassRuntime.liveTextures,
        'liveShaders': SampledGlassRuntime.liveShaders,
        'pass':
            SampledGlassRuntime.liveTextures == 0 &&
            SampledGlassRuntime.liveShaders == 0,
      };
      setState(() => _sceneMounted = true);
      await _frames(60);
      checks['performance'] = {
        'frames': raster.length,
        'rasterP95Ms': raster.isEmpty
            ? null
            : raster[(raster.length * .95).floor()],
        'note': 'Windows profile sample; not a five-platform FPS or long-term leak guarantee.',
      };
      checks['platform'] = Platform.operatingSystem;
      checks['nativeShaderFilterSupported'] =
          ui.ImageFilter.isShaderFilterSupported;
      checks['canvasShaderPainted'] = SampledGlassRuntime.hasPainted;
      checks['failure'] = SampledGlassRuntime.failure;
      checks['gatePassed'] =
          variants.keys.every((k) => (checks[k] as Map)['pass'] == true) &&
          (checks['cache'] as Map)['pass'] == true &&
          (checks['disposal'] as Map)['pass'] == true;
      await File('$_output/results.json')
          .writeAsString(const JsonEncoder.withIndent('  ').convert(checks));
      setState(
        () => _status = checks['gatePassed'] == true
            ? 'Optical gate PASS — pointer ready'
            : 'Optical gate FAIL',
      );
    } on Object catch (e, s) {
      await File('$_output/error.txt').writeAsString('$e\n$s');
      if (mounted) setState(() => _status = 'ERROR: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff171c2b),
    body: Center(
      child: SizedBox(
        width: _sceneSize.width,
        height: _sceneSize.height,
        child: Column(
          children: [
            Expanded(
              child: RepaintBoundary(
                key: _scene,
                child: !_sceneMounted
                    ? const SizedBox.expand()
                    : LiquidGlassScope(
                        transparency: 1,
                        lensShaderEnabled: true,
                        lensIntensity: 1,
                        lensShaderSupported: false,
                        backgroundImage: const AssetImage(
                          'assets/images/default_background.png',
                        ),
                        child: SampledGlassBackdrop(
                          enabled: true,
                          revision: 1,
                          background: const CustomPaint(painter: _Grid()),
                          child: Stack(
                            children: [
                              Positioned.fromRect(
                                rect: _glassRect,
                                child: LiquidGlassSurface(
                                  borderRadius: BorderRadius.circular(28),
                                  enableHoverLens: _lens,
                                  opticalControls: _controls,
                                  child: const Center(
                                    child: RepaintBoundary(
                                      child: Text(
                                        '43 : 61 : 99',
                                        style: TextStyle(
                                          fontSize: 36,
                                          color: Color(0xff1a2540),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const Positioned(
                                left: 595,
                                top: 135,
                                width: 165,
                                height: 120,
                                child: LiquidGlassSurface(
                                  child: Center(child: Text('Shared cache')),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
            ),
            SizedBox(
              height: 50,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_status, style: const TextStyle(color: Colors.white)),
                  TextButton(
                    onPressed: () async {
                      await File('$_output/pointer-resources.json')
                          .writeAsString(
                            jsonEncode({
                              'captures': SampledGlassRuntime.captures,
                              'liveTextures': SampledGlassRuntime.liveTextures,
                              'liveShaders': SampledGlassRuntime.liveShaders,
                              'failure': SampledGlassRuntime.failure,
                            }),
                          );
                    },
                    child: const Text('Record resources'),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _lens = !_lens),
                    child: Text(_lens ? 'Lens ON' : 'Lens OFF'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Grid extends CustomPainter {
  const _Grid();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xffd9e9ed),
    );
    for (var x = 0.0; x < size.width; x += 12) {
      canvas.drawRect(
        Rect.fromLTWH(x, 0, 4, size.height),
        Paint()..color = const Color(0xff24354c),
      );
    }
    for (var y = 0.0; y < size.height; y += 12) {
      canvas.drawRect(
        Rect.fromLTWH(0, y, size.width, 2),
        Paint()..color = const Color(0xfffaf8ee),
      );
    }
    canvas.drawRect(
      const Rect.fromLTWH(90, 105, 190, 60),
      Paint()..color = const Color(0xffe77b64),
    );
    canvas.drawRect(
      const Rect.fromLTWH(430, 285, 220, 48),
      Paint()..color = const Color(0xff539cbe),
    );
  }

  @override
  bool shouldRepaint(_Grid oldDelegate) => false;
}

Future<void> _runApplicationProbe() async {
  final now = DateTime(2026, 10, 2, 12);
  final key = GlobalKey();
  await Directory(_output).create(recursive: true);
  // Use a real decoded cover texture and the full existing application UI.
  final recorder = ui.PictureRecorder();
  const _Grid().paint(Canvas(recorder), const Size(820, 510));
  final picture = recorder.endRecording();
  final image = await picture.toImage(820, 510);
  final coverPath = '$_output/app-fixture.png';
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File(coverPath).writeAsBytes(bytes!.buffer.asUint8List());
  } finally {
    image.dispose();
    picture.dispose();
  }
  final repository = MemoryCountdownRepository(
    initialEvents: [
      CountdownEvent(
        id: 'qa-event-1',
        title: 'Liquid Glass 集成验证',
        targetAt: now.add(const Duration(days: 43)),
        createdAt: now,
        coverImagePath: coverPath,
      ),
      CountdownEvent(
        id: 'qa-event-2',
        title: '原有倒计时功能',
        targetAt: now.add(const Duration(hours: 8)),
        createdAt: now,
        allDay: false,
      ),
    ],
  );
  runApp(
    RepaintBoundary(
      key: key,
      child: App(
        now: now,
        repository: repository,
        glassSettingsStore: MemoryGlassSettingsStore(initialTransparency: .92),
        launchAtStartupService: MemoryLaunchAtStartupService(
          isSupported: false,
        ),
      ),
    ),
  );
  for (var i = 0; i < 150 && !SampledGlassRuntime.hasPainted; i++) {
    await _frames(1);
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  await _frames(90);
  await _capture(key, 'countdown-application');
  await File('$_output/application-results.json').writeAsString(
    jsonEncode({
      'canvasShaderPainted': SampledGlassRuntime.hasPainted,
      'captures': SampledGlassRuntime.captures,
      'liveTextures': SampledGlassRuntime.liveTextures,
      'liveShaders': SampledGlassRuntime.liveShaders,
      'events': (await repository.load())?.length,
      'userDataAccessed': false,
      'failure': SampledGlassRuntime.failure,
    }),
  );
}
