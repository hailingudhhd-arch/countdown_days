// Actual GPU interaction verification of the production controls/compositor.
// No replacement shader, synthetic beat, random input, or altered test gates.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:countdown_days/app/jelly_button.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/app/liquid_glass_controls.dart';
import 'package:countdown_days/app/liquid_glass_sampled.dart';
import 'package:countdown_days/app/windows_background_bridge.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;

final output =
    Platform.environment['COUNTDOWN_GLASS_VERIFY_DIR'] ??
    const String.fromEnvironment('VERIFY_DIR');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await glass.LiquidGlassWidgets.initialize(enablePerformanceMonitor: false);
  await preparePackageGlass();
  runApp(
    glass.LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      child: const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: InteractionValidation(),
      ),
    ),
  );
}

class InteractionValidation extends StatefulWidget {
  const InteractionValidation({super.key});
  @override
  State<InteractionValidation> createState() => _InteractionValidationState();
}

class _InteractionValidationState extends State<InteractionValidation> {
  final scene = GlobalKey();
  final button = GlobalKey();
  final toggle = GlobalKey();
  final slider = GlobalKey();
  final focus = FocusNode();
  var controls = const SampledGlassControls();
  var value = 43.61;
  var enabled = false;
  var presses = 0;
  double? committed;
  var live = true;
  var timestamp = 0;
  final pointers = <int, Offset>{};
  final timings = <FrameTiming>[];

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(record);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(verify()));
  }

  void record(List<FrameTiming> values) => timings.addAll(values);
  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(record);
    focus.dispose();
    super.dispose();
  }

  Future<void> frames(int n) async {
    for (var i = 0; i < n; i++) {
      SchedulerBinding.instance.scheduleFrame();
      await SchedulerBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 8));
    }
  }

  Duration get time => Duration(microseconds: timestamp += 16000);
  void key(
    PhysicalKeyboardKey physical,
    LogicalKeyboardKey logical,
    ui.KeyEventType type,
  ) {
    // Use the embedder input entry, including FocusManager/Shortcuts dispatch.
    // HardwareKeyboard.handleKeyEvent alone updates its key state but bypasses
    // the KeyEventManager key-message dispatch used by the actual app.
    ServicesBinding.instance.platformDispatcher.onKeyData?.call(
      ui.KeyData(
        timeStamp: time,
        type: type,
        physical: physical.usbHidUsage,
        logical: logical.keyId,
        character: null,
        // This QA injects the event rather than receiving a paired native raw
        // message. The SDK dispatches solitary synthesized packets immediately.
        synthesized: true,
      ),
    );
  }

  void down(int id, Offset p) {
    pointers[id] = p;
    GestureBinding.instance.handlePointerEvent(
      PointerDownEvent(
        pointer: id,
        kind: ui.PointerDeviceKind.touch,
        position: p,
        timeStamp: time,
      ),
    );
  }

  void move(int id, Offset p) {
    final delta = p - (pointers[id] ?? p);
    pointers[id] = p;
    GestureBinding.instance.handlePointerEvent(
      PointerMoveEvent(
        pointer: id,
        kind: ui.PointerDeviceKind.touch,
        position: p,
        delta: delta,
        timeStamp: time,
      ),
    );
  }

  void up(int id, Offset p) => GestureBinding.instance.handlePointerEvent(
    PointerUpEvent(
      pointer: id,
      kind: ui.PointerDeviceKind.touch,
      position: p,
      timeStamp: time,
    ),
  );

  Rect bounds(GlobalKey key) {
    final box = key.currentContext!.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Rect inScene(Rect rect) {
    final box = scene.currentContext!.findRenderObject()! as RenderBox;
    return Rect.fromPoints(
      box.globalToLocal(rect.topLeft),
      box.globalToLocal(rect.bottomRight),
    );
  }

  Rect opticalBounds(GlobalKey control) {
    final surfaces = <Element>[];
    void visit(Element element) {
      if (element.widget is SampledGlassLayer) surfaces.add(element);
      element.visitChildren(visit);
    }

    visit(control.currentContext! as Element);
    if (surfaces.length != 1) {
      throw StateError(
        'Expected one actual optical surface, found ${surfaces.length}',
      );
    }
    final box = surfaces.single.findRenderObject()! as RenderBox;
    return Rect.fromPoints(
      box.localToGlobal(Offset.zero),
      box.localToGlobal(box.size.bottomRight(Offset.zero)),
    );
  }

  Future<Uint8List> capture(String name) async {
    await frames(5);
    final box =
        scene.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await box.toImage(pixelRatio: 1);
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      await File('$output/$name.png').writeAsBytes(png!.buffer.asUint8List());
      return raw!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  double difference(Uint8List a, Uint8List b, Rect region) {
    var sum = 0.0;
    var count = 0;
    for (
      var y = region.top.floor().clamp(0, 519);
      y < region.bottom.ceil().clamp(0, 520);
      y++
    ) {
      for (
        var x = region.left.floor().clamp(0, 819);
        x < region.right.ceil().clamp(0, 820);
        x++
      ) {
        for (var c = 0; c < 3; c++) {
          sum += (a[(y * 820 + x) * 4 + c] - b[(y * 820 + x) * 4 + c]).abs();
          count++;
        }
      }
    }
    return count == 0 ? 0 : sum / count;
  }

  Future<Map<String, Object?>> opticalCheck(
    String name,
    Rect region, {
    bool track = false,
  }) async {
    setState(() => controls = const SampledGlassControls());
    await frames(18);
    final normal = await capture('$name-on');
    setState(() => controls = const SampledGlassControls(refraction: 0));
    final off = await capture('$name-refraction-off');
    final delta = difference(normal, off, region);
    final result = <String, Object?>{
      'refractionDifference': delta,
      'pass': delta > .05,
    };
    if (track) {
      // The fixture has no black background or text inside these thumb ROIs.
      // Transparent SDF corners must composite over the grid/track, not erase
      // the rectangular layer to black (a desktop alpha-compositing regression).
      var blackPixels = 0;
      for (
        var y = region.top.floor().clamp(0, 519);
        y < region.bottom.ceil().clamp(0, 520);
        y++
      ) {
        for (
          var x = region.left.floor().clamp(0, 819);
          x < region.right.ceil().clamp(0, 820);
          x++
        ) {
          final i = (y * 820 + x) * 4;
          if (normal[i] + normal[i + 1] + normal[i + 2] <= 3) blackPixels++;
        }
      }
      result['unexpectedBlackPixels'] = blackPixels;
      result['pass'] = result['pass'] == true && blackPixels == 0;
    }
    // Hold the same actual pointer state and change one uniform at a time.
    // A nonzero pixel difference proves that this moving control executes
    // each optical term, rather than only loading an unused shader asset.
    for (final effect in <String, SampledGlassControls>{
      'dispersion': const SampledGlassControls(dispersion: 0),
      'fresnel': const SampledGlassControls(fresnel: 0),
      'specular': const SampledGlassControls(specular: 0),
    }.entries) {
      setState(() => controls = effect.value);
      final removed = await capture('$name-${effect.key}-off');
      final amount = difference(normal, removed, region);
      result['${effect.key}Difference'] = amount;
      result['pass'] = result['pass'] == true && amount > .001;
    }
    if (track) {
      setState(() => controls = const SampledGlassControls(trackContent: 0));
      final noTrack = await capture('$name-track-off');
      final amount = difference(normal, noTrack, region);
      result['trackSourceDifference'] = amount;
      result['pass'] = result['pass'] == true && amount > .05;
    }
    setState(() => controls = const SampledGlassControls());
    await frames(5);
    return result;
  }

  Future<Map<String, Object?>> pointerLightCheck(
    String name,
    GlobalKey controlKey,
    Offset pressPoint,
  ) async {
    // Isolate the real specular output so a background/shape change cannot
    // masquerade as pointer-following light. Use mouse hover, without dragging.
    // Hold the real control first: its resting white physical thumb deliberately
    // fades into transparent glass under pressure in the upstream implementation.
    down(61, pressPoint);
    await frames(50);
    // Measure the complete actual thumb AFTER its pressure bloom. A switch's
    // flat center has no specular contribution; an inset track rectangle misses
    // its expanded edge and cannot validate the pointer light.
    final control = opticalBounds(controlKey);
    setState(() => controls = const SampledGlassControls(debugMode: 6));
    GestureBinding.instance.handlePointerEvent(
      const PointerAddedEvent(device: 9, kind: ui.PointerDeviceKind.mouse),
    );
    Future<Uint8List> at(double fraction, String suffix) async {
      GestureBinding.instance.handlePointerEvent(
        PointerHoverEvent(
          device: 9,
          kind: ui.PointerDeviceKind.mouse,
          position: Offset(
            control.left + control.width * fraction,
            control.center.dy,
          ),
          timeStamp: time,
        ),
      );
      await frames(12);
      return capture('$name-light-$suffix');
    }

    final left = await at(.3, 'left');
    final right = await at(.7, 'right');
    final amount = difference(left, right, inScene(control).inflate(8));
    GestureBinding.instance.handlePointerEvent(
      const PointerRemovedEvent(device: 9, kind: ui.PointerDeviceKind.mouse),
    );
    up(61, pressPoint);
    setState(() => controls = const SampledGlassControls());
    await frames(3);
    return {'specularPointerDifference': amount, 'pass': amount > .001};
  }

  Future<void> verify() async {
    await Directory(output).create(recursive: true);
    final results = <String, Object?>{};
    try {
      for (var i = 0; !SampledGlassRuntime.hasPainted && i < 150; i++) {
        await frames(1);
      }
      if (!SampledGlassRuntime.hasPainted) {
        throw StateError(
          'No actual shader paint: ${SampledGlassRuntime.failure}',
        );
      }
      await frames(25);
      await capture('idle');
      final captures = SampledGlassRuntime.captures;
      final geometry = SampledGlassRuntime.geometryRenders;
      var point = bounds(button).center;
      down(41, point);
      await frames(75);
      results['button-pressed'] = await opticalCheck(
        'button-pressed',
        inScene(bounds(button)).inflate(5),
      );
      up(41, point);
      await frames(60);
      results['button-callback'] = {'count': presses, 'pass': presses == 1};
      await capture('button-released');

      point = bounds(toggle).center;
      down(42, point);
      await frames(55);
      results['switch-pressed'] = await opticalCheck(
        'switch-pressed',
        inScene(bounds(toggle)).inflate(24),
        track: true,
      );
      up(42, point);
      await frames(55);
      results['switch-tap'] = {'value': enabled, 'pass': enabled};
      await capture('switch-on');
      final switchRect = bounds(toggle);
      point = Offset(switchRect.right - 18, switchRect.center.dy);
      down(43, point);
      for (var i = 1; i <= 8; i++) {
        point = Offset(
          switchRect.right - 18 - (switchRect.width - 23) * i / 8,
          switchRect.center.dy,
        );
        move(43, point);
        await frames(1);
      }
      up(43, point);
      await frames(55);
      results['switch-drag-off'] = {'value': enabled, 'pass': !enabled};
      await capture('switch-dragged-off');

      final sliderRect = bounds(slider);
      Offset location(double v) => Offset(
        sliderRect.left + 24 + (sliderRect.width - 48) * v / 100,
        sliderRect.center.dy,
      );
      point = location(value);
      down(44, point);
      final dragSamples = <Map<String, double>>[];
      for (final target in [100.0, 0.0, 80.25, 20.1, 80.25]) {
        point = location(target);
        move(44, point);
        await frames(2);
        dragSamples.add({'target': target, 'actual': value});
      }
      results['slider-drag-path'] = {
        'samples': dragSamples,
        'pass': dragSamples.every(
          (sample) => (sample['target']! - sample['actual']!).abs() < .00001,
        ),
      };
      await frames(70);
      final thumbRegion = Rect.fromCenter(
        center: inScene(point & const Size(1, 1)).center,
        width: 92,
        height: 70,
      );
      results['slider-dragged'] = await opticalCheck(
        'slider-dragged',
        thumbRegion,
        track: true,
      );
      up(44, point);
      await frames(60);
      results['slider-final-value'] = {
        'value': value,
        'committed': committed,
        'pass':
            (value - 80.25).abs() < .00001 &&
            committed != null &&
            (committed! - 80.25).abs() < .00001,
      };
      await capture('slider-released');
      focus.requestFocus();
      await frames(3);
      results['keyboard-focus'] = {
        'hasFocus': focus.hasFocus,
        'hasPrimaryFocus': focus.hasPrimaryFocus,
      };
      for (final shift in [false, true]) {
        if (shift) {
          key(
            PhysicalKeyboardKey.shiftLeft,
            LogicalKeyboardKey.shiftLeft,
            ui.KeyEventType.down,
          );
        }
        key(
          PhysicalKeyboardKey.arrowRight,
          LogicalKeyboardKey.arrowRight,
          ui.KeyEventType.down,
        );
        key(
          PhysicalKeyboardKey.arrowRight,
          LogicalKeyboardKey.arrowRight,
          ui.KeyEventType.up,
        );
        if (shift) {
          key(
            PhysicalKeyboardKey.shiftLeft,
            LogicalKeyboardKey.shiftLeft,
            ui.KeyEventType.up,
          );
        }
        await frames(3);
      }
      results['keyboard-fine'] = {
        'value': value,
        'pass': (value - 81.26).abs() < .00001,
      };
      results['button-pointer-light'] = await pointerLightCheck(
        'button',
        button,
        bounds(button).center,
      );
      results['switch-pointer-light'] = await pointerLightCheck(
        'switch',
        toggle,
        bounds(toggle).centerLeft + const Offset(14, 0),
      );
      results['slider-pointer-light'] = await pointerLightCheck(
        'slider',
        slider,
        location(value),
      );
      results['resource-cache'] = {
        'capturesBefore': captures,
        'capturesAfter': SampledGlassRuntime.captures,
        'geometryBefore': geometry,
        'geometryAfter': SampledGlassRuntime.geometryRenders,
        'pass':
            captures == SampledGlassRuntime.captures &&
            geometry == SampledGlassRuntime.geometryRenders,
      };
      final backend = await WindowsBackgroundBridge.loadDwmState();
      results['actualImpeller'] = backend?.impellerActive;
      results['failure'] = SampledGlassRuntime.failure;
      setState(() => live = false);
      await frames(12);
      results['disposal'] = {
        'textures': SampledGlassRuntime.liveTextures,
        'shaders': SampledGlassRuntime.liveShaders,
        'pass':
            SampledGlassRuntime.liveTextures == 0 &&
            SampledGlassRuntime.liveShaders == 0,
      };
      final raster =
          timings.map((v) => v.rasterDuration.inMicroseconds / 1000).toList()
            ..sort();
      results['performance'] = {
        'frames': raster.length,
        'rasterP95Ms': raster.isEmpty
            ? null
            : raster[(raster.length * .95).floor()],
        'scope': 'Bounded three-control Windows fixture; not a whole-app/five-platform FPS claim',
      };
      results['gatePassed'] =
          results.values
              .whereType<Map<String, Object?>>()
              .where((v) => v.containsKey('pass'))
              .every((v) => v['pass'] == true) &&
          SampledGlassRuntime.failure == null;
      await File('$output/results.json')
          .writeAsString(const JsonEncoder.withIndent('  ').convert(results));
    } on Object catch (error, stack) {
      await File('$output/error.txt').writeAsString('$error\n$stack');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF172338),
    body: Center(
      child: SizedBox(
        width: 820,
        height: 520,
        child: RepaintBoundary(
          key: scene,
          child: !live
              ? const SizedBox.expand()
              : LiquidGlassScope(
                  transparency: 1,
                  lensShaderEnabled: true,
                  lensIntensity: 1,
                  lensShaderSupported: true,
                  backgroundImage: const AssetImage(
                    'assets/images/default_background.png',
                  ),
                  child: SampledGlassOpticalScope(
                    controls: controls,
                    child: SampledGlassBackdrop(
                      enabled: true,
                      revision: 1,
                      background: const CustomPaint(painter: CalibrationGrid()),
                      child: Stack(
                        children: [
                          Positioned(
                            left: 80,
                            top: 100,
                            width: 180,
                            height: 60,
                            child: JellyButton(
                              key: button,
                              child: LiquidGlassCapsule(
                                radius: 30,
                                child: TextButton(
                                  onPressed: () => setState(() => presses++),
                                  child: const Text('按压 / PRESS'),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 440,
                            top: 112,
                            child: glass.GlassSwitch(
                              key: toggle,
                              width: 86,
                              height: 36,
                              value: enabled,
                              onChanged: (next) =>
                                  setState(() => enabled = next),
                              activeColor: const Color(0xFF18D388),
                            ),
                          ),
                          Positioned(
                            left: 100,
                            top: 300,
                            width: 600,
                            child: LiquidGlassSlider(
                              key: slider,
                              min: 0,
                              max: 100,
                              value: value,
                              focusNode: focus,
                              onChanged: (next) => setState(() => value = next),
                              onChangeEnd: (next) => committed = next,
                            ),
                          ),
                          Positioned(
                            left: 100,
                            top: 250,
                            child: Text(value.toStringAsFixed(2)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ),
    ),
  );
}

class CalibrationGrid extends CustomPainter {
  const CalibrationGrid();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFE7EEF5),
    );
    for (var x = 0.0; x < size.width; x += 16) {
      canvas.drawRect(
        Rect.fromLTWH(x, 0, 5, size.height),
        Paint()..color = const Color(0xFF284C7C),
      );
    }
    for (var y = 0.0; y < size.height; y += 16) {
      canvas.drawRect(
        Rect.fromLTWH(0, y, size.width, 2),
        Paint()..color = const Color(0xFFEEE4C8),
      );
    }
  }

  @override
  bool shouldRepaint(CalibrationGrid oldDelegate) => false;
}
