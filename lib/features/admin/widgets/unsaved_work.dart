import 'package:flutter/material.dart';

import 'admin_ui.dart';

/// Screens that hold typed work say so here while they are open; the
/// console asks before it takes such a screen away.
final _holders = <Object, bool Function()>{};

void holdTypedWork(Object screen, bool Function() typed) =>
    _holders[screen] = typed;
void releaseTypedWork(Object screen) => _holders.remove(screen);

/// Also what a web beforeunload has to ask.
bool get somethingTyped => _holders.values.any((typed) => typed());

Future<bool> mayLeaveScreen(BuildContext context) async =>
    !somethingTyped ||
    await confirmDialog(context,
        title: 'Leave without saving?',
        message: 'What you typed on this screen is not saved and will be '
            'lost.',
        confirmLabel: 'Leave');

/// A window in which something is typed (owner, 23 Dec: one goes back to the
/// Posting Center from every window, and what is typed is not lost unasked).
///
/// Its cross, its Cancel and the way back of a phone all go through
/// `Navigator.maybePop` and end here: with nothing typed the window closes,
/// else it asks first, and while it posts it stays.
class TypedWindow extends StatelessWidget {
  const TypedWindow({
    super.key,
    required this.typed,
    required this.child,
    this.busy = false,
    this.what = 'entry',
    this.saves = false,
  });

  /// Whether something would be lost. Asked when the window is to close: not
  /// every box draws the window anew when it is typed in.
  final bool Function() typed;

  /// Its entry is on the way: a window that closes now looks like one that
  /// posted nothing.
  final bool busy;

  /// What the window makes: `payment`, `invoice`.
  final String what;

  /// It saves a paper, where the others post an entry.
  final bool saves;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
        canPop: false,
        onPopInvokedWithResult: (closed, _) async {
          if (closed || busy) return;
          final navigator = Navigator.of(context);
          if (typed() &&
              !await confirmDialog(context,
                  title: 'Close without ${saves ? 'saving' : 'posting'}?',
                  message: 'This $what is not ${saves ? 'saved' : 'posted'}. '
                      'What you typed will be lost.',
                  cancelLabel: 'Stay here',
                  confirmLabel:
                      'Close without ${saves ? 'saving' : 'posting'}')) {
            return;
          }
          if (context.mounted) navigator.pop();
        },
        child: child,
      );
}
