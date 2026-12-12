import 'package:flutter/material.dart';

import '../../core/pwa/desktop_alert.dart';
import 'desktop_alerts.dart';

/// The bell in the notification centre that turns desktop alerts on
/// (asking the browser once) and off.
class DesktopAlertsToggle extends StatefulWidget {
  const DesktopAlertsToggle({
    super.key,
    this.permission = alertPermission,
    this.ask = askAlertPermission,
  });

  final String Function() permission;
  final Future<String> Function() ask;

  @override
  State<DesktopAlertsToggle> createState() => _State();
}

class _State extends State<DesktopAlertsToggle> {
  void _say(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  Future<void> _press() async {
    var p = widget.permission();
    if (p == 'default') p = await widget.ask();
    if (!mounted) return;
    if (p == 'granted') {
      final off = !desktopAlertsMuted();
      setDesktopAlertsMuted(off);
      setState(() {});
      if (!off) {
        showDesktopAlert('Desktop alerts are on',
            'You will be alerted here when a payment is waiting to verify or a booking needs action.',
            tag: 'mf-alerts-on');
      }
      _say(off ? 'Desktop alerts are off.' : 'Desktop alerts are on.');
    } else if (p == 'denied') {
      _say('This browser has blocked notifications for the console. '
          'Allow them from the lock icon beside the address, then press '
          'this again.');
    } else {
      _say('This browser cannot show desktop alerts.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.permission() == 'granted' && !desktopAlertsMuted();
    return IconButton(
      key: const ValueKey('desktop-alerts-toggle'),
      tooltip: on ? 'Desktop alerts are on. Turn off' : 'Turn on desktop alerts',
      icon: Icon(
          on
              ? Icons.notifications_active_outlined
              : Icons.notifications_off_outlined,
          size: 18),
      onPressed: _press,
    );
  }
}
