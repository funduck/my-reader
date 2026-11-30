import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: Center(child: child)),
);

const _key = Key('stepper');

/// A stepper that keeps the value it reports, like a screen over a profile.
class _Host extends StatefulWidget {
  const new({required this.initial, required this.changes});

  final int initial;
  final List<int> changes;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late int _value = widget.initial;

  @override
  Widget build(BuildContext context) => NumberStepper(
    key: _key,
    value: _value,
    min: 1,
    max: 5,
    label: 'Bars',
    onChanged: (v) => setState(() {
      widget.changes.add(v);
      _value = v;
    }),
  );
}

void main() {
  group('NumberStepper', () {
    Finder field() =>
        find.descendant(of: find.byKey(_key), matching: find.byType(TextField));
    String text(WidgetTester tester) =>
        tester.widget<TextField>(field()).controller!.text;
    OutlinedButton button(WidgetTester tester, String tooltip) =>
        tester.widget<OutlinedButton>(
          find.descendant(
            of: find.byTooltip(tooltip),
            matching: find.byType(OutlinedButton),
          ),
        );

    Future<List<int>> pump(WidgetTester tester, int initial) async {
      final changes = <int>[];
      await tester.pumpWidget(_app(_Host(initial: initial, changes: changes)));
      return changes;
    }

    testWidgets('plus and minus move the value by one', (tester) async {
      final changes = await pump(tester, 3);

      await tester.tap(find.byTooltip('Increase'));
      await tester.pump();
      await tester.tap(find.byTooltip('Increase'));
      await tester.pump();
      await tester.tap(find.byTooltip('Decrease'));
      await tester.pump();

      expect(changes, [4, 5, 4]);
      expect(text(tester), '4');
    });

    testWidgets('the buttons are off at the bounds', (tester) async {
      await pump(tester, 5);
      expect(button(tester, 'Increase').onPressed, isNull);
      expect(button(tester, 'Decrease').onPressed, isNotNull);

      await tester.pumpWidget(_app(const SizedBox()));
      await pump(tester, 1);
      expect(button(tester, 'Decrease').onPressed, isNull);
      expect(button(tester, 'Increase').onPressed, isNotNull);
    });

    testWidgets('a typed number is saved on Enter, clamped to the range', (
      tester,
    ) async {
      final changes = await pump(tester, 3);

      await tester.enterText(field(), '9');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(changes, [5]);
      expect(text(tester), '5');
    });

    testWidgets('an empty field gives the old value back', (tester) async {
      final changes = await pump(tester, 3);

      await tester.enterText(field(), '');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(changes, isEmpty);
      expect(text(tester), '3');
    });

    testWidgets('the field takes digits only', (tester) async {
      await pump(tester, 3);

      await tester.enterText(field(), '1a2');

      expect(text(tester), '12');
    });

    testWidgets('a typed number is the base of a step', (tester) async {
      final changes = await pump(tester, 1);

      await tester.enterText(field(), '3');
      await tester.tap(find.byTooltip('Increase'));
      await tester.pump();

      expect(changes, [4]);
    });

    testWidgets('a screen reader gets the label and the button names', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester, 3);

      expect(find.bySemanticsLabel(RegExp('Bars')), findsOneWidget);
      expect(
        tester.getSemantics(
          find.descendant(
            of: find.byTooltip('Increase'),
            matching: find.byType(OutlinedButton),
          ),
        ),
        matchesSemantics(
          label: 'Increase',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });
  });

  group('LevelSelect', () {
    const levels = [CefrLevel.a2, CefrLevel.b1, CefrLevel.b2, CefrLevel.c1];

    testWidgets('picks a level from the list', (tester) async {
      final picked = <CefrLevel>[];
      await tester.pumpWidget(
        _app(
          LevelSelect(
            key: const Key('level'),
            level: CefrLevel.b1,
            levels: levels,
            onChanged: picked.add,
          ),
        ),
      );

      expect(find.text('B1'), findsOneWidget);
      await tester.tap(find.byKey(const Key('level')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('C1').last);
      await tester.pumpAndSettle();

      expect(picked, [CefrLevel.c1]);
    });

    testWidgets('picking the same level reports nothing', (tester) async {
      final picked = <CefrLevel>[];
      await tester.pumpWidget(
        _app(
          LevelSelect(
            key: const Key('level'),
            level: CefrLevel.b1,
            levels: levels,
            onChanged: picked.add,
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('level')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('B1').last);
      await tester.pumpAndSettle();

      expect(picked, isEmpty);
    });

    testWidgets('a level outside the list shows as a hint', (tester) async {
      await tester.pumpWidget(
        _app(
          LevelSelect(level: CefrLevel.a1, levels: levels, onChanged: (_) {}),
        ),
      );

      final dropdown = tester.widget<DropdownButton<CefrLevel>>(
        find.byType(DropdownButton<CefrLevel>),
      );
      expect(dropdown.value, isNull);
      expect(find.text('A1'), findsOneWidget);
    });
  });
}
