import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/pwa/pwa_install.dart';

/// "Install desktop app" on the staff entrance. Chrome and Edge install
/// in one press; other browsers are told how. Absent once the console
/// is already running as the installed app.
class InstallConsoleButton extends StatefulWidget {
  const InstallConsoleButton({
    super.key,
    this.canInstall = pwaCanInstall,
    this.install = pwaInstall,
    this.standalone = pwaStandalone,
  });

  final bool Function() canInstall;
  final Future<String> Function() install;
  final bool Function() standalone;

  @override
  State<InstallConsoleButton> createState() => _State();
}

class _State extends State<InstallConsoleButton> {
  late bool _installed = widget.standalone();

  Future<void> _press() async {
    if (!widget.canInstall()) return _howTo();
    final outcome = await widget.install();
    if (!mounted) return;
    if (outcome == 'accepted') {
      setState(() => _installed = true);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Installed. MavensFLY Console is now on this '
              'computer; open it from the desktop or the Start menu.')));
    } else if (outcome == 'unavailable') {
      _howTo();
    }
  }

  void _howTo() => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Install the desktop app'),
          content: const SizedBox(
            width: 420,
            child: Text(
              'Chrome or Edge (Windows and Mac): open the menu at the '
              'top right of the browser, then "Cast, save and share" or '
              '"Apps", then "Install MavensFLY Console". An install icon '
              'may also show at the right end of the address bar.\n\n'
              'Safari on Mac: File menu, then "Add to Dock".\n\n'
              'If it is already installed on this computer, open it from '
              'the desktop, the Start menu or the Dock.',
              key: ValueKey('install-console-howto'),
            ),
          ),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK')),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_installed) return const SizedBox.shrink();
    return OutlinedButton.icon(
      key: const ValueKey('install-console'),
      onPressed: _press,
      icon: const Icon(Icons.install_desktop_outlined, size: 18),
      label: const Text('Install desktop app'),
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Colors.white54),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
    );
  }
}
