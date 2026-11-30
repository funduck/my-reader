import 'package:features_common/features_common.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('resolveNumberInput', () {
    int resolve(String text) =>
        resolveNumberInput(text, current: 7, min: 1, max: 500);

    for (final (text, expected, why) in [
      ('42', 42, 'a number in range'),
      (' 42 ', 42, 'spaces around'),
      ('1', 1, 'the lower bound'),
      ('500', 500, 'the upper bound'),
      ('0', 1, 'below range goes to min'),
      ('9999', 500, 'above range goes to max'),
      ('', 7, 'empty gives the old value'),
      ('1a2', 7, 'not a number gives the old value'),
    ]) {
      test(why, () => expect(resolve(text), expected));
    }
  });

  group('stepNumberInput', () {
    int step(String text, int delta) =>
        stepNumberInput(text, delta, current: 3, min: 1, max: 5);

    for (final (text, delta, expected, why) in [
      ('3', 1, 4, 'plus'),
      ('3', -1, 2, 'minus'),
      ('5', 1, 5, 'plus at max stays'),
      ('1', -1, 1, 'minus at min stays'),
      ('4', 1, 5, 'a typed number is the base'),
      ('', 1, 4, 'empty field steps from the old value'),
      ('99', -1, 4, 'out of range is clamped before the step'),
    ]) {
      test(why, () => expect(step(text, delta), expected));
    }
  });
}
