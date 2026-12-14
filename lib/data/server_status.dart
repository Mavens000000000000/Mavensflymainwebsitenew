/// Whether the API is answering. A deploy restarts it for a minute or
/// two; staff then see a calm notice instead of a red error, and the
/// notice clears by itself when the server is back.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';

enum ServerState { ok, updating, back }

final serverState = ValueNotifier<ServerState>(ServerState.ok);

Timer? _poll;
bool _busy = false;

Future<bool> _healthz() async {
  try {
    final r = await http
        .get(Uri.parse('$kApiBase/healthz'))
        .timeout(const Duration(seconds: 4));
    return r.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// Call when a request could not reach the API. Checks the server
/// itself: if it is down, raises the notice and watches until it is
/// back. Does nothing off the web unless a [probe] is given (tests).
Future<void> noteServerUnreachable(
    {Future<bool> Function()? probe,
    Duration every = const Duration(seconds: 5),
    Duration giveUpAfter = const Duration(minutes: 10),
    Duration backFor = const Duration(seconds: 5)}) async {
  if (probe == null && !kIsWeb) return;
  if (_busy || serverState.value == ServerState.updating) return;
  _busy = true;
  final check = probe ?? _healthz;
  try {
    // One slow request is not an outage.
    if (await check()) return;
    serverState.value = ServerState.updating;
    final started = DateTime.now();
    _poll?.cancel();
    _poll = Timer.periodic(every, (t) async {
      final up = await check();
      if (!t.isActive) return;
      if (up) {
        t.cancel();
        serverState.value = ServerState.back;
        Timer(backFor, () {
          if (serverState.value == ServerState.back) {
            serverState.value = ServerState.ok;
          }
        });
      } else if (DateTime.now().difference(started) > giveUpAfter) {
        // Longer than any deploy: stop claiming it is an update.
        t.cancel();
        serverState.value = ServerState.ok;
      }
    });
  } finally {
    _busy = false;
  }
}

/// A gateway error is the proxy saying the API behind it is not up.
void noteGatewayStatus(int status) {
  if (status == 502 || status == 503 || status == 504) {
    noteServerUnreachable();
  }
}

@visibleForTesting
void resetServerStatus() {
  _poll?.cancel();
  _poll = null;
  _busy = false;
  serverState.value = ServerState.ok;
}
