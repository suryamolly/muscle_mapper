import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/anatomy_models.dart';
import '../models/anatomy_asset_provider.dart';
import '../parsing/anatomy_svg_parser.dart';

/// A drawing of the human body whose muscles can be highlighted and tapped.
///
/// ```dart
/// MuscleMapper(
///   gender: AnatomyGender.female,
///   view: AnatomyView.back,
///   assetProvider: const DefaultAnatomyProvider(),
///   activeMuscles: selected,
///   onMuscleTapped: (muscle) => setState(() => selected.add(muscle)),
/// )
/// ```
///
/// The widget does not keep a selection itself. It shows [activeMuscles],
/// [muscleIntensities] and [muscleColors], and reports taps, so rebuild it with
/// new values to change what is highlighted.
///
/// It fills the available space and keeps the proportions of the drawing. In a
/// scroll view it uses the aspect ratio of the SVG.
class MuscleMapper extends StatefulWidget {
  /// The gender of the anatomy model.
  final AnatomyGender gender;

  /// The viewing angle of the anatomy model.
  final AnatomyView view;

  /// The provider that supplies the SVG assets.
  final AnatomyAssetProvider assetProvider;

  /// The set of muscles that are currently highlighted.
  /// If a muscle is also in [muscleIntensities] or [muscleColors], those
  /// parameters take precedence for opacity and color respectively.
  final Set<Muscle> activeMuscles;

  /// A map defining explicit intensity values (0.0 to 1.0) for individual muscles.
  /// This value is used as the opacity of the highlight.
  final Map<Muscle, double>? muscleIntensities;

  /// A map of muscles to their specific highlight color.
  /// If provided, this overrides the default [highlightColor].
  ///
  /// Every muscle in this map is highlighted, even if it is not in
  /// [activeMuscles]. Only include the muscles you want to show.
  final Map<Muscle, Color>? muscleColors;

  /// Callback when a muscle is tapped.
  /// If null, muscles are not interactive for single taps.
  final void Function(Muscle)? onMuscleTapped;

  /// Callback when a muscle is double-tapped.
  /// If null, muscles are not interactive for double taps.
  ///
  /// When set, single taps are reported after a short delay, because Flutter
  /// has to wait and see whether a second tap follows.
  final void Function(Muscle)? onMuscleDoubleTapped;

  /// The color used to highlight active muscles.
  final Color highlightColor;

  /// The fill color of muscles that are not highlighted.
  /// If null, the original colors of the SVG are used.
  final Color? baseColor;

  /// The duration of the fade animation when a muscle is highlighted.
  final Duration animationDuration;

  /// The animation curve for the highlight fade transition.
  /// Defaults to [Curves.easeInOut].
  final Curve animationCurve;

  /// A custom widget to show while the anatomy SVG is loading.
  /// Defaults to a [CircularProgressIndicator] if null.
  final Widget? loadingWidget;

  /// Callback fired if the SVG fails to load or parse.
  /// Use this to log errors, and [errorBuilder] to show custom error UI.
  final void Function(Object error)? onError;

  /// Builds the widget shown if the SVG fails to load or parse.
  /// Call `retry` to load it again. Defaults to a short text message.
  final Widget Function(BuildContext context, Object error, VoidCallback retry)?
  errorBuilder;

  /// Returns the name that screen readers announce for a muscle.
  /// Defaults to the English enum name, such as "Upper Pectoralis".
  final String Function(Muscle muscle)? semanticLabelBuilder;

  /// If true, prints parsing and hit-test debug information to the console.
  /// Useful during development. Defaults to false.
  final bool verbose;

  /// Creates a muscle map. Only [assetProvider] is required.
  const MuscleMapper({
    super.key,
    this.gender = AnatomyGender.male,
    this.view = AnatomyView.front,
    required this.assetProvider,
    this.activeMuscles = const {},
    this.muscleIntensities,
    this.muscleColors,
    this.onMuscleTapped,
    this.onMuscleDoubleTapped,
    this.highlightColor = Colors.red,
    this.baseColor,
    this.animationDuration = const Duration(milliseconds: 300),
    this.animationCurve = Curves.easeInOut,
    this.loadingWidget,
    this.onError,
    this.errorBuilder,
    this.semanticLabelBuilder,
    this.verbose = false,
  });

