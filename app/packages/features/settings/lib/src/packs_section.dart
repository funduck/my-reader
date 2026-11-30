import 'dart:async';

import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'packs_controller.dart';

/// The "Packs" section: manifest, status and download buttons.
class PacksSection extends ConsumerWidget {
  /// Creates the section.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(packsControllerProvider);
    final controller = ref.read(packsControllerProvider.notifier);
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.settingsPacks,
                style: theme.textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: l10n.settingsRefreshPacks,
              onPressed: state.loading
                  ? null
                  : () => unawaited(controller.refresh()),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (state.loading) const LinearProgressIndicator(),
        if (state.manifestError case final message?)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              message(l10n),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        for (final row in state.rows)
          _PackTile(
            row: row,
            onDownload: () => unawaited(controller.download(row.id)),
          ),
      ],
    );
  }
}

class _PackTile extends StatelessWidget {
  const new({required this.row, required this.onDownload});

  final PackRow row;
  final VoidCallback onDownload;

  String _statusText(AppLocalizations l10n) => switch (row.status) {
    PackStatus.available => l10n.settingsPackNotInstalled,
    PackStatus.installed => l10n.settingsPackInstalled(
      row.installedVersion ?? '',
    ),
    PackStatus.updatable => l10n.settingsPackUpdatable(
      row.installedVersion ?? '',
      row.offered?.version ?? '',
    ),
    PackStatus.downloading => l10n.settingsPackDownloading(
      ((row.progress ?? 0) * 100).round(),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final size = row.offered?.sizeBytes;
    final error = row.error;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(row.id),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // A status is a label, not a button: the button is the trailing one.
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: InfoLabel(
              child: Text(
                [
                  _statusText(l10n),
                  ?(size == null ? null : l10n.settingsPackSizeMb(_mb(size))),
                ].join(' · '),
              ),
            ),
          ),
          if (row.status == PackStatus.downloading)
            LinearProgressIndicator(value: row.progress),
          if (error != null)
            Text(
              error(l10n),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
      trailing: switch (row.status) {
        PackStatus.downloading => null,
        PackStatus.installed => const Icon(Icons.check),
        PackStatus.available || PackStatus.updatable => FilledButton(
          onPressed: row.offered == null ? null : onDownload,
          child: Text(
            row.status == PackStatus.updatable
                ? l10n.settingsPackUpdate
                : l10n.settingsPackDownload,
          ),
        ),
      },
    );
  }
}

String _mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);
