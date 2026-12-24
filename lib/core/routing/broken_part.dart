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
    if (route is RawDialogRoute) {
      final framed = context.findAncestorWidgetOfExactType<Dialog>() != null;
      if (!framed || _isAllOfTheWindow(context)) {
        _shown[details] = true;
        final window = _Words(
          details,
          title: 'This window cannot be shown',
          what: 'window',
          next: FilledButton(
            key: const ValueKey('broken-window-close'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        );
        return framed ? window : Dialog(child: window);
      }
    }
    if (route is PopupRoute || Scaffold.maybeOf(context) != null) {
      _shown[details] = true;
      return _InPlace(details, route is PopupRoute ? 'window' : 'page');
    }
    if (context.findAncestorWidgetOfExactType<ConsoleScreen>() == null &&
        (route?.canPop ?? false)) {
      _shown[details] = true;
      return Scaffold(
        backgroundColor: cc.paper,
        body: Center(
          child: _Words(
            details,
            title: 'This page cannot be shown',
            what: 'page',
            next: FilledButton(
              key: const ValueKey('broken-page-back'),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Go back'),
            ),
          ),
        ),
      );
    }
    return const SizedBox.expand();
  }

  static const _line = 'This part could not be shown.';

  /// Whether nothing else stands in the window's frame: no title, no button,
  /// no other field. Then there is nothing in it to press, and no typed work
  /// that a Close could throw away. Where that is not certain, the part is
  /// taken for one of several.
  static bool _isAllOfTheWindow(BuildContext context) {
    var alone = true;
    context.visitAncestorElements((above) {
      final w = above.widget;
      if (w is Dialog) return false;
      alone = switch (w) {
        MultiChildRenderObjectWidget() => w.children.length == 1,
        SingleChildRenderObjectWidget() || LayoutBuilder() => true,
        RenderObjectWidget() => false,
        _ => true,
      };
      return alone;
    });
    return alone;
  }
}

/// All there is to say, on a card as large as it needs to be; where there is
/// less room it scrolls.
class _Words extends StatelessWidget {
  const _Words(
    this.details, {
    required this.title,
    required this.what,
    required this.next,
  });

  final FlutterErrorDetails details;
  final String title;

  /// What a picture is asked of.
  final String what;

  /// The way on: Close, Go back or Try again.
  final Widget next;

  @override
  Widget build(BuildContext context) => Center(
    widthFactor: 1,
    heightFactor: 1,
    child: Material(
      // Some windows are clear and leave the look to what they hold.
      color: cc.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: AppType.h3(color: cc.textPrimary)),
              const SizedBox(height: AppSpace.md),
              Text(
                'Something in this record has a form the console did not '
                'expect. If you had just pressed Save or Post, look in the '
                'list whether it went through before you press it again. The '
                'rest of the console works on; send a picture of this $what '
                'so that it can be repaired.',
                style: AppType.body(color: cc.textSecondary),
              ),
              const SizedBox(height: AppSpace.smd),
              Text(
                BrokenPart.kindOf(details.exception),
                style: AppType.bodySmall(color: cc.textTertiary),
              ),
              const SizedBox(height: AppSpace.lg),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                children: [_CopyDetails(details), next],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The kind of the fault and where in the code it happened, for a message to
/// whoever repairs it. The button says itself what became of the press: a
/// message at the foot of the page stands behind the window.
class _CopyDetails extends StatefulWidget {
  const _CopyDetails(this.details);
  final FlutterErrorDetails details;

  @override
  State<_CopyDetails> createState() => _CopyDetailsState();
}

class _CopyDetailsState extends State<_CopyDetails> {
  String _says = 'Copy details';

  @override
  void didUpdateWidget(_CopyDetails old) {
    super.didUpdateWidget(old);
    // Tried again, and it is another fault now.
    if (!identical(old.details, widget.details)) _says = 'Copy details';
  }

  Future<void> _copy() async {
    final fault = widget.details;
    String says;
    try {
      await Clipboard.setData(
        ClipboardData(
          text:
              '${BrokenPart.kindOf(fault.exception)}\n\n'
              '${BrokenPart.placesOf(fault.stack)}',
        ),
      );
      says = 'Copied';
    } catch (_) {
      says = 'Could not copy';
    }
    if (mounted) setState(() => _says = says);
  }

  @override
  Widget build(BuildContext context) =>
      TextButton(onPressed: _copy, child: Text(_says));
}

/// A cell, a card or a whole section of a screen or window. Two lines fit any
/// room there is; where there is more, the part says all of it and can be
/// tried again.
class _InPlace extends StatefulWidget {
  const _InPlace(this.details, this.what);
  final FlutterErrorDetails details;

  /// What it is a part of.
  final String what;

  @override
  State<_InPlace> createState() => _InPlaceState();
}

class _InPlaceState extends State<_InPlace> {
  /// Known once the part has been laid out. (A LayoutBuilder would know at
  /// once, but has no width of its own, and a table or a window asks for it.)
  bool _room = false;

  void _measure(Duration _) {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final most = box.constraints;
    final room =
        most.hasBoundedHeight && most.maxHeight >= 160 && most.maxWidth >= 280;
    if (room != _room) setState(() => _room = room);
  }

  /// Builds anew what stands above the part, up to its window or screen: one
  /// of them is what failed.
  void _again() {
    final top = ModalRoute.of(context)?.subtreeContext;
    context.visitAncestorElements((above) {
      above.markNeedsBuild();
      return !identical(above, top) && above.widget is! ConsoleScreen;
    });
  }

  @override
  Widget build(BuildContext context) {
    // A phone that is turned has other room.
    MediaQuery.maybeSizeOf(context);
    WidgetsBinding.instance.addPostFrameCallback(_measure);
    if (_room) {
      return _Words(
        widget.details,
        title: BrokenPart._line,
        what: widget.what,
        next: FilledButton(onPressed: _again, child: const Text('Try again')),
      );
    }
    return Container(
      padding: const EdgeInsets.all(AppSpace.sm),
      color: cc.mist,
      child: Text.rich(
        TextSpan(
          text: BrokenPart._line,
          children: [
            TextSpan(
              text: '\n${BrokenPart.kindOf(widget.details.exception)}',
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
}
