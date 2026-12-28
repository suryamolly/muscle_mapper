# Muscle Mapper

[![pub version](https://img.shields.io/pub/v/muscle_mapper.svg)](https://pub.dev/packages/muscle_mapper)
[![pub points](https://img.shields.io/pub/points/muscle_mapper)](https://pub.dev/packages/muscle_mapper/score)
[![likes](https://img.shields.io/pub/likes/muscle_mapper)](https://pub.dev/packages/muscle_mapper)
[![CI](https://github.com/suryamolly/muscle_mapper/actions/workflows/ci.yaml/badge.svg)](https://github.com/suryamolly/muscle_mapper/actions/workflows/ci.yaml)

An interactive muscle map of the human body for Flutter. Tap muscles to select them, or color them to show a workout heatmap. Male and female models, front and back, are included.

**[Try the live demo](https://suryamouly.in/muscle_mapper/)** in your browser.

<img src="doc/demo.gif" width="280" alt="Tapping muscles on male and female models, then showing a workout heatmap" />

## Features

- **Ready to use:** male and female models, front and back, in two styles. No artwork needed.
- **35 muscles in three levels:** work with single muscles, muscle groups such as the biceps, or whole regions such as the arms.
- **Heatmaps:** set a color and an intensity for each muscle.
- **Precise taps:** taps are matched against the real shape of each muscle, not a box around it.
- **Accessible:** screen readers can find, read and activate each muscle, and you can translate the names.
- **Your own artwork:** load custom SVGs from assets, the network or anywhere else.
- **All platforms:** Android, iOS, web, macOS, Windows and Linux.

## Quick start

```bash
flutter pub add muscle_mapper
```

```dart
import 'package:flutter/widgets.dart';
import 'package:muscle_mapper/muscle_mapper.dart';

class MusclePicker extends StatefulWidget {
  const MusclePicker({super.key});

  @override
  State<MusclePicker> createState() => _MusclePickerState();
}

class _MusclePickerState extends State<MusclePicker> {
  final Set<Muscle> _selected = {};

  @override
  Widget build(BuildContext context) {
    return MuscleMapper(
      gender: AnatomyGender.female,
      view: AnatomyView.front,
      assetProvider: const DefaultAnatomyProvider(),
      activeMuscles: _selected,
      onMuscleTapped: (muscle) => setState(() {
        if (!_selected.remove(muscle)) _selected.add(muscle);
      }),
    );
  }
}
```

The widget does not store a selection. It shows what you pass in and reports taps, so you can also change the selection from your own code.

> **Credit required:** the bundled artwork is based on the work of Ryan Graves (CC BY 4.0). If your app shows it, in either style, add a line such as "Anatomy artwork by Ryan Graves, CC BY 4.0, modified". See [CREDITS.md](CREDITS.md).

## Show a workout heatmap

```dart
MuscleMapper(
  assetProvider: const DefaultAnatomyProvider(),
  muscleIntensities: {
    Muscle.lats: MuscleIntensity.high.value, // 1.0
    Muscle.longHeadBicep: MuscleIntensity.medium.value, // 0.66
    Muscle.wristFlexors: 0.2, // any value from 0.0 to 1.0
  },
  muscleColors: {
    Muscle.lats: MajorMuscleGroup.back.defaultColor,
    Muscle.longHeadBicep: MajorMuscleGroup.arms.defaultColor,
    Muscle.wristFlexors: MajorMuscleGroup.arms.defaultColor,
  },
)
```

Every muscle in `muscleColors` or `muscleIntensities` is highlighted, even if it is not in `activeMuscles`. Muscles without their own color use `highlightColor`.

## Select groups and regions

| Level | Count | Examples |
|---|---|---|
| `Muscle` | 35 | `upperPectoralis`, `longHeadBicep`, `soleus` |
| `MuscleGroup` | 20 | `chest`, `biceps`, `calves` |
| `MajorMuscleGroup` | 7 | `arms`, `legs`, `core`, `chest`, `back`, `shoulders`, `headAndNeck` |

```dart
// Highlight the chest and the arms.
final muscles = {
  ...MuscleGroup.chest.subMuscles,
  ...MajorMuscleGroup.arms.subMuscles,
};

// Go from a tapped muscle to its group and region.
final group = Muscle.longHeadBicep.group; // MuscleGroup.biceps
final region = group.majorGroup; // MajorMuscleGroup.arms
```

To select a whole region with one tap, add `muscle.group.majorGroup.subMuscles` in `onMuscleTapped`.

## Choose a style

| Minimal (default) | Advanced |
|---|---|
| <img src="doc/screenshots/male_front_highlight.png" width="220" alt="Minimal style with highlighted muscle groups" /> | <img src="doc/screenshots/heatmap.png" width="220" alt="Advanced style with a workout heatmap" /> |
| A clean outline drawing | A detailed anatomical drawing |

```dart
const DefaultAnatomyProvider(style: AnatomyStyle.advanced)
```

Both are illustrations and have not been medically reviewed.

## All options

| Parameter | Type | Required | Description |
|---|---|---|---|
| `gender` | `AnatomyGender` | ❌ | The gender of the anatomy model (`male` or `female`). Defaults to `male`. |
| `view` | `AnatomyView` | ❌ | The view direction (`front` or `back`). Defaults to `front`. |
| `assetProvider` | `AnatomyAssetProvider` | ✅ | The provider that loads and renders the SVG files. Use `DefaultAnatomyProvider(style: AnatomyStyle.minimal)` or `AnatomyStyle.advanced`. |
| `activeMuscles` | `Set<Muscle>` | ❌ | The set of muscles that are currently highlighted. Defaults to none. |
| `muscleIntensities` | `Map<Muscle, double>?` | ❌ | Per-muscle opacity (0.0–1.0) for heatmap rendering. Use `MuscleIntensity.high.value` etc. for convenience. |
| `muscleColors` | `Map<Muscle, Color>?` | ❌ | Per-muscle highlight color, overrides the global `highlightColor`. **Every muscle in this map is highlighted**, even if it is not in `activeMuscles`, so only include the ones you want to show. Use `MajorMuscleGroup.defaultColor` for harmonious palettes. |
| `onMuscleTapped` | `void Function(Muscle)?` | ❌ | Callback fired when the user taps a muscle region. |
| `onMuscleDoubleTapped` | `void Function(Muscle)?` | ❌ | Callback fired when the user double-taps a muscle region. When set, single taps are reported after a short delay, because Flutter waits for a possible second tap. |
| `highlightColor` | `Color` | ❌ | The color used to tint highlighted muscles. Defaults to red. |
| `baseColor` | `Color?` | ❌ | The fill color of muscles that are not highlighted. Defaults to the original colors of the SVG. |
| `animationDuration` | `Duration` | ❌ | Duration of the highlight fade animation. Defaults to `300ms`. |
| `animationCurve` | `Curve` | ❌ | Curve of the highlight fade animation. Defaults to `Curves.easeInOut`. |
| `loadingWidget` | `Widget?` | ❌ | Custom widget shown while the SVG is loading. Defaults to `CircularProgressIndicator`. |
| `onError` | `void Function(Object)?` | ❌ | Callback fired if the SVG fails to load or parse. |
| `errorBuilder` | `Widget Function(BuildContext, Object, VoidCallback)?` | ❌ | Builds the widget shown after an error. Call the third argument to try again. |
| `semanticLabelBuilder` | `String Function(Muscle)?` | ❌ | The name screen readers announce for a muscle. Use it to translate the names. Defaults to English. |
| `verbose` | `bool` | ❌ | When `true`, prints parsing and hit-test logs to the console. Defaults to `false`. |

`MuscleMapper.clearCache()` removes all parsed SVGs from memory. Use it if your provider loads SVGs from a server and they have changed.

See the [API reference](https://pub.dev/documentation/muscle_mapper/latest/) for details.

## Use your own artwork

Implement `AnatomyAssetProvider` to load SVGs from anywhere:

```dart
class MyNetworkProvider implements AnatomyAssetProvider {
  const MyNetworkProvider();

  @override
  Future<String> getAnatomySvgRawString(
    AnatomyGender gender,
    AnatomyView view,
  ) async {
    final url = 'https://example.com/${gender.name}_${view.name}.svg';
    final response = await http.get(Uri.parse(url));
    if (response.statusCode != 200) {
      throw Exception('Could not load $url (${response.statusCode})');
    }
    return response.body;
  }

  @override
  Widget buildSvgWidget(String svgString, {BoxFit fit = BoxFit.contain}) {
    return SvgPicture.string(svgString, fit: fit);
  }
}
```

Create the provider with `const`, keep it in a field, or override `==` and `hashCode`. Otherwise every rebuild loads the SVG again.

If loading can fail, let people try again:

```dart
MuscleMapper(
  assetProvider: const MyNetworkProvider(),
  errorBuilder: (context, error, retry) => Center(
    child: GestureDetector(onTap: retry, child: const Text('Try again')),
  ),
)
```

### SVG format

Put each muscle in a group with one of the IDs below. You only need the muscles that your drawing shows.

```xml
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 1200">
  <g id="upper-pectoralis"><path d="M..." fill="currentColor" /></g>
  <g id="body"><!-- outlines and everything else --></g>
</svg>
```

Taps work on `<path>`, `<rect>`, `<circle>`, `<ellipse>`, `<polygon>` and `<polyline>`, including `transform` attributes. `<use>` is not supported.

<details>
<summary>All muscle IDs</summary>

**Base layer (required in all SVGs):**
```xml
<g id="body"> ... </g>
```

**Front-view muscles:**

| Muscle | Group IDs |
|---|---|
| Chest | `upper-pectoralis`, `mid-lower-pectoralis` |
| Abs | `upper-abdominals`, `lower-abdominals` |
| Biceps | `long-head-bicep`, `short-head-bicep` |
| Forearms | `wrist-flexors`, `wrist-extensors` |
| Front Deltoids | `anterior-deltoid`, `lateral-deltoid` |
| Obliques | `obliques` |
| Quads | `outer-quadricep`, `rectus-femoris`, `inner-quadricep` |
| Tibialis | `tibialis` |
| Groin | `groin` |

**Back-view muscles:**

| Muscle | Group IDs |
|---|---|
| Lats | `lats` |
| Lower Back | `lowerback` |
| Glutes | `gluteus-maximus`, `gluteus-medius` |
| Hamstrings | `lateral-hamstrings`, `medial-hamstrings` |
| Triceps | `long-head-triceps`, `lateral-head-triceps`, `medial-head-triceps` |
| Rear Deltoids | `posterior-deltoid` |
| Upper Back | `traps-middle`, `lower-trapezius` |

**Shared (front & back):**

| Muscle | Group IDs |
|---|---|
| Traps | `upper-trapezius` |
| Calves | `gastrocnemius`, `soleus` (back only in the bundled SVGs) |
| Inner Thigh | `inner-thigh` |
| Hands | `hands` |
| Feet | `feet` |
| Neck | `neck` |

</details>

## Good to know

- Left and right muscles are highlighted together. They cannot be selected separately yet.
- There is no hover callback yet for desktop and web.

Missing something, or found a bug? [Open an issue](https://github.com/suryamolly/muscle_mapper/issues).

## License

The code is available under the [MIT License](LICENSE). The bundled artwork is available under [CC BY 4.0](CREDITS.md).
