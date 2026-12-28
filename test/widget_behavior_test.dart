import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muscle_mapper/muscle_mapper.dart';

/// Loads SVGs through a function, and draws them as text or not at all.
class _FakeProvider implements AnatomyAssetProvider {
  _FakeProvider(this.load);
  final Future<String> Function(AnatomyView view) load;
  final built = <String>[];

  @override
  Future<String> getAnatomySvgRawString(
    AnatomyGender gender,
    AnatomyView view,
  ) => load(view);

  @override
  Widget buildSvgWidget(String svgString, {BoxFit fit = BoxFit.contain}) {
    built.add(svgString);
    final marker = RegExp('class="(.*?)"').firstMatch(svgString)?[1];
    return Text(marker ?? '');
  }
}

const _fullShape = '<path d="M0 0H100V100H0Z"/>';

String _svg({
  String marker = 'body',
  String attributes = 'viewBox="0 0 100 100"',
  String lats = _fullShape,
}) =>
    '<svg xmlns="http://www.w3.org/2000/svg" $attributes>'
    '<g id="body"><path class="$marker" d="M0 0H1V1Z"/></g>'
    '<g id="lats">$lats</g></svg>';

const _boundary = Key('boundary');

Widget _host(Widget child, {Size size = const Size(300, 300)}) => MaterialApp(
  home: Center(
    child: RepaintBoundary(
      key: _boundary,
      child: ColoredBox(
        color: Colors.white,
        child: SizedBox.fromSize(size: size, child: child),
      ),
    ),
  ),
);

/// Lets real asynchronous work (such as SVG decoding) and animations finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Counts pixels for which [test] returns true.
Future<int> _countPixels(
  WidgetTester tester,
  bool Function(int r, int g, int b) test,
) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_boundary),
  );
  final data = await tester.runAsync(() async {
    final image = await boundary.toImage();
    return image.toByteData(format: ui.ImageByteFormat.rawRgba);
  });
  var count = 0;
  for (var i = 0; i < data!.lengthInBytes; i += 4) {
    if (test(data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2))) {
      count++;
    }
  }
  return count;
}

