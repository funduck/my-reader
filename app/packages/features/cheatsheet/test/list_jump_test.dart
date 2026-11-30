import 'package:features_cheatsheet/src/list_jump.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('jumpTargetFor', () {
    test('a list that fits the screen has no button', () {
      expect(jumpTargetFor(pixels: 0, maxScrollExtent: 0), isNull);
    });

    test('at the top the button leads to the end', () {
      expect(jumpTargetFor(pixels: 0, maxScrollExtent: 900), JumpTarget.end);
    });

    test('anywhere else, including the end, it leads to the start', () {
      expect(
        jumpTargetFor(pixels: 120, maxScrollExtent: 900),
        JumpTarget.start,
      );
      expect(
        jumpTargetFor(pixels: 900, maxScrollExtent: 900),
        JumpTarget.start,
      );
    });

    test('a hair of overscroll at the top still counts as the top', () {
      expect(jumpTargetFor(pixels: -20, maxScrollExtent: 900), JumpTarget.end);
      expect(jumpTargetFor(pixels: 0.3, maxScrollExtent: 900), JumpTarget.end);
    });
  });
}
