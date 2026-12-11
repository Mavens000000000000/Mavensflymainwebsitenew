import 'package:flutter/material.dart';

/// The one `ScaffoldMessenger` for the whole app, wired into
/// `MaterialApp.router` in `main.dart`.
///
/// Nothing in this project nests its own `ScaffoldMessenger`, so the messenger
/// MaterialApp builds is already the one every `ScaffoldMessenger.of(context)`
/// resolves to — this key just makes it reachable from code that has no
/// `BuildContext`, which is exactly the situation of a document generator
/// called from twenty different `onPressed` handlers.
final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Replaces whatever is on screen with [message]. Replaces rather than
/// queues: the caller is almost always finishing a job whose "working on it"
/// message is still showing, and queueing would make the user wait out the
/// old one before seeing the result.
void showRootSnack(String message,
    {bool error = false,
    Duration? duration,
    String? actionLabel,
    VoidCallback? onAction}) {
  final messenger = rootMessengerKey.currentState;
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      duration: duration ??
          Duration(seconds: error || actionLabel != null ? 6 : 3),
      // Runs out by itself even with a screen reader on.
      persist: false,
      action: actionLabel == null || onAction == null
          ? null
          : SnackBarAction(label: actionLabel, onPressed: onAction),
      backgroundColor: error ? const Color(0xFFC62828) : null,
    ));
}