void main() {
  setUp(() {
    MuscleMapper.clearCache();
    // Futures cached by an earlier test never complete in a later one.
    rootBundle.clear();
  });

  group('hit testing', () {
    /// Taps [at] (in viewBox units) and returns the reported muscles.
    Future<List<Muscle>> tapOn(
      WidgetTester tester,
      String svg,
      Offset at, {
      Size size = const Size(300, 300),
    }) async {
      final taps = <Muscle>[];
      await tester.pumpWidget(
        _host(
          MuscleMapper(
            assetProvider: _FakeProvider((_) async => svg),
            onMuscleTapped: taps.add,
          ),
          size: size,
        ),
      );
      await tester.pumpAndSettle();
      final center = tester.getCenter(find.byType(MuscleMapper));
      await tester.tapAt(center + (at - const Offset(50, 50)) * 3);
      await tester.pump();
      return taps;
    }

    final shapes = {
      'path': '<path d="M20 20H40V40H20Z"/>',
      'rect': '<rect x="20" y="20" width="20" height="20"/>',
      'circle': '<circle cx="30" cy="30" r="10"/>',
      'ellipse': '<ellipse cx="30" cy="30" rx="10" ry="8"/>',
      'polygon': '<polygon points="20,20 40,20 40,40 20,40"/>',
      'translate':
          '<g transform="translate(20 20)"><path d="M0 0H20V20H0Z"/></g>',
      'translate and scale':
          '<path transform="translate(20,20) scale(2)" d="M0 0H10V10H0Z"/>',
      'rotate': '<path transform="rotate(90 50 50)" d="M20 60H40V80H20Z"/>',
      'matrix': '<path transform="matrix(1 0 0 1 20 20)" d="M0 0H20V20H0Z"/>',
    };
    for (final MapEntry(key: name, value: shape) in shapes.entries) {
      testWidgets('supports $name', (tester) async {
        final svg = _svg(lats: shape);
        expect(await tapOn(tester, svg, const Offset(30, 30)), [Muscle.lats]);
        expect(await tapOn(tester, svg, const Offset(70, 70)), isEmpty);
      });
    }

    testWidgets('respects the transform of parent groups', (tester) async {
      const svg =
          '<svg xmlns="http://www.w3.org/2000/svg" '
          'viewBox="0 0 100 100"><g id="x" transform="translate(20 20)">'
          '<g id="lats"><path d="M0 0H20V20H0Z"/></g></g></svg>';
      expect(await tapOn(tester, svg, const Offset(30, 30)), [Muscle.lats]);
      expect(await tapOn(tester, svg, const Offset(10, 10)), isEmpty);
    });

    testWidgets('respects evenodd holes', (tester) async {
      final svg = _svg(
        lats:
            '<path fill-rule="evenodd" '
            'd="M0 0H100V100H0Z M20 20H40V40H20Z"/>',
      );
      expect(await tapOn(tester, svg, const Offset(30, 30)), isEmpty);
      expect(await tapOn(tester, svg, const Offset(70, 70)), [Muscle.lats]);
    });

    testWidgets('respects a viewBox that does not start at zero', (
      tester,
    ) async {
      final svg = _svg(
        attributes: 'viewBox="100 100 100 100"',
        lats: '<path d="M120 120H140V140H120Z"/>',
      );
      expect(await tapOn(tester, svg, const Offset(30, 30)), [Muscle.lats]);
      expect(await tapOn(tester, svg, const Offset(70, 70)), isEmpty);
    });

    testWidgets('uses width and height without a viewBox', (tester) async {
      final svg = _svg(
        attributes: 'width="100px" height="100px"',
        lats: '<path d="M20 20H40V40H20Z"/>',
      );
      expect(await tapOn(tester, svg, const Offset(30, 30)), [Muscle.lats]);
      expect(await tapOn(tester, svg, const Offset(70, 70)), isEmpty);
    });

    testWidgets('accounts for letterboxing', (tester) async {
      final svg = _svg(lats: '<path d="M20 20H40V40H20Z"/>');
      const size = Size(300, 500);
      expect(await tapOn(tester, svg, const Offset(30, 30), size: size), [
        Muscle.lats,
      ]);
      expect(
        await tapOn(tester, svg, const Offset(30, 5), size: size),
        isEmpty,
      );
    });

    testWidgets('accepts taps on a thin line between shapes', (tester) async {
      // The gap is 1.2 logical pixels wide.
      final svg = _svg(
        lats: '<path d="M20 20H49.8V80H20Z"/><path d="M50.2 20H80V80H50.2Z"/>',
      );
      expect(await tapOn(tester, svg, const Offset(50, 50)), [Muscle.lats]);
      expect(await tapOn(tester, svg, const Offset(50, 15)), isEmpty);
    });

    testWidgets('reports double taps', (tester) async {
      final taps = <Muscle>[], doubleTaps = <Muscle>[];
      await tester.pumpWidget(
        _host(
          MuscleMapper(
            assetProvider: _FakeProvider((_) async => _svg()),
            onMuscleTapped: taps.add,
            onMuscleDoubleTapped: doubleTaps.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final center = tester.getCenter(find.byType(MuscleMapper));
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(center);
      await tester.pump(const Duration(seconds: 1));
      expect(doubleTaps, [Muscle.lats]);
      expect(taps, isEmpty);
    });
  });

  group('loading', () {
    testWidgets('ignores a slow load of the previous view', (tester) async {
      final front = Completer<String>(), back = Completer<String>();
      final provider = _FakeProvider(
        (view) => view == AnatomyView.front ? front.future : back.future,
      );
      await tester.pumpWidget(_host(MuscleMapper(assetProvider: provider)));
      await tester.pumpWidget(
        _host(MuscleMapper(assetProvider: provider, view: AnatomyView.back)),
      );
      back.complete(_svg(marker: 'BACK'));
      await tester.pumpAndSettle();
      front.complete(_svg(marker: 'FRONT'));
      await tester.pumpAndSettle();
      expect(find.text('BACK'), findsOneWidget);
      expect(find.text('FRONT'), findsNothing);
    });

    testWidgets('does not flash when a provider is recreated', (tester) async {
      Widget build() => _host(
        MuscleMapper(
          assetProvider: _FakeProvider((_) async => _svg(marker: 'A')),
        ),
      );
      await tester.pumpWidget(build());
      await tester.pumpAndSettle();
      for (var i = 0; i < 40; i++) {
        await tester.pumpWidget(build());
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('A'), findsOneWidget);
      }
    });

    testWidgets('shows new content of a new provider', (tester) async {
      for (final marker in ['A', 'B']) {
        await tester.pumpWidget(
          _host(
            MuscleMapper(
              assetProvider: _FakeProvider((_) async => _svg(marker: marker)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(marker), findsOneWidget);
      }
    });

    testWidgets('does not report errors after being removed', (tester) async {
      final svg = Completer<String>();
      final errors = <Object>[];
      await tester.pumpWidget(
        _host(
          MuscleMapper(
            assetProvider: _FakeProvider((_) => svg.future),
            onError: errors.add,
          ),
        ),
      );
      await tester.pumpWidget(const SizedBox());
      svg.completeError(Exception('late'));
      await tester.pump();
      expect(errors, isEmpty);
    });

    testWidgets('errorBuilder can retry', (tester) async {
      var attempts = 0;
      final errors = <Object>[];
      await tester.pumpWidget(
        _host(
          MuscleMapper(
            // Throws synchronously, before returning a future.
            assetProvider: _FakeProvider(
              (_) => attempts++ == 0
                  ? throw Exception('offline')
                  : Future.value(_svg(marker: 'OK')),
            ),
            onError: errors.add,
            errorBuilder: (context, error, retry) =>
                TextButton(onPressed: retry, child: Text('$error')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(errors, hasLength(1));
      await tester.tap(find.text('Exception: offline'));
      await tester.pumpAndSettle();
      expect(find.text('OK'), findsOneWidget);
    });
  });

  group('layout', () {
    for (final axis in Axis.values) {
      testWidgets('keeps the aspect ratio in a ${axis.name} scroll view', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            home: SingleChildScrollView(
              scrollDirection: axis,
              child: MuscleMapper(
                assetProvider: _FakeProvider(
                  (_) async => _svg(attributes: 'viewBox="0 0 100 200"'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final size = tester.getSize(find.byType(MuscleMapper));
        expect(size.height, moreOrLessEquals(size.width * 2));
      });
    }
  });

  group('highlights', () {
    testWidgets('only build SVGs that are visible', (tester) async {
      final provider = _FakeProvider((_) async => _svg());
      Widget build(Set<Muscle> active, Duration duration) => _host(
        MuscleMapper(
          assetProvider: provider,
          activeMuscles: active,
          animationDuration: duration,
        ),
      );
      for (final duration in [
        Duration.zero,
        const Duration(milliseconds: 300),
      ]) {
        await tester.pumpWidget(build({}, duration));
        await tester.pumpAndSettle();
        expect(find.byType(ColorFiltered), findsNothing);
        await tester.pumpWidget(build({Muscle.lats}, duration));
        await tester.pumpAndSettle();
        expect(find.byType(ColorFiltered), findsOneWidget);
        await tester.pumpWidget(build({}, duration));
        await tester.pumpAndSettle();
        expect(find.byType(ColorFiltered), findsNothing);
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('semantics', () {
    testWidgets('exposes each muscle', (tester) async {
      final handle = tester.ensureSemantics();
      final taps = <Muscle>[];
      Widget build({String Function(Muscle)? label}) => _host(
        MuscleMapper(
          assetProvider: _FakeProvider((_) async => _svg()),
          activeMuscles: const {Muscle.lats},
          onMuscleTapped: taps.add,
          semanticLabelBuilder: label,
        ),
      );
      await tester.pumpWidget(build());
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.bySemanticsLabel('Lats')),
        matchesSemantics(
          label: 'Lats',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          hasTapAction: true,
        ),
      );
      tester.semantics.tap(find.semantics.byLabel('Lats'));
      expect(taps, [Muscle.lats]);

      await tester.pumpWidget(build(label: (_) => 'Dorsal'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Dorsal'), findsOneWidget);
      handle.dispose();
    });
  });

  group('bundled SVGs', () {
    for (final style in AnatomyStyle.values) {
      testWidgets('baseColor recolors the ${style.name} model', (tester) async {
        final provider = DefaultAnatomyProvider(style: style);
        bool isGreen(int r, int g, int b) => g > r + 100 && g > b + 100;

        await tester.pumpWidget(_host(MuscleMapper(assetProvider: provider)));
        await _settle(tester);
        expect(await _countPixels(tester, isGreen), 0);

        await tester.pumpWidget(
          _host(
            MuscleMapper(
              assetProvider: provider,
              baseColor: const Color(0xFF00FF00),
            ),
          ),
        );
        await _settle(tester);
        expect(await _countPixels(tester, isGreen), greaterThan(3000));
      });
    }

    testWidgets('highlights keep their color while fading out', (tester) async {
      Widget build(bool active) => _host(
        MuscleMapper(
          assetProvider: const DefaultAnatomyProvider(),
          muscleColors: {
            if (active) Muscle.rectusFemoris: const Color(0xFFFF0000),
          },
          highlightColor: const Color(0xFF0000FF),
        ),
      );
      bool isRed(int r, int g, int b) => r > g + 60 && r > b + 60;
      await tester.pumpWidget(build(true));
      await _settle(tester);
      final active = await _countPixels(tester, isRed);
      expect(active, greaterThan(500));

      await tester.pumpWidget(build(false));
      await tester.pump(const Duration(milliseconds: 50));
      expect(await _countPixels(tester, isRed), greaterThan(active * 0.9));

      await _settle(tester);
      expect(await _countPixels(tester, isRed), 0);
    });
  });
}
