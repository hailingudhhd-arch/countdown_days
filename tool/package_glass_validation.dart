// Observable GPU validation of the actual application package adapter.
// This is a separate diagnostic entry, never an alternative production UI.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:countdown_days/app/glass_environment.dart';
import 'package:countdown_days/app/hover_lens.dart';
import 'package:countdown_days/app/liquid_glass_sampled.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

const output = String.fromEnvironment('VERIFY_DIR');
const glassRect = Rect.fromLTWH(140, 110, 420, 250);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await preparePackageGlass();
  runApp(
    const MaterialApp(debugShowCheckedModeBanner: false, home: Validation()),
  );
}

class Validation extends StatefulWidget {
  const Validation({super.key});
  @override
  State<Validation> createState() => ValidationState();
}

class ValidationState extends State<Validation>
    with SingleTickerProviderStateMixin {
  final scene = GlobalKey();
  final light = GlassEnvironmentController();
  late final HoverLensController hover = HoverLensController(vsync: this)
    ..setEnabled(true);
  final timings = <FrameTiming>[];
  var controls = const SampledGlassControls();
  var transparency = 1.0;
  var mountedScene = true;
  var translation = Offset.zero;
  var label = 'Validating actual package shader';

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(record);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(verify()));
  }

  void record(List<FrameTiming> frames) => timings.addAll(frames);

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(record);
    hover.dispose();
    light.dispose();
    super.dispose();
  }

  Future<void> frames(int count) async {
    for (var i = 0; i < count; i++) {
      SchedulerBinding.instance.scheduleFrame();
      await SchedulerBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 8));
    }
  }

  Future<Uint8List> capture(String name) async {
    await frames(5);
    final boundary =
        scene.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      await File('$output/$name.png').writeAsBytes(png!.buffer.asUint8List());
      return raw!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  Map<String, double> difference(Uint8List a, Uint8List b) {
    var edge = 0.0, center = 0.0;
    var en = 0, cn = 0;
    for (var y = 114; y < 356; y++) {
      for (var x = 144; x < 556; x++) {
        final isEdge = x < 157 || x > 543 || y < 127 || y > 343;
        final isCenter = x > 240 && x < 440 && y > 210 && y < 270;
        if (!isEdge && !isCenter) {
          continue;
        }
        for (var c = 0; c < 3; c++) {
          final index = (y * 820 + x) * 4 + c;
          final diff = (a[index] - b[index]).abs();
          if (isEdge) {
            edge += diff;
            en++;
          }
          if (isCenter) {
            center += diff;
            cn++;
          }
        }
      }
    }
    return {'edge': edge / en, 'center': center / cn};
  }

  // Independently calculated Snell-law ray probes for this fixed 24px bevel,
  // n=1.24, reach scale=.55, orthographic view. These compare actual GPU output
  // to a physical reference rather than treating a visible white rim as proof.
  // The RG diagnostic represents signed displacement, +/-64px, after clamping.
  Map<String, Object?> edgeRayProfile(Uint8List uv) {
    Offset ray(int x, int y) {
      final at = (y * 820 + x) * 4;
      return Offset((uv[at] / 255 - .5) * 128, (uv[at + 1] / 255 - .5) * 128);
    }

    final references = <(int, double)>[
      (111, 41.24085),
      (114, 26.99679),
      (118, 17.99063),
      (122, 12.10745),
      (128, 5.37428),
      (134, 0.0),
    ];
    final probes = <Map<String, Object?>>[];
    for (final (y, expected) in references) {
      final actual = ray(350, y);
      probes.add({
        'x': 350, 'y': y, 'inwardDistance': y + .5 - glassRect.top,
        'expectedY': expected, 'measuredX': actual.dx, 'measuredY': actual.dy,
        // Cached 8-bit normals and 8-bit screenshot quantization cause <2px
        // error. This tolerance is fixed and does not depend on the output.
        'pass': actual.dx.abs() < .8 && (actual.dy - expected).abs() < 2,
      });
    }
    final top = ray(350, 114);
    final bottom = ray(350, 355);
    final left = ray(144, 230);
    final right = ray(555, 230);
    final corner = ray(156, 126);
    final center = ray(350, 235);
    final directions =
        top.dy > 20 &&
        bottom.dy < -20 &&
        left.dx > 20 &&
        right.dx < -20 &&
        corner.dx > 3 &&
        corner.dy > 3 &&
        (corner.dx - corner.dy).abs() < 2;
    return {
      'reference':
          'Snell n=1.24, quarter-circle bevel=24 logical px, scale=.55',
      'probes': probes,
      'fourEdgesAndRoundedCornerBendInward': directions,
      'cornerRay': [corner.dx, corner.dy],
      'centerRay': [center.dx, center.dy],
      'pass':
          directions &&
          center.distance < .8 &&
          probes.every((p) => p['pass'] == true),
    };
  }

  Future<void> verify() async {
    await Directory(output).create(recursive: true);
    final results = <String, Object?>{};
    try {
      for (var i = 0; !SampledGlassRuntime.hasPainted && i < 150; i++) {
        await frames(1);
      }
      if (!SampledGlassRuntime.hasPainted) {
        throw StateError('No package paint: ${SampledGlassRuntime.failure}');
      }
      final base = await capture('final');
      final variants = <String, SampledGlassControls>{
        'refraction-off': const SampledGlassControls(refraction: 0),
        'dispersion-off': const SampledGlassControls(dispersion: 0),
        'fresnel-off': const SampledGlassControls(fresnel: 0),
        'specular-off': const SampledGlassControls(specular: 0),
      };
      for (final entry in variants.entries) {
        setState(() => controls = entry.value);
        final diff = difference(base, await capture(entry.key));
        results[entry.key] = {
          ...diff,
          'pass': diff['edge']! > 0.01 && diff['center']! < 0.01,
        };
      }
      setState(() => controls = const SampledGlassControls(blur: 0));
      final clear = difference(base, await capture('clear-blur-off'));
      results['100-percent-no-blur'] = {
        ...clear,
        'pass': clear['edge'] == 0 && clear['center'] == 0,
      };
      setState(() {
        transparency = 0.8;
        controls = const SampledGlassControls();
      });
      final frosted = await capture('80-percent');
      setState(() => controls = const SampledGlassControls(blur: 0));
      final blur = difference(frosted, await capture('80-percent-blur-off'));
      results['blur-below-100'] = {...blur, 'pass': blur['center']! > 0.1};
      setState(() {
        transparency = 1;
        controls = const SampledGlassControls();
      });
      await frames(8);
      // Light-only ablation: no pointer lens is active here. This proves
      // the moving rim comes from lighting rather than central magnification.
      light.setHovering(true);
      light.queuePointer(
        globalPosition: const Offset(550, 350),
        surfaceBounds: glassRect,
        viewportSize: const Size(820, 560),
      );
      await frames(8);
      final lighting = difference(base, await capture('dynamic-light'));
      results['dynamic-light-without-lens'] = {
        ...lighting,
        'pass': lighting['edge']! > 0.01 && lighting['center']! < 0.01,
      };
      light.setHovering(false);
      await frames(5);
      // A cached boundary must refresh its UV mapping when a parent moves.
      setState(() => translation = const Offset(31, 17));
      final translated = difference(base, await capture('translated-parent'));
      results['parent-transform-sampling'] = {
        ...translated,
        'pass': translated['center']! < 0.01,
      };
      setState(() => translation = Offset.zero);
      await frames(8);
      final capturesBefore = SampledGlassRuntime.captures;
      final geometryBefore = SampledGlassRuntime.geometryRenders;
      hover.moveTo(const Offset(160, 120), glassRect.size);
      light.setHovering(true);
      light.queuePointer(
        globalPosition: const Offset(300, 230),
        surfaceBounds: glassRect,
        viewportSize: const Size(820, 560),
      );
      await frames(35);
      final lens = difference(base, await capture('pointer-lens'));
      results['pointer-lens'] = {...lens, 'pass': lens['center']! > 0.1};
      hover.exit();
      light.setHovering(false);
      await frames(35);
      for (var i = 0; i < 120; i++) {
        hover.moveTo(Offset(60.0 + (i % 6) * 55, 100), glassRect.size);
        await frames(1);
      }
      results['cache'] = {
        'capturesBefore': capturesBefore,
        'capturesAfter': SampledGlassRuntime.captures,
        'geometryBefore': geometryBefore,
        'geometryAfter': SampledGlassRuntime.geometryRenders,
        'pass':
            capturesBefore == SampledGlassRuntime.captures &&
            geometryBefore == SampledGlassRuntime.geometryRenders,
      };
      hover.exit();
      await frames(30);
      for (var i = 1; i <= 6; i++) {
        setState(() => controls = SampledGlassControls(debugMode: i));
        final debug = await capture('debug-$i');
        if (i == 3) {
          results['edge-ray-profile'] = edgeRayProfile(debug);
        }
      }
      setState(() => mountedScene = false);
      await frames(15);
      results['disposal'] = {
        'liveTextures': SampledGlassRuntime.liveTextures,
        'liveShaders': SampledGlassRuntime.liveShaders,
        'pass':
            SampledGlassRuntime.liveTextures == 0 &&
            SampledGlassRuntime.liveShaders == 0,
      };
      final raster =
          timings.map((t) => t.rasterDuration.inMicroseconds / 1000).toList()
            ..sort();
      results['performance'] = {
        'frames': raster.length,
        'rasterP95Ms': raster.isEmpty
            ? null
            : raster[(raster.length * .95).floor()],
        'scope': 'One surface, Windows profile, bounded sample; not a five-platform FPS claim',
      };
      results['renderer'] = SampledGlassRuntime.renderer;
      results['shaderFilterSupported'] = ui.ImageFilter.isShaderFilterSupported;
      results['failure'] = SampledGlassRuntime.failure;
      results['gatePassed'] = results.values
          .whereType<Map<String, Object?>>()
          .where((m) => m.containsKey('pass'))
          .every((m) => m['pass'] == true);
      await File('$output/results.json')
          .writeAsString(const JsonEncoder.withIndent('  ').convert(results));
      setState(() => label = 'GPU gate ${results['gatePassed']}');
    } on Object catch (error, stack) {
      await File('$output/error.txt').writeAsString('$error\n$stack');
      if (mounted) {
        setState(() => label = '$error');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF121C32),
    body: Center(
      child: SizedBox(
        width: 820,
        height: 560,
        child: Column(
          children: [
            Expanded(
              child: RepaintBoundary(
                key: scene,
                child: !mountedScene
                    ? const SizedBox.expand()
                    : SampledGlassBackdrop(
                        enabled: true,
                        revision: 1,
                        background: const CustomPaint(painter: Grid()),
                        child: Stack(
                          children: [
                            Positioned.fromRect(
                              rect: glassRect,
                              child: Transform.translate(
                                offset: translation,
                                child: SampledGlassLayer(
                                  borderRadius: BorderRadius.circular(28),
                                  strength: 1,
                                  transparency: transparency,
                                  hover: hover,
                                  environment: light,
                                  controls: controls,
                                  fallback: const ColoredBox(
                                    color: Color(0x332211FF),
                                  ),
                                  child: const SizedBox.expand(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
            SizedBox(
              height: 60,
              child: Center(
                child: Text(label, style: const TextStyle(color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class Grid extends CustomPainter {
  const Grid();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFDBEAF0),
    );
    for (var x = 0.0; x < size.width; x += 12) {
      canvas.drawRect(
        Rect.fromLTWH(x, 0, 4, size.height),
        Paint()..color = const Color(0xFF294A74),
      );
    }
    for (var y = 0.0; y < size.height; y += 12) {
      canvas.drawRect(
        Rect.fromLTWH(0, y, size.width, 2),
        Paint()..color = const Color(0xFFFAF8EE),
      );
    }
  }

  @override
  bool shouldRepaint(Grid oldDelegate) => false;
}
