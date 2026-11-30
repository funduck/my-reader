import 'package:core/domain_lookup.dart';
import 'package:test/test.dart';

Term _term({bool review = false}) => Term(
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
}
