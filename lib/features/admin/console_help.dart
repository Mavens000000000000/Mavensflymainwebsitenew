/// Keyboard shortcuts of the console, and the update check.
library;

import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/routing/app_router.dart' show loadNewestVersion;

class ConsoleShortcut {
  const ConsoleShortcut(this.keys, this.label, this.what, this.run);
  final SingleActivator keys;
  final String label, what;
  final VoidCallback run;
}

Future<void> showConsoleHelp(
        BuildContext context, List<ConsoleShortcut> shortcuts) =>
    showDialog<void>(
        context: context, builder: (_) => _HelpDialog(shortcuts: shortcuts));

class _HelpDialog extends StatefulWidget {
  const _HelpDialog({required this.shortcuts});
  final List<ConsoleShortcut> shortcuts;

  @override
  State<_HelpDialog> createState() => _HelpState();
}

class _HelpState extends State<_HelpDialog> {
  String _update = '';
  bool _checking = false;

  /// Downloads the newest release past the browser's cache and reloads
  /// into it. When nothing reloads, this copy is the one in use.
  Future<void> _check() async {
    setState(() {
      _checking = true;
      _update = '';
    });
    final reloading = await loadNewestVersion();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _update = reloading
          ? 'Loading the newest version…'
          : 'Could not reload just now. Check the connection and try again.';
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget row(String keys, String what) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Container(
              width: 96,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                  color: cc.mist,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: cc.line)),
              child: Text(keys,
                  textAlign: TextAlign.center,
                  style: AppType.labelSmall(color: cc.ink800)),
            ),
            const SizedBox(width: AppSpace.smd),
            Expanded(
                child:
                    Text(what, style: AppType.body(color: cc.textPrimary))),
          ]),
        );
    return AlertDialog(
      title: const Text('Shortcuts & updates'),
      content: SizedBox(
        width: 420,
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              row('Ctrl + K', 'Search quotations, customers, bookings'),
              for (final s in widget.shortcuts) row(s.label, s.what),
              row('Ctrl + /', 'This list'),
              const Divider(height: AppSpace.lg),
              Row(children: [
                OutlinedButton.icon(
                    key: const ValueKey('check-updates'),
                    onPressed: _checking ? null : _check,
                    icon: const Icon(Icons.system_update_alt, size: 16),
                    label: Text(
                        _checking ? 'Checking…' : 'Load the newest version')),
              ]),
              if (_update.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Text(_update,
                      key: const ValueKey('update-result'),
                      style: AppType.bodySmall(color: cc.textSecondary)),
                ),
            ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }
}
