import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../models/anatomy_models.dart';
import '../models/anatomy_asset_provider.dart';

/// A default implementation of [AnatomyAssetProvider] that uses bundled SVG assets.
class DefaultAnatomyProvider implements AnatomyAssetProvider {
  final AnatomyStyle style;

  const DefaultAnatomyProvider({
    this.style = AnatomyStyle.minimal,
  });

  @override
  Future<String> getAnatomySvgRawString(
      AnatomyGender gender, AnatomyView view) async {
    // The bundled files are named male_front_muscle_anatomy.svg and
    // female_front_muscles_anatomy.svg.
    final noun = gender == AnatomyGender.female ? 'muscles' : 'muscle';
    final fileName = '${gender.name}_${view.name}_${noun}_anatomy.svg';

    final path = 'lib/src/assets/${style.name}/$fileName';

    return await rootBundle.loadString('packages/muscle_mapper/$path');
  }

  @override
  Widget buildSvgWidget(String svgString, {BoxFit fit = BoxFit.contain}) {
    return SvgPicture.string(
      svgString,
      fit: fit,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DefaultAnatomyProvider && other.style == style;
  }

  @override
  int get hashCode => style.hashCode;
}
