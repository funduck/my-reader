import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:material_ui/material_ui.dart';

/// Called when the user taps a word of the list; opens the lookup sheet.
typedef WordTapCallback = void Function(
  BuildContext context,
  LookupQuery query,
);

/// A centred message inside a list: an empty sheet, an error.
class ListMessage extends StatelessWidget {
  /// Creates the message.
  const new(this.text, {super.key});

  /// The text.
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Center(child: Text(text)),
  );
}

/// A centred progress indicator inside a list.
class ListSpinner extends StatelessWidget {
  /// Creates the spinner.
  const new({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(32),
    child: Center(child: CircularProgressIndicator()),
  );
}

/// The end of the list: goes on to the reader.
///
/// What it does first (saving the shown list) is up to [onRead].
class ReadButton extends StatelessWidget {
  /// Creates the button.
  const new({required this.onRead, super.key});

  /// Called when the button is pressed.
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        // The room below is for the jump button that floats over the list.
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 72),
        child: FilledButton(
          onPressed: onRead,
          child: Text(AppLocalizations.of(context).cheatsheetRead),
        ),
      ),
    );
  }
}

/// A [child] (a message or a spinner) followed by the "Read" button, for the
/// states without rows: the button is there whatever the sheet holds.
class ListWithRead extends StatelessWidget {
  /// Creates the list.
  const new({
    required this.child,
    required this.onRead,
    required this.controller,
    super.key,
  });

  /// The message or the spinner.
  final Widget child;

  /// Called by the "Read" button.
  final VoidCallback onRead;

  /// The scroll controller of the list, for the jump button.
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: controller,
      children: [
        child,
        ReadButton(onRead: onRead),
      ],
    );
  }
}