  @override
  State<MuscleMapper> createState() => _MuscleMapperState();

  /// Parsed SVGs by provider, gender and view, oldest first.
  static final Map<_CacheKey, ParsedAnatomy> _cache = {};

  /// Limits memory use when providers without `==` are created repeatedly.
  static const int _maxCacheEntries = 24;

  static void _store(_CacheKey key, ParsedAnatomy anatomy) {
    _cache.remove(key);
    _cache[key] = anatomy;
    if (_cache.length > _maxCacheEntries) _cache.remove(_cache.keys.first);
  }

  /// Clears the global SVG parse cache.
  ///
  /// Call this if you use a custom [AnatomyAssetProvider] that fetches
  /// SVGs from a network and the remote content has changed. Widgets that are
  /// already on screen keep their current SVG until they load again.
  static void clearCache() => _cache.clear();
}

typedef _CacheKey = (AnatomyAssetProvider, AnatomyGender, AnatomyView);

class _MuscleMapperState extends State<MuscleMapper> {
  ParsedAnatomy? _anatomy;

  /// The SVG text [_anatomy] was parsed from, if this widget loaded it.
  String? _rawSvg;

  Object? _error;

  /// Identifies the latest load, so that results of older ones are ignored.
  int _loadId = 0;

  /// [ParsedAnatomy.recoloredBase] for the current anatomy and base color.
  String? _recoloredBase;

  @override
  void initState() {
    super.initState();
    _startLoading();
  }

  @override
  void didUpdateWidget(covariant MuscleMapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    final viewChanged =
        oldWidget.gender != widget.gender || oldWidget.view != widget.view;
    if (viewChanged || oldWidget.assetProvider != widget.assetProvider) {
      // If only the provider changed, keep showing the current model until the
      // new one is ready instead of flashing the loading widget.
      if (viewChanged) _setAnatomy(null, null);
      _startLoading();
    } else if (oldWidget.baseColor != widget.baseColor) {
      _recoloredBase = null;
    }
  }

  // ─────────────────────────── Asset Loading ───────────────────────────

  void _log(String message) {
    if (widget.verbose) debugPrint('MuscleMapper: $message');
  }

  void _setAnatomy(ParsedAnatomy? anatomy, String? rawSvg) {
    _anatomy = anatomy;
    _rawSvg = rawSvg;
    _recoloredBase = null;
  }

  /// Uses the cached anatomy if there is one, otherwise loads it.
  /// Must be called right before a build or inside [setState].
  void _startLoading() {
    final loadId = ++_loadId;
    final key = (widget.assetProvider, widget.gender, widget.view);
    _error = null;

    final cached = MuscleMapper._cache[key];
    if (cached != null) {
      _log('cache HIT for ${widget.gender.name}_${widget.view.name}');
      _setAnatomy(cached, null);
    } else {
      _load(key, loadId);
    }
  }

  Future<void> _load(_CacheKey key, int loadId) async {
    final (provider, gender, view) = key;
    try {
      // Future.sync also turns synchronous errors into asynchronous ones, so
      // onError is never called during a build.
      final rawSvg = await Future.sync(
        () => provider.getAnatomySvgRawString(gender, view),
      );

      final current = _anatomy;
      final unchanged =
          loadId == _loadId && current != null && rawSvg == _rawSvg;
      final anatomy = unchanged
          ? current
          : ParsedAnatomy.parse(rawSvg, log: _log);
      MuscleMapper._store(key, anatomy);
      if (!mounted || loadId != _loadId || unchanged) return;

      _log(
        'parsed ${anatomy.muscleSources.length} muscles for '
        '${gender.name}_${view.name}, viewBox=${anatomy.viewBox}',
      );
      setState(() => _setAnatomy(anatomy, rawSvg));
    } catch (e) {
      if (!mounted || loadId != _loadId) return;
      _log('error: $e');
      setState(() {
        _setAnatomy(null, null);
        _error = e;
      });
      widget.onError?.call(e);
    }
  }

