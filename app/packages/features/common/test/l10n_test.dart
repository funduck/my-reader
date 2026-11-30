import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:features_common/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('plurals (ICU)', () {
    test('a dictionary word count is singular for 1 and plural for 5', () {
      expect(
        englishStrings.settingsDictionaryInfo('EN → RU', 1),
        'EN → RU · 1 word',
      );
      expect(
        englishStrings.settingsDictionaryInfo('EN → RU', 5),
        'EN → RU · 5 words',
      );
      expect(
        englishStrings.settingsDictionaryInfo('EN → RU', 0),
        'EN → RU · 0 words',
      );
    });
  });

  group('AppLocalizations', () {
    testWidgets('the app helper wires the delegates and the English locale', (
      tester,
    ) async {
      late AppLocalizations l10n;
      await tester.pumpWidget(
        localizedApp(
          Builder(
            builder: (context) {
              l10n = AppLocalizations.of(context);
              return Text(l10n.libraryTitle);
            },
          ),
        ),
      );

      expect(find.text('Library'), findsOneWidget);
      expect(l10n.commonPercent(42), '42%');
      expect(AppLocalizations.supportedLocales, [const Locale('en')]);
    });

    testWidgets('a screen without the delegate fails loudly', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(builder: (c) => Text(AppLocalizations.of(c).appTitle)),
        ),
      );

      expect(tester.takeException(), isNotNull);
    });

    testWidgets('LevelBadge falls back to English without the delegate', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: LevelBadge(level: WordLevel(CefrLevel.b2, estimated: true)),
        ),
      );

      expect(find.bySemanticsLabel('Level about B2'), findsOneWidget);
    });

    testWidgets('NumberStepper names its buttons from the ARB', (tester) async {
      await tester.pumpWidget(
        localizedApp(
          Scaffold(
            body: NumberStepper(
              value: 2,
              min: 1,
              max: 5,
              label: 'Bars',
              onChanged: (_) {},
            ),
          ),
        ),
      );

      expect(find.byTooltip(englishStrings.commonDecrease), findsOneWidget);
      expect(find.byTooltip(englishStrings.commonIncrease), findsOneWidget);
    });
  });
}
