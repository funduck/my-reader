import 'package:core/domain_lookup.dart';
import 'package:features_common/testing.dart';
import 'package:features_reader/src/reader_app_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late ValueNotifier<DisplayPrefs> display;
  late List<String> calls;

  setUp(() {
    display = ValueNotifier(const DisplayPrefs());
    calls = [];
  });

  void togglePinned(String id) {
    final pinned = display.value.pinnedActions;
    display.value = display.value.copyWith(
      pinnedActions: pinned.contains(id)
          ? [
              for (final p in pinned)
                if (p != id) p,
            ]
          : [...pinned, id],
    );
  }

  Widget app() => localizedApp(
    Scaffold(
      appBar: ReaderAppBar(
        title: 'Dune',
        display: display,
        onToggleMode: () => calls.add('mode'),
        onToggleTranslate: () => calls.add('translate'),
        onOpenQuickSettings: () => calls.add('text'),
        onTogglePinned: togglePinned,
        onOpenCheatSheet: () => calls.add('cheatSheet'),
        onOpenHistory: () => calls.add('history'),
        onOpenSettings: () => calls.add('settings'),
      ),
    ),
  );

  Finder inBar(Finder f) =>
      find.descendant(of: find.byType(AppBar), matching: f);

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
  }

  testWidgets('by default the bar has the four pinned items and the gear', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    for (final tip in [
      'Day / Night',
      'Translate: off',
      'Text',
      'Cheat sheet',
    ]) {
      expect(inBar(find.byTooltip(tip)), findsOneWidget, reason: tip);
    }
    expect(inBar(find.byTooltip('Menu')), findsOneWidget);
    expect(find.byTooltip('History'), findsNothing);
    expect(find.byTooltip('Settings'), findsNothing);
  });

  testWidgets('the dropdown lists every item; a tap runs it and closes', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await openMenu(tester);
    for (final label in [
      'Day / Night',
      'Translate on selection',
      'Text',
      'Cheat sheet',
      'History',
      'Settings',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(calls, ['history']);
    expect(find.text('Settings'), findsNothing);

    await openMenu(tester);
    await tester.tap(find.text('Translate on selection'));
    await tester.pumpAndSettle();
    expect(calls, ['history', 'translate']);
  });

  testWidgets('the pin pins and unpins an item and keeps the dropdown open', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await openMenu(tester);
    await tester.tap(find.byKey(const ValueKey('reader-pin-history')));
    await tester.pumpAndSettle();
    expect(display.value.pinnedActions, contains('history'));
    expect(calls, isEmpty);
    expect(find.text('Settings'), findsOneWidget, reason: 'still open');
    expect(find.byKey(const ValueKey('reader-pinned-history')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reader-pin-dayNight')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-pinned-dayNight')), findsNothing);
    expect(find.text('Settings'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reader-pin-history')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-pinned-history')), findsNothing);
    expect(display.value.pinnedActions, ['translate', 'text', 'cheatSheet']);
  });

  testWidgets('a pinned button runs its item; unknown ids are skipped', (
    tester,
  ) async {
    display.value = const DisplayPrefs(pinnedActions: ['history', 'gone']);
    await tester.pumpWidget(app());
    expect(inBar(find.byType(IconButton)), findsNWidgets(2));
    await tester.tap(find.byTooltip('History'));
    expect(calls, ['history']);
  });

  testWidgets('settings cannot be pinned: no pin, no second gear', (
    tester,
  ) async {
    display.value = const DisplayPrefs(pinnedActions: ['settings']);
    await tester.pumpWidget(app());
    expect(find.byTooltip('Settings'), findsNothing);
    expect(inBar(find.byType(IconButton)), findsOneWidget);
    await openMenu(tester);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-pin-settings')), findsNothing);
    expect(find.byKey(const ValueKey('reader-pin-history')), findsOneWidget);
  });
}