  void _retry() {
    if (mounted) setState(_startLoading);
  }

  // ─────────────────────────── Layout & Hit Testing ───────────────────────────

  /// The size to draw at. Fills the available space, and uses the aspect ratio
  /// of the SVG for a dimension that is unlimited (e.g. in a scroll view).
  Size _resolveSize(BoxConstraints constraints, Rect viewBox) {
    var Size(:width, :height) = constraints.biggest;
    final aspect = viewBox.isEmpty ? 0.5 : viewBox.width / viewBox.height;
    if (width.isInfinite && height.isInfinite) {
      height = viewBox.isEmpty ? 400 : viewBox.height;
    }
    if (width.isInfinite) width = height * aspect;
    if (height.isInfinite) height = width / aspect;
    return constraints.constrain(Size(width, height));
  }

  /// Where the viewBox is drawn inside [size], matching [BoxFit.contain].
  static ({double scale, Offset offset}) _fit(Rect viewBox, Size size) {
    final scale = math.min(
      size.width / viewBox.width,
      size.height / viewBox.height,
    );
    return (
      scale: scale,
      offset:
          Offset(
            (size.width - viewBox.width * scale) / 2,
            (size.height - viewBox.height * scale) / 2,
          ) -
          viewBox.topLeft * scale,
    );
  }

  /// How far, in logical pixels, a tap may be from a muscle to still count.
  static const double _tapTolerance = 3;

  void _notify(void Function(Muscle)? callback, Offset position, Size size) {
    final anatomy = _anatomy;
    if (callback == null ||
        anatomy == null ||
        anatomy.viewBox.isEmpty ||
        size.isEmpty) {
      return;
    }
    final (:scale, :offset) = _fit(anatomy.viewBox, size);
    Muscle? muscleAt(Offset point) => anatomy.hitTest((point - offset) / scale);

    var match = muscleAt(position);
    // The tap may have landed on a thin line between muscles. Look around it.
    for (var i = 0; match == null && i < 8; i++) {
      match = muscleAt(
        position + Offset.fromDirection(i * math.pi / 4, _tapTolerance),
      );
    }
    if (match != null) callback(match);
  }

