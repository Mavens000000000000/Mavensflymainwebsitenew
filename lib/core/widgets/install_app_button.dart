import 'dart:async';

import 'package:flutter/material.dart';

import '../pwa/pwa_install.dart';
import 'external_links.dart';
import 'gold_button.dart';

/// The "get the app" CTA, upgraded: when the browser offers a real
/// install prompt (Chrome on Android/desktop), the button installs
/// MavensFly to the home screen instantly. Everywhere else (iOS
/// Safari, in-app browsers) it falls back to the WhatsApp app-link
/// flow it always had.
class InstallAppButton extends StatefulWidget {
  const InstallAppButton({super.key});

  @override
  State<InstallAppButton> createState() => _InstallAppButtonState();
}

class _InstallAppButtonState extends State<InstallAppButton> {
  bool _canInstall = false;
  Timer? _recheck;

  @override
  void initState() {
    super.initState();
    _canInstall = pwaCanInstall();
    // beforeinstallprompt often fires seconds after load — re-check a
    // few times, then settle.
    var tries = 0;
    _recheck = Timer.periodic(const Duration(seconds: 3), (t) {
      if (!mounted) return t.cancel();
      final can = pwaCanInstall();
      if (can != _canInstall) setState(() => _canInstall = can);
      if (++tries >= 10 || can) t.cancel();
    });
  }

  @override
  void dispose() {
    _recheck?.cancel();
    super.dispose();
  }

  Future<void> _install() async {
    final outcome = await pwaInstall();
    if (!mounted) return;
    if (outcome == 'accepted') {
      setState(() => _canInstall = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'MavensFly installed — find it on your home screen!')));
    } else if (outcome == 'unavailable') {
      openWhatsApp(
          message: 'Assalam o Alaikum! Please send me the MavensFly '
              'app link for my phone.');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_canInstall) {
      return GoldButton(
        label: 'Install the App — Free',
        icon: Icons.install_mobile,
        onPressed: _install,
      );
    }
    return GoldButton(
      label: 'Get the App Link',
      icon: Icons.smartphone,
      onPressed: () => openWhatsApp(
          message: 'Assalam o Alaikum! Please send me the MavensFly '
              'app link for my phone.'),
    );
  }
}
