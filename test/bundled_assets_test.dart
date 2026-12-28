import 'package:flutter_test/flutter_test.dart';
import 'package:muscle_mapper/muscle_mapper.dart';
import 'package:muscle_mapper/src/parsing/anatomy_svg_parser.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (style, gender) in const [
    (AnatomyStyle.minimal, AnatomyGender.male),
    (AnatomyStyle.minimal, AnatomyGender.female),
    (AnatomyStyle.advanced, AnatomyGender.male),
    (AnatomyStyle.advanced, AnatomyGender.female),
  ]) {
    for (final view in AnatomyView.values) {
      test(
        'every muscle is tappable: ${style.name} ${gender.name} ${view.name}',
        () async {
          final skipped = <String>[];
          final anatomy = ParsedAnatomy.parse(
            await DefaultAnatomyProvider(
              style: style,
            ).getAnatomySvgRawString(gender, view),
            log: skipped.add,
          );
          expect(skipped, isEmpty);
          expect(anatomy.muscleSources.length, greaterThan(20));

          final box = anatomy.viewBox;
          final hit = <Muscle>{};
          for (var y = box.top; y < box.bottom; y += 4) {
            for (var x = box.left; x < box.right; x += 4) {
              final muscle = anatomy.hitTest(Offset(x, y));
              if (muscle != null) hit.add(muscle);
            }
          }

          expect(anatomy.muscleSources.keys.toSet().difference(hit), isEmpty);
        },
      );
    }
  }

  for (final view in AnatomyView.values) {
    for (final style in AnatomyStyle.values) {
      test(
        '${style.name} male and female have the same muscles: ${view.name}',
        () async {
          final provider = DefaultAnatomyProvider(style: style);
          final [male, female] = [
            for (final gender in AnatomyGender.values)
              ParsedAnatomy.parse(
                await provider.getAnatomySvgRawString(gender, view),
              ),
          ];
          expect(female.muscleSources.keys, male.muscleSources.keys);
          expect(female.baseSource, isNot(male.baseSource));
        },
      );
    }
  }

  test('every muscle is in at least one view of each style', () async {
    for (final style in AnatomyStyle.values) {
      final found = <Muscle>{
        for (final view in AnatomyView.values)
          ...ParsedAnatomy.parse(
            await DefaultAnatomyProvider(
              style: style,
            ).getAnatomySvgRawString(AnatomyGender.male, view),
          ).muscleSources.keys,
      };
      expect(found, Muscle.values.toSet());
    }
  });
}
