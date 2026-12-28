import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';
import 'package:xml/xml.dart';

import '../models/anatomy_models.dart';

/// The tappable area of one muscle, in SVG viewBox coordinates.
class MuscleHitRegion {
  /// Creates a region from the [Path]s of one muscle. There must be at least one.
  MuscleHitRegion(this._shapes)
    : bounds = _shapes
          .map((shape) => shape.getBounds())
          .reduce((a, b) => a.expandToInclude(b));

  final List<Path> _shapes;

  /// The bounding box around every shape of the muscle (left and right side).
  final Rect bounds;

  /// The area of [bounds], used to pick between overlapping muscles.
  double get area => bounds.width * bounds.height;

  /// Whether [point] is inside one of the shapes.
  bool contains(Offset point) =>
      bounds.contains(point) && _shapes.any((shape) => shape.contains(point));
}

/// Everything the widget needs from one anatomy SVG.
class ParsedAnatomy {
  ParsedAnatomy._({
    required this.baseSource,
    required this.regionsSource,
    required this.muscleSources,
    required this.hitRegions,
    required this.viewBox,
    required this.isAdvanced,
  });

  /// Fill used by the bundled advanced SVGs for every muscle.
  static const String _advancedMuscleFill = '#BDBDBD';

  /// SVG of the non-highlighted body.
  final String baseSource;

  /// SVG of all muscle shapes together, or null if there are none.
  final String? regionsSource;

  /// One standalone SVG per muscle.
  final Map<Muscle, String> muscleSources;

  /// The tappable area of each muscle.
  final Map<Muscle, MuscleHitRegion> hitRegions;

  /// Empty when the SVG declares neither a viewBox nor a size.
  final Rect viewBox;

  /// Whether the base layer already paints solid muscles.
  final bool isAdvanced;

  /// Finds the muscle at [point] (viewBox coordinates).
  ///
  /// When muscles overlap, the one with the smallest bounding box wins. For
  /// identical shapes the first in [Muscle.values] order wins.
  Muscle? hitTest(Offset point) {
    Muscle? best;
    var bestArea = double.infinity;
    for (final MapEntry(key: muscle, value: region) in hitRegions.entries) {
      if (region.area < bestArea && region.contains(point)) {
        best = muscle;
        bestArea = region.area;
      }
    }
    return best;
  }

