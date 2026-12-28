/// An interactive muscle map of the human body.
///
/// Start with [MuscleMapper], the widget, and [DefaultAnatomyProvider], which
/// loads the bundled male and female models:
///
/// ```dart
/// MuscleMapper(
///   assetProvider: const DefaultAnatomyProvider(),
///   activeMuscles: const {Muscle.lats},
///   onMuscleTapped: (muscle) => print(muscle.name),
/// )
/// ```
///
/// Muscles come in three levels: [Muscle], [MuscleGroup] and
/// [MajorMuscleGroup]. To use your own artwork, implement
/// [AnatomyAssetProvider].
library;

export 'src/models/anatomy_asset_provider.dart';
export 'src/models/anatomy_models.dart';
export 'src/providers/default_anatomy_provider.dart';
export 'src/widgets/muscle_mapper_widget.dart';
