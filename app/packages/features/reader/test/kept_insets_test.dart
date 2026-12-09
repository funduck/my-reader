import 'package:features_reader/src/reader_text_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const portrait = Size(400, 800);
  const landscape = Size(800, 400);
  KeptInsets seen(double top, double bottom, [Size size = portrait]) =>
      (insets: EdgeInsets.fromLTRB(0, top, 0, bottom), size: size);

  test('the first insets are taken as they are', () {
    expect(keptInsets(null, seen(24, 48)), seen(24, 48));
  });

  test('the bars still shown after the menu hid do not grow the insets', () {
    // Hidden menu: only the cutout; the bars come and go with the menu.
    final hidden = seen(30, 0);
    expect(keptInsets(hidden, seen(40, 48)), hidden);
  });

  test('the bars going away shrink the insets', () {
    expect(keptInsets(seen(40, 48), seen(30, 0)), seen(30, 0));
  });

  test('a turn of the phone takes the new insets', () {
    expect(
      keptInsets(seen(30, 0), seen(0, 24, landscape)),
      seen(0, 24, landscape),
    );
  });
}
