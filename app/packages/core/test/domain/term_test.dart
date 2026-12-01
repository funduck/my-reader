import 'package:core/domain_lookup.dart';
import 'package:test/test.dart';

Term _term({bool review = false, TermOrigin origin = TermOrigin.lookup}) =>
    Term(
      origin: origin,
      id: const TermId('t1'),
      normalized: 'run',
      language: 'en',
      lookupCount: 1,
      eventIds: const [LookupEventId('e1')],
      review: review,
    );

void main() {
  group('Term.review', () {
    test('is off by default', () {
      expect(_term().review, isFalse);
    });

    test('counts in equality and hashCode', () {
      expect(_term(review: true), _term(review: true));
      expect(_term(review: true).hashCode, _term(review: true).hashCode);
      expect(_term(), isNot(_term(review: true)));
    });

    test('copyWith changes only the flag, and keeps it when not given', () {
      expect(_term().copyWith(review: true), _term(review: true));
      expect(_term(review: true).copyWith(lookupCount: 2).review, isTrue);
      expect(_term(review: true).copyWith(review: false), _term());
    });
  });

  group('Term.origin', () {
    test('counts in equality and hashCode', () {
      final cheat = _term(origin: TermOrigin.cheatSheet);
      expect(cheat, _term(origin: TermOrigin.cheatSheet));
      expect(cheat.hashCode, _term(origin: TermOrigin.cheatSheet).hashCode);
      expect(cheat, isNot(_term()));
    });

    test('copyWith changes only the origin, and keeps it when not given', () {
      final cheat = _term(origin: TermOrigin.cheatSheet);
      expect(cheat.copyWith(origin: TermOrigin.lookup), _term());
      expect(cheat.copyWith(lookupCount: 2).origin, TermOrigin.cheatSheet);
    });

    test('JSON form is the name; unknown names fall back to lookup', () {
      expect(TermOrigin.cheatSheet.toJson(), 'cheatSheet');
      expect(TermOrigin.fromJson('cheatSheet'), TermOrigin.cheatSheet);
      expect(TermOrigin.fromJson('nope'), TermOrigin.lookup);
      expect(TermOrigin.fromJson(null), TermOrigin.lookup);
    });
  });
}