  // ─────────────────────────── Build ───────────────────────────

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null) {
      return widget.errorBuilder?.call(context, error, _retry) ??
          const Center(child: Text('Failed to load anatomy model.'));
    }
    final anatomy = _anatomy;
    if (anatomy == null) {
      return Center(
        child: widget.loadingWidget ?? const CircularProgressIndicator(),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = _resolveSize(constraints, anatomy.viewBox);

        return SizedBox.fromSize(
          size: size,
          child: GestureDetector(
            onTapUp: widget.onMuscleTapped != null
                ? (d) => _notify(widget.onMuscleTapped, d.localPosition, size)
                : null,
            onDoubleTapDown: widget.onMuscleDoubleTapped != null
                ? (d) => _notify(
                    widget.onMuscleDoubleTapped,
                    d.localPosition,
                    size,
                  )
                : null,
            behavior: HitTestBehavior.translucent,
            // Each muscle has its own semantics node instead.
            excludeFromSemantics: true,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Visual layers. All taps are handled by the GestureDetector.
                ExcludeSemantics(
                  child: IgnorePointer(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ..._buildBase(anatomy),
                        for (final muscle in anatomy.muscleSources.keys)
                          _buildHighlight(anatomy, muscle),
                      ],
                    ),
                  ),
                ),
                if (!anatomy.viewBox.isEmpty && !size.isEmpty)
                  ..._buildSemantics(anatomy, size),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _buildBase(ParsedAnatomy anatomy) {
    final buildSvg = widget.assetProvider.buildSvgWidget;
    final baseColor = widget.baseColor;
    if (baseColor == null) return [buildSvg(anatomy.baseSource)];
    if (anatomy.isAdvanced) {
      return [buildSvg(_recoloredBase ??= anatomy.recoloredBase(baseColor))];
    }
    final regions = anatomy.regionsSource;
    return [
      if (regions != null)
        ColorFiltered(
          colorFilter: ColorFilter.mode(baseColor, BlendMode.srcIn),
          child: buildSvg(regions),
        ),
      buildSvg(anatomy.baseSource),
    ];
  }

  double _opacityOf(Muscle muscle) {
    final intensity = widget.muscleIntensities?[muscle];
    if (intensity != null) return intensity.clamp(0.0, 1.0);
    final isActive =
        widget.activeMuscles.contains(muscle) ||
        (widget.muscleColors?.containsKey(muscle) ?? false);
    return isActive ? 1.0 : 0.0;
  }

  Widget _buildHighlight(ParsedAnatomy anatomy, Muscle muscle) {
    return _HighlightLayer(
      key: ValueKey(muscle),
      opacity: _opacityOf(muscle),
      color: widget.muscleColors?[muscle] ?? widget.highlightColor,
      duration: widget.animationDuration,
      curve: widget.animationCurve,
      buildSvg: () =>
          widget.assetProvider.buildSvgWidget(anatomy.muscleSources[muscle]!),
    );
  }

  /// Invisible nodes that let screen readers find and activate each muscle.
  Iterable<Widget> _buildSemantics(ParsedAnatomy anatomy, Size size) {
    final (:scale, :offset) = _fit(anatomy.viewBox, size);
    // Largest first, so that small muscles end up on top.
    final regions = anatomy.hitRegions.entries.toList()
      ..sort((a, b) => b.value.area.compareTo(a.value.area));
    final onTap = widget.onMuscleTapped;

    return regions.map((entry) {
      final muscle = entry.key;
      final bounds = entry.value.bounds;
      return Positioned.fromRect(
        key: ValueKey(muscle),
        rect: bounds.topLeft * scale + offset & bounds.size * scale,
        child: Semantics(
          container: true,
          label:
              widget.semanticLabelBuilder?.call(muscle) ??
              _defaultLabel(muscle),
          selected: _opacityOf(muscle) > 0,
          button: onTap != null,
          onTap: onTap == null ? null : () => onTap(muscle),
          child: const SizedBox.expand(),
        ),
      );
    });
  }

  /// "upperPectoralis" → "Upper Pectoralis".
  static String _defaultLabel(Muscle muscle) {
    final spaced = muscle.name.replaceAllMapped(
      RegExp('[A-Z]'),
      (match) => ' ${match[0]}',
    );
    return spaced[0].toUpperCase() + spaced.substring(1);
  }
}

/// The highlight of one muscle. Fades in and out, and only builds its SVG while
/// it is visible.
class _HighlightLayer extends StatefulWidget {
  const _HighlightLayer({
    super.key,
    required this.opacity,
    required this.color,
    required this.duration,
    required this.curve,
    required this.buildSvg,
  });

  final double opacity;
  final Color color;
  final Duration duration;
  final Curve curve;
  final Widget Function() buildSvg;

  @override
  State<_HighlightLayer> createState() => _HighlightLayerState();
}

class _HighlightLayerState extends State<_HighlightLayer> {
  late bool _visible = widget.opacity > 0;

  /// The color while active. Kept during the fade-out, when the parent may
  /// already have dropped the muscle's own color.
  late Color _color = widget.color;

  @override
  void didUpdateWidget(_HighlightLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.opacity > 0) {
      _visible = true;
      _color = widget.color;
    }
  }

  void _onFadeEnd() {
    if (widget.opacity > 0) return;
    // With a zero duration this is called during a build, so wait for its end.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.opacity == 0) setState(() => _visible = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: widget.opacity,
      duration: widget.duration,
      curve: widget.curve,
      onEnd: _onFadeEnd,
      child: _visible
          ? ColorFiltered(
              colorFilter: ColorFilter.mode(_color, BlendMode.srcIn),
              child: widget.buildSvg(),
            )
          : const SizedBox.expand(),
    );
  }
}
