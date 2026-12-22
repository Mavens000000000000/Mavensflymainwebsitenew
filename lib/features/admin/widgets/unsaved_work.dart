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