  /// Returns [baseSource] with solid muscles repainted in [color].
  String recoloredBase(Color color) {
    final argb = color.toARGB32();
    final rgb = (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
    final opacity = ((argb >> 24) / 255).toStringAsFixed(3);
    return baseSource.replaceAll(
      RegExp('fill="$_advancedMuscleFill\\s*"'),
      'fill="#$rgb" fill-opacity="$opacity"',
    );
  }

  /// Parses [rawSvg]. Throws if it is not well-formed XML.
  ///
  /// [log] receives a message for every shape that has to be skipped.
  static ParsedAnatomy parse(String rawSvg, {void Function(String)? log}) {
    final root = XmlDocument.parse(rawSvg).rootElement;

    final byId = <String, XmlElement>{};
    final byRegion = <String, List<XmlElement>>{};
    for (final el in [root, ...root.descendants.whereType<XmlElement>()]) {
      final id = el.getAttribute('id');
      if (id != null) byId.putIfAbsent(id, () => el);
      final region = el.getAttribute('data-muscle-region');
      if (region != null) byRegion.putIfAbsent(region, () => []).add(el);
    }

    final isAdvanced = byId.containsKey('underlayer');
    final String baseSource;
    if (isAdvanced) {
      // The advanced SVGs (by Ryan Graves) use adjacent solid paths with no
      // strokes. Add one so the boundaries between muscles are visible.
      for (final el in root.descendants.whereType<XmlElement>().where(
        (el) =>
            el.name.local == 'path' &&
            el.getAttribute('fill')?.trim() == _advancedMuscleFill,
      )) {
        el.setAttribute('stroke', '#E0E0E0');
        el.setAttribute('stroke-width', '2');
        el.setAttribute('stroke-linejoin', 'round');
      }
      baseSource = root.toXmlString();
    } else {
      final baseElements = [
        for (final id in const ['body', 'non_muscle'])
          if (byId[id] case final el?) el,
        // Paths without an ID are part of the silhouette too.
        ...root.childElements.where(
          (el) => el.getAttribute('id') == null && el.name.local != 'defs',
        ),
      ];
      baseSource = baseElements.isEmpty
          ? rawSvg
          : _buildSvg(root, baseElements);
    }

    final muscleSources = <Muscle, String>{};
    final hitRegions = <Muscle, MuscleHitRegion>{};
    final allElements = <XmlElement>{};
    for (final muscle in Muscle.values) {
      final matches = <XmlElement>{
        for (final id in muscle.svgIds)
          if (byId[id] case final el?) el else ...?byRegion[id],
      };
      // Drop elements already covered by a matching parent group.
      final elements = matches
          .where((el) => !el.ancestorElements.any(matches.contains))
          .toList();
      if (elements.isEmpty) continue;

      allElements.addAll(elements);
      muscleSources[muscle] = _buildSvg(root, elements);
      final shapes = <Path>[];
      for (final el in elements) {
        _collectShapes(el, _ancestorTransform(el), shapes, log);
      }
      if (shapes.isNotEmpty) hitRegions[muscle] = MuscleHitRegion(shapes);
    }

    return ParsedAnatomy._(
      baseSource: baseSource,
      regionsSource: allElements.isEmpty
          ? null
          : _buildSvg(root, allElements.toList()),
      muscleSources: Map.unmodifiable(muscleSources),
      hitRegions: Map.unmodifiable(hitRegions),
      viewBox: _parseViewBox(root),
      isAdvanced: isAdvanced,
    );
  }

  static Rect _parseViewBox(XmlElement root) {
    final box = _numbers(root.getAttribute('viewBox'));
    if (box.length == 4 && box[2] > 0 && box[3] > 0) {
      return Rect.fromLTWH(box[0], box[1], box[2], box[3]);
    }
    final width = _length(root, 'width');
    final height = _length(root, 'height');
    return width > 0 && height > 0
        ? Rect.fromLTWH(0, 0, width, height)
        : Rect.zero;
  }

  /// Builds a standalone SVG from [elements], keeping the root attributes,
  /// `<defs>`, and the attributes (transform, fill...) of parent groups.
  static String _buildSvg(XmlElement root, List<XmlElement> elements) {
    return XmlElement(root.name, root.attributes.map((a) => a.copy()), [
      for (final defs in root.childElements.where(
        (el) => el.name.local == 'defs',
      ))
        defs.copy(),
      for (final el in elements) _copyWithAncestors(root, el),
    ]).toXmlString();
  }

  static XmlElement _copyWithAncestors(XmlElement root, XmlElement el) {
    var result = el.copy();
    for (final parent in el.ancestorElements) {
      if (parent == root) break;
      final attributes = parent.attributes
          .where((a) => a.name.local != 'id')
          .toList();
      if (attributes.isEmpty) continue;
      result = XmlElement(parent.name, attributes.map((a) => a.copy()), [
        result,
      ]);
    }
    return result;
  }

  // ─────────────────────────── Shapes ───────────────────────────

  static const _notRendered = {'defs', 'clipPath', 'mask', 'symbol'};

  static void _collectShapes(
    XmlElement el,
    Matrix4 parentTransform,
    List<Path> out,
    void Function(String)? log,
  ) {
    if (_notRendered.contains(el.name.local)) return;
    final transform = parentTransform.multiplied(
      _parseTransform(el.getAttribute('transform')),
    );
    try {
      final path = _shapeToPath(el);
      if (path != null) {
        if (_inherited(el, 'fill-rule') == 'evenodd') {
          path.fillType = PathFillType.evenOdd;
        }
        out.add(path.transform(transform.storage));
      }
    } catch (e) {
      log?.call('skipped an unsupported <${el.name.local}>: $e');
    }
    for (final child in el.childElements) {
      _collectShapes(child, transform, out, log);
    }
  }

  static Path? _shapeToPath(XmlElement el) {
    double n(String name) => _length(el, name);
    switch (el.name.local) {
      case 'path':
        final d = el.getAttribute('d')?.trim() ?? '';
        return d.isEmpty ? null : parseSvgPathData(d);
      case 'rect':
        if (n('width') <= 0 || n('height') <= 0) return null;
        final rx = n(el.getAttribute('rx') == null ? 'ry' : 'rx');
        final ry = n(el.getAttribute('ry') == null ? 'rx' : 'ry');
        return Path()..addRRect(
          RRect.fromRectXY(
            Rect.fromLTWH(n('x'), n('y'), n('width'), n('height')),
            rx,
            ry,
          ),
        );
      case 'circle':
        if (n('r') <= 0) return null;
        return Path()..addOval(
          Rect.fromCircle(center: Offset(n('cx'), n('cy')), radius: n('r')),
        );
      case 'ellipse':
        if (n('rx') <= 0 || n('ry') <= 0) return null;
        return Path()..addOval(
          Rect.fromCenter(
            center: Offset(n('cx'), n('cy')),
            width: n('rx') * 2,
            height: n('ry') * 2,
          ),
        );
      case 'polygon':
      case 'polyline':
        final v = _numbers(el.getAttribute('points'));
        if (v.length < 6) return null;
        return Path()..addPolygon([
          for (var i = 0; i + 1 < v.length; i += 2) Offset(v[i], v[i + 1]),
        ], true);
    }
    return null;
  }

  static String? _inherited(XmlElement el, String attribute) {
    for (final node in [el, ...el.ancestorElements]) {
      final value = node.getAttribute(attribute);
      if (value != null) return value.trim();
    }
    return null;
  }

  static Matrix4 _ancestorTransform(XmlElement el) {
    var result = Matrix4.identity();
    for (final parent in el.ancestorElements) {
      result = _parseTransform(parent.getAttribute('transform'))
          .multiplied(result);
    }
    return result;
  }

  static final _transformPattern = RegExp(r'(\w+)\s*\(([^)]*)\)');

  static Matrix4 _parseTransform(String? value) {
    final result = Matrix4.identity();
    if (value == null) return result;
    for (final match in _transformPattern.allMatches(value)) {
      final a = _numbers(match[2]);
      if (a.isEmpty) continue;
      double arg(int i, [double fallback = 0]) =>
          i < a.length ? a[i] : fallback;
      double radians(double degrees) => degrees * math.pi / 180;

      switch (match[1]) {
        case 'translate':
          result.multiply(_affine(1, 0, 0, 1, arg(0), arg(1)));
        case 'scale':
          result.multiply(_affine(arg(0), 0, 0, arg(1, arg(0)), 0, 0));
        case 'rotate':
          final cos = math.cos(radians(arg(0)));
          final sin = math.sin(radians(arg(0)));
          result
            ..multiply(_affine(1, 0, 0, 1, arg(1), arg(2)))
            ..multiply(_affine(cos, sin, -sin, cos, 0, 0))
            ..multiply(_affine(1, 0, 0, 1, -arg(1), -arg(2)));
        case 'skewX':
          result.multiply(_affine(1, 0, math.tan(radians(arg(0))), 1, 0, 0));
        case 'skewY':
          result.multiply(_affine(1, math.tan(radians(arg(0))), 0, 1, 0, 0));
        case 'matrix' when a.length == 6:
          result.multiply(_affine(a[0], a[1], a[2], a[3], a[4], a[5]));
      }
    }
    return result;
  }

  /// SVG's `matrix(a b c d e f)` as a [Matrix4].
  static Matrix4 _affine(
    double a,
    double b,
    double c,
    double d,
    double e,
    double f,
  ) => Matrix4(a, b, 0, 0, c, d, 0, 0, 0, 0, 1, 0, e, f, 0, 1);

  static final _numberPattern = RegExp(
    r'[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?',
  );

  static List<double> _numbers(String? value) => [
    for (final match in _numberPattern.allMatches(value ?? ''))
      double.parse(match[0]!),
  ];

  /// Reads a length in user units. Percentages are not supported.
  static double _length(XmlElement el, String name) {
    final value = el.getAttribute(name)?.trim() ?? '';
    if (value.endsWith('%')) return 0;
    return _numbers(value).firstOrNull ?? 0;
  }
}
