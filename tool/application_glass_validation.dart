// Execute the real production entry and inspect its existing render tree.
// This entry is QA only: there is no alternate card, material, or settings UI.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/app/liquid_glass_sampled.dart';
import 'package:countdown_days/app/windows_background_bridge.dart';
import 'package:countdown_days/main.dart' as production;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

final output =
    Platform.environment['COUNTDOWN_GLASS_VERIFY_DIR'] ??
    const String.fromEnvironment('VERIFY_DIR');

Future<void> main() async {
  await production.main();
  // Exercise the real accessibility tree even without a screen reader.
  final semantics = WidgetsBinding.instance.ensureSemantics();
  unawaited(verify().whenComplete(semantics.dispose));
}

Future<void> frames(int count) async {
  for (var i = 0; i < count; i++) {
    SchedulerBinding.instance.scheduleFrame();
    await SchedulerBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 12));
  }
}

List<Element> findElements(bool Function(Element) match) {
  final result = <Element>[];
  void visit(Element element) {
    if (match(element)) {
      result.add(element);
    }
    element.visitChildren(visit);
  }

  final root = WidgetsBinding.instance.rootElement;
  if (root != null) {
    visit(root);
  }
  return result;
}

Future<void> capture(String name) async {
  await frames(8);
  final view = RendererBinding.instance.renderViews.first;
  final tree = view.owner?.semanticsOwner?.rootSemanticsNode;
  await File('$output/$name-semantics.txt')
      .writeAsString(tree?.toStringDeep() ?? 'No semantics tree');
  // QA snapshot of an existing release/profile render tree. debugLayer
  // intentionally returns null without assertions; layer is the real frame.
  // ignore: invalid_use_of_protected_member
  final layer = view.layer! as OffsetLayer;
  final image = await layer.toImage(
    Offset.zero & view.configuration.physicalConstraints.biggest,
  );
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$output/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
  } finally {
    image.dispose();
  }
}

Future<void> verify() async {
  await Directory(output).create(recursive: true);
  final timings = <FrameTiming>[];
  void record(List<FrameTiming> values) => timings.addAll(values);
  SchedulerBinding.instance.addTimingsCallback(record);
  try {
    await frames(100);
    final surfaces = findElements((e) => e.widget is LiquidGlassSurface);
    final sampled = findElements((e) => e.widget is SampledGlassLayer);
    final cards = surfaces
        .where(
          (e) => e.widget.key.toString().contains('countdown-liquid-glass-'),
        )
        .toList();
    final backend = await WindowsBackgroundBridge.loadDwmState();
    final result = <String, Object?>{
      'actualImpellerActive': backend?.impellerActive,
      'legacyIntelCompatibility': backend?.legacyIntelCompatibility,
      'entry': 'production.main() / App / original countdown page',
      'savedUserData': 'isolated copy; original user files untouched',
      'surfaces': surfaces.length,
      'sampledLayers': sampled.length,
      'countdownCards': cards.length,
      'renderer': SampledGlassRuntime.renderer,
      'hasPainted': SampledGlassRuntime.hasPainted,
      'failure': SampledGlassRuntime.failure,
      'shaderFilterSupported': ui.ImageFilter.isShaderFilterSupported,
      'transparency': sampled.isEmpty
          ? null
          : (sampled.first.widget as SampledGlassLayer).transparency,
    };
    await capture('actual-main');
    if (cards.isNotEmpty) {
      final box = cards.first.findRenderObject()! as RenderBox;
      final center = box.localToGlobal(box.size.center(Offset.zero));
      GestureBinding.instance.handlePointerEvent(
        const PointerAddedEvent(device: 7, kind: ui.PointerDeviceKind.mouse),
      );
      await frames(20);
      timings.clear();
      for (var i = 0; i < 40; i++) {
        GestureBinding.instance.handlePointerEvent(
          PointerHoverEvent(
            timeStamp: Duration(milliseconds: i * 16),
            device: 7,
            kind: ui.PointerDeviceKind.mouse,
            position: center + Offset(i / 2, -6),
          ),
        );
        await frames(1);
      }
      await frames(2);
      final steady =
          timings.map((t) => t.rasterDuration.inMicroseconds / 1000).toList()
            ..sort();
      result['steadyPointerFrames'] = steady.length;
      result['steadyPointerRasterP95Ms'] = steady.isEmpty
          ? null
          : steady[(steady.length * .95).floor()];
      await capture('actual-main-hover');
      result['cardSize'] = {'width': box.size.width, 'height': box.size.height};
      GestureBinding.instance.handlePointerEvent(
        const PointerRemovedEvent(device: 7, kind: ui.PointerDeviceKind.mouse),
      );
    }
    final settings = findElements(
      (e) => e.widget.key == const ValueKey('liquid-glass-settings'),
    );
    result['settingsButtonLocated'] = settings.isNotEmpty;
    if (settings.isNotEmpty) {
      final box = settings.first.findRenderObject()! as RenderBox;
      final center = box.localToGlobal(box.size.center(Offset.zero));
      GestureBinding.instance.handlePointerEvent(
        PointerDownEvent(pointer: 19, position: center),
      );
      // Readback of a full production scene is slow on this legacy GPU.
      // Click before doing it: holding a tooltip-enabled icon through readback
      // tests a long press and suppresses the normal settings click.
      await frames(1);
      GestureBinding.instance.handlePointerEvent(
        PointerUpEvent(pointer: 19, position: center),
      );
      await frames(40);
      await capture('actual-settings');
      result['settingsSliderLocated'] = findElements(
        (e) => e.widget.key == const ValueKey('glass-transparency-slider'),
      ).isNotEmpty;
      final slider = findElements(
        (e) => e.widget.key == const ValueKey('glass-transparency-slider'),
      );
      if (slider.isNotEmpty) {
        final target = slider.first.findRenderObject()! as RenderBox;
        final start = target.localToGlobal(
          Offset(target.size.width - 24, target.size.height / 2),
        );
        final end = target.localToGlobal(
          Offset(24 + (target.size.width - 48) * .8025, target.size.height / 2),
        );
        GestureBinding.instance.handlePointerEvent(
          PointerDownEvent(pointer: 21, position: start),
        );
        await frames(2);
        GestureBinding.instance.handlePointerEvent(
          PointerMoveEvent(pointer: 21, position: end, delta: end - start),
        );
        await frames(45);
        await capture('actual-settings-slider-dragged');
        GestureBinding.instance.handlePointerEvent(
          PointerUpEvent(pointer: 21, position: end),
        );
        await frames(35);
      }
    }
    final raster =
        timings.map((t) => t.rasterDuration.inMicroseconds / 1000).toList()
          ..sort();
    result['obsoleteCompatibilityBannerVisible'] = findElements(
      (e) => e.widget.key == const ValueKey('lens-compatibility-warning'),
    ).isNotEmpty;
    result['rasterP95Ms'] = raster.isEmpty
        ? null
        : raster[(raster.length * .95).floor()];
    result['captures'] = SampledGlassRuntime.captures;
    result['geometryRenders'] = SampledGlassRuntime.geometryRenders;
    result['gatePassed'] =
        SampledGlassRuntime.hasPainted &&
        SampledGlassRuntime.failure == null &&
        cards.isNotEmpty &&
        sampled.isNotEmpty &&
        result['settingsSliderLocated'] == true;
    await File('$output/results.json')
        .writeAsString(const JsonEncoder.withIndent('  ').convert(result));
  } on Object catch (error, stack) {
    await File('$output/error.txt').writeAsString('$error\n$stack');
  } finally {
    SchedulerBinding.instance.removeTimingsCallback(record);
  }
}
