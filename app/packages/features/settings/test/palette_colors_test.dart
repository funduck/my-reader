import 'package:core/domain_lookup.dart';
import 'package:features_settings/features_settings.dart';
import 'package:features_settings/src/texture_layer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('relativeLuminance: black is 0, white is 1, alpha is ignored', () {
    expect(relativeLuminance(0xFF000000), 0);
    expect(relativeLuminance(0xFFFFFFFF), closeTo(1, 1e-9));
    expect(relativeLuminance(0x00FFFFFF), closeTo(1, 1e-9));
  });

  test('formatHexColor: six upper-case digits without alpha', () {
    expect(formatHexColor(0xFF00AB0F), '00AB0F');
    expect(formatHexColor(0x80FFFFFF), 'FFFFFF');
  });

  test('parseHexColor trims and round-trips with formatHexColor', () {
    expect(parseHexColor(' #abcdef '), 0xFFABCDEF);
    expect(parseHexColor(formatHexColor(0xFF123456)), 0xFF123456);
    expect(parseHexColor('GGGGGG'), isNull);
  });

  test('every preset pair is readable', () {
    for (final (text, bg) in [...dayPresets, ...nightPresets]) {
      expect(contrastRatio(text, bg), greaterThanOrEqualTo(minContrast));
    }
  });

  test('describeTexture names the texture for the log', () {
    expect(describeTexture(const NoTexture()), 'none');
    expect(describeTexture(const BuiltInTexture('paper')), 'paper');
    expect(describeTexture(const FileTexture('/x/y.png')), 'own image');
  });
}
