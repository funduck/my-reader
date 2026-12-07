import 'dart:convert';

import 'package:core/domain_lookup.dart';
import 'package:test/test.dart';

ContextGloss _gloss({String? note, int? senseIndex}) => ContextGloss(
  translation: 'берег',
  provider: const ProviderId('service.ollama'),
  mode: LookupMode.enRu,
  at: DateTime.utc(2026, 3, 4, 5, 6, 7, 8, 9),
  note: note,
  senseIndex: senseIndex,
);

void main() {
  group('ContextGloss', () {
    test('JSON round-trips through a string', () {
      final gloss = _gloss(note: 'берег реки', senseIndex: 1);
      final json =
          jsonDecode(jsonEncode(gloss.toJson())) as Map<String, Object?>;

      expect(ContextGloss.fromJson(json), gloss);
    });

    test('JSON round-trips without a note and a sense', () {
      final gloss = _gloss();
      final json = gloss.toJson();

      expect(json.containsKey('note'), isFalse);
      expect(json.containsKey('senseIndex'), isFalse);
      expect(ContextGloss.fromJson(json), gloss);
      expect(ContextGloss.fromJson(json).senseIndex, isNull);
    });

    test('mode survives in en-en', () {
      final gloss = ContextGloss(
        translation: 'land beside a river',
        provider: const ProviderId('p'),
        mode: LookupMode.enEn,
        at: DateTime.utc(2026),
      );

      expect(ContextGloss.fromJson(gloss.toJson()).mode, LookupMode.enEn);
    });

    test('equality and hashCode cover all fields', () {
      final base = _gloss(note: 'n', senseIndex: 0);

      expect(base, _gloss(note: 'n', senseIndex: 0));
      expect(base.hashCode, _gloss(note: 'n', senseIndex: 0).hashCode);
      expect(base, isNot(_gloss(note: 'other', senseIndex: 0)));
      expect(base, isNot(_gloss(note: 'n', senseIndex: 1)));
      expect(base, isNot(_gloss(note: 'n')));
      expect(
        base,
        isNot(
          ContextGloss(
            translation: 'x',
            provider: base.provider,
            mode: base.mode,
            at: base.at,
            note: 'n',
            senseIndex: 0,
          ),
        ),
      );
      expect(base, isNot(base.copyWith(at: DateTime.utc(2030))));
      expect(
        base,
        isNot(
          ContextGloss(
            translation: base.translation,
            provider: const ProviderId('other'),
            mode: base.mode,
            at: base.at,
            note: 'n',
            senseIndex: 0,
          ),
        ),
      );
      expect(
        base,
        isNot(
          ContextGloss(
            translation: base.translation,
            provider: base.provider,
            mode: LookupMode.enEn,
            at: base.at,
            note: 'n',
            senseIndex: 0,
          ),
        ),
      );
    });

    test('copyWith(at) changes only the time', () {
      final base = _gloss(note: 'n', senseIndex: 2);
      final moved = base.copyWith(at: DateTime.utc(2030));

      expect(moved.at, DateTime.utc(2030));
      expect(moved.translation, base.translation);
      expect(moved.note, 'n');
      expect(moved.senseIndex, 2);
      expect(base.copyWith(), base);
    });
  });

  group('Sense.note', () {
    test('is part of equality and hashCode', () {
      const a = Sense(text: 'x', note: 'n');

      expect(a, const Sense(text: 'x', note: 'n'));
      expect(a.hashCode, const Sense(text: 'x', note: 'n').hashCode);
      expect(a, isNot(const Sense(text: 'x')));
      expect(a, isNot(const Sense(text: 'x', note: 'm')));
    });

    test(
      'is null by default',
      () => expect(const Sense(text: 'x').note, isNull),
    );
  });
}
