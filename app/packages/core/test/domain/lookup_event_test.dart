import 'package:core/domain_lookup.dart';
import 'package:test/test.dart';

ContextGloss _gloss({String translation = 'берег'}) => ContextGloss(
  translation: translation,
  provider: const ProviderId('service.ollama'),
  mode: LookupMode.enRu,
  at: DateTime.utc(2026, 5, 6),
);

LookupEvent _event({ContextGloss? contextGloss}) => LookupEvent(
  id: const LookupEventId('e1'),
  query: const LookupQuery(text: 'bank', mode: LookupMode.enRu),
  result: const LookupResult(
    provider: ProviderId('stardict'),
    senses: [Sense(text: 'берег')],
  ),
  at: DateTime.utc(2026, 5, 6),
  contextGloss: contextGloss,
);

void main() {
  group('LookupEvent', () {
    test('an event has no gloss by default', () {
      expect(_event().contextGloss, isNull);
    });

    test('equality and hashCode cover the gloss', () {
      expect(_event(contextGloss: _gloss()), _event(contextGloss: _gloss()));
      expect(
        _event(contextGloss: _gloss()).hashCode,
        _event(contextGloss: _gloss()).hashCode,
      );
      expect(_event(), isNot(_event(contextGloss: _gloss())));
      expect(
        _event(contextGloss: _gloss()),
        isNot(_event(contextGloss: _gloss(translation: 'банк'))),
      );
    });

    test('copyWith(contextGloss) changes only the gloss', () {
      final gloss = _gloss();
      final copy = _event().copyWith(contextGloss: gloss);
      expect(copy, _event(contextGloss: gloss));
      expect(copy.id, _event().id);
      expect(copy.query, _event().query);
      expect(copy.result, _event().result);
      expect(copy.at, _event().at);
      expect(copy.copyWith(), copy);
    });
  });

  test('LookupQuery: context is optional and part of equality (T-167)', () {
    const plain = LookupQuery(text: 'bank', mode: LookupMode.enRu);
    const withContext = LookupQuery(
      text: 'bank',
      mode: LookupMode.enRu,
      context: 'A. The bank.',
    );
    expect(plain.context, isNull);
    expect(withContext, isNot(plain));
    expect(
      withContext,
      const LookupQuery(
        text: 'bank',
        mode: LookupMode.enRu,
        context: 'A. The bank.',
      ),
    );
    expect(
      withContext.hashCode,
      const LookupQuery(
        text: 'bank',
        mode: LookupMode.enRu,
        context: 'A. The bank.',
      ).hashCode,
    );
  });
}
