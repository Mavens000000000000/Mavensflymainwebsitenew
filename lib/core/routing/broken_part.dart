/// What stands where a part of the console could not be built.
///
/// In the published console Flutter puts a light grey sheet there, without a
/// word. When the part is a whole window, the sheet covers the console from
/// edge to edge: on 23 Dec 2026 a lead of the website was opened and the
/// screen went blank. With [BrokenPart] a window says what happened and can
/// be closed, a smaller part says it in its own place, and the rest of the
/// console stands and works on.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/console_palette.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import '../utils/app_messenger.dart';

/// Marks the console's own screen, so that [BrokenPart] can tell a fault in
/// it from a fault in a window or a page that lies over it.
class ConsoleScreen extends StatelessWidget {
  const ConsoleScreen({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// The words for one fault. Handed to [ErrorWidget.builder] while the console
/// is on the screen.
class BrokenPart extends StatelessWidget {
  const BrokenPart(this.details, {super.key});

  final FlutterErrorDetails details;

  static final _shown = Expando<bool>();

  /// Whether the fault was put into words where it happened. If not, the
  /// console shows its error page instead of the screen.
  static bool shown(FlutterErrorDetails details) => _shown[details] ?? false;

  static final _kinds = RegExp(
    r"type '[^'\n]*' is not a subtype of type '[^'\n]*'",
  );
  static final _name = RegExp(
    r'^(?:\w*(?:Error|Exception)\b|Null check operator used on a null value'
    r'|Bad state(?:: No element|: Too many elements)?|Invalid argument'
    r'|Unsupported operation|Concurrent modification during iteration'
    r'|Assertion failed)',
  );

  /// What kind of fault it was, for whoever repairs it, and never a value out
  /// of the record. The published page writes the value itself into the text
  /// of the fault (`"ZZ0000001": type 'String' is not a subtype of type
  /// 'int'`): a passport, a phone or a cost would stand on the screen, and in
  /// the picture these words ask for.
  static String kindOf(Object fault) {
    final text = '$fault';
    return _kinds.allMatches(text).lastOrNull?[0] ??
        _name.stringMatch(text) ??
        'Unknown fault';
  }

  /// A line of a stack as Chrome, Safari and the tests write it.
  static final _place = RegExp(
    r'^(?:\s*at .*:\d+:\d+\)?|\S*@\S+:\d+:\d+|#\d+ .*)$',
    multiLine: true,
  );

  /// Where it happened: the lines of [stack] that name a place in the code.
  /// A browser begins the stack with the text of the fault, value and all.
  static String placesOf(StackTrace? stack) {
    final text = '${stack ?? ''}';
    final first = text.indexOf(_place);
    return first < 0 ? '' : text.substring(first);
  }

  @override
  Widget build(BuildContext context) {
    if (context.findAncestorWidgetOfExactType<BrokenPart>() != null) {
      // These words could not be built either.
      return ErrorWidget.withDetails(message: _line);
    }
    final route = ModalRoute.of(context);
    if (route is RawDialogRoute &&
        context.findAncestorWidgetOfExactType<Dialog>() == null) {
      _shown[details] = true;
      return _window(context);
    }
    if (route is PopupRoute || Scaffold.maybeOf(context) != null) {
      _shown[details] = true;
      return _inPlace();
    }
    if (context.findAncestorWidgetOfExactType<ConsoleScreen>() == null &&
        (route?.canPop ?? false)) {
      _shown[details] = true;
      return _page(context);
    }
    return const SizedBox.expand();
  }

  static const _line = 'This part could not be shown.';

  String get _cause => kindOf(details.exception);

  Widget _words(String what) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Something in this record has a form the console did not '
        'expect. If you had just pressed Save or Post, look in the list '
        'whether it went through before you press it again. The rest of '
        'the console works on; send a picture of this $what so that it can '
        'be repaired.',
        style: AppType.body(color: cc.textSecondary),
      ),
      const SizedBox(height: AppSpace.smd),
      Text(
        _cause,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: AppType.bodySmall(color: cc.textTertiary),
      ),
    ],
  );

  Widget _copy() => TextButton(
    onPressed: () async {
      await Clipboard.setData(
        ClipboardData(text: '$_cause\n\n${placesOf(details.stack)}'),
      );
      showRootSnack('Details copied.');
    },
    child: const Text('Copy details'),
  );

  Widget _window(BuildContext context) => AlertDialog(
    title: const Text('This window cannot be shown'),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: SingleChildScrollView(child: _words('window')),
    ),
    actions: [
      _copy(),
      FilledButton(
        key: const ValueKey('broken-window-close'),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Close'),
      ),
    ],
  );

  Widget _page(BuildContext context) => Scaffold(
    backgroundColor: cc.paper,
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This page cannot be shown',
                style: AppType.h3(color: cc.textPrimary),
              ),
              const SizedBox(height: AppSpace.sm),
              _words('page'),
              const SizedBox(height: AppSpace.md),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                children: [
                  FilledButton(
                    key: const ValueKey('broken-page-back'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Go back'),
                  ),
                  _copy(),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  /// A cell, a card or a whole section: words that fit any room there is.
  Widget _inPlace() => Container(
    padding: const EdgeInsets.all(AppSpace.sm),
    color: cc.mist,
    child: Text.rich(
      TextSpan(
        text: _line,
        children: [
          TextSpan(
            text: '\n$_cause',
            style: TextStyle(color: cc.textTertiary, fontSize: 11),
          ),
        ],
      ),
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
      style: AppType.bodySmall(color: cc.textPrimary),
    ),
  );
}
