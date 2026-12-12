import 'package:flutter/material.dart';

import '../net/online_status.dart';

/// Wraps the whole app: while the browser is offline, a bar sits above
/// the page with a Retry button. Retry checks the connection for real and
/// the bar leaves by itself when the browser reports it is back.
class OfflineBarHost extends StatelessWidget {
  const OfflineBarHost({super.key, required this.child, this.probe});

  final Widget child;
  final Future<bool> Function()? probe;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: onlineStatus,
      child: child,
      builder: (context, online, child) => Column(
        children: [
          if (!online) _OfflineBar(probe: probe ?? probeOnline),
          Expanded(
            // The bar already covers the top inset.
            child: online
                ? child!
                : MediaQuery.removePadding(
                    context: context, removeTop: true, child: child!),
          ),
        ],
      ),
    );
  }
}

class _OfflineBar extends StatefulWidget {
  const _OfflineBar({required this.probe});
  final Future<bool> Function() probe;

  @override
  State<_OfflineBar> createState() => _OfflineBarState();
}

class _OfflineBarState extends State<_OfflineBar> {
  bool _checking = false;
  bool _failed = false;

  Future<void> _retry() async {
    setState(() {
      _checking = true;
      _failed = false;
    });
    final ok = await widget.probe();
    if (ok) {
      onlineStatus.value = true;
      return;
    }
    if (mounted) {
      setState(() {
        _checking = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const ValueKey('offline-bar'),
      color: const Color(0xFFB3261E),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              const Icon(Icons.wifi_off, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _failed
                        ? 'Still offline. Check your internet and try again.'
                        : 'You are offline. Changes will not save until '
                            'the connection is back.',
                    style: const TextStyle(
                        color: Colors.white, fontSize: 13.5, height: 1.4),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              TextButton(
                key: const ValueKey('offline-bar-retry'),
                onPressed: _checking ? null : _retry,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white70,
                ),
                child: Text(_checking ? 'Checking…' : 'Retry',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
