import 'package:flutter/material.dart';

/// The `ScaffoldMessenger` of the page, wired into `MaterialApp.router` in
/// `main.dart`.
///
/// This key makes it reachable from code that has no `BuildContext`, which is
/// exactly the situation of a document generator called from twenty different
/// `onPressed` handlers.
final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// The messengers of the windows that show messages themselves
/// ([MessagesOnTop]), the one in front last.
final _onTop = <GlobalKey<ScaffoldMessengerState>>[];

/// Where [showRootSnack] speaks: on the window in front when it shows messages
/// itself, else on the page.
ScaffoldMessengerState? get frontMessenger =>
    _onTop.lastOrNull?.currentState ?? rootMessengerKey.currentState;

/// A window that shows messages on itself. On the page behind it they stand
/// dimmed, and their button cannot be pressed.
class MessagesOnTop extends StatefulWidget {
  const MessagesOnTop({super.key, required this.child});
  final Widget child;

  @override
  State<MessagesOnTop> createState() => _MessagesOnTopState();
}

class _MessagesOnTopState extends State<MessagesOnTop> {
  final _key = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    _onTop.add(_key);
  }

  @override
  void dispose() {
    _onTop.remove(_key);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaffoldMessenger(
        key: _key,
        child:
            Scaffold(backgroundColor: Colors.transparent, body: widget.child),
      );
}

/// The app's root `Navigator` (wired into the router in
/// `app_router.dart`), for the one dialog that has to open from code
/// with no `BuildContext`: the "file is ready" sheet a PDF or Excel
/// job shows on an iPhone or iPad, where the file can only be shared,
/// opened or saved from a fresh tap.
final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Replaces whatever is on screen with [message]. Replaces rather than
/// queues: the caller is almost always finishing a job whose "working on it"
/// message is still showing, and queueing would make the user wait out the
/// old one before seeing the result.
void showRootSnack(String message,
    {bool error = false,
    Duration? duration,
    String? actionLabel,
    VoidCallback? onAction}) {
  final messenger = frontMessenger;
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
