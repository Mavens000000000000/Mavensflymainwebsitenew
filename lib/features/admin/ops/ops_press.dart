/// Running a board press with honest feedback (design 2.6, 4.3.6).
library;

import 'package:flutter/material.dart';

import '../widgets/admin_ui.dart';
import 'ops_model.dart';

/// The wording of a refused write on the boards: the CRM's, naming the
/// permission the press needs.
const kOpsDeniedText = 'Your account cannot change bookings '
    '("bookings.update"). Ask an admin to grant it under User Management.';

/// Runs [op] through [runGuarded], plus the conflict as a plain message.
///
/// A refusal ([OpsConflict]) shows its own words in a plain snackbar; a
/// `permission-denied` failure shows [denied] (default [kOpsDeniedText];
/// the saved drivers pass their own sentence, S21); any other failure
/// shows `runGuarded`'s red `Failed: <error>` with the original error.
/// [success] shows only when the write landed. Returns true only then.
///
/// The `on OpsConflict` clause works on the web because the writer raises
/// it only after the transaction has returned (3.9.2).
Future<bool> runBoardPress(BuildContext context, Future<void> Function() op,
    {required String success, String? denied}) async {
  OpsConflict? conflict;
  // L12: captured before the write, so the result shows even when the
  // dialog that pressed is closed meanwhile.
  final messenger = ScaffoldMessenger.of(context);
  final ok = await runGuarded(
    context,
    messenger: messenger,
    () async {
      try {
        await op();
      } on OpsConflict catch (e) {
        conflict = e;
      }
    },
    denied: denied ?? kOpsDeniedText,
  );
  if (!ok) return false;
  final refused = conflict;
  messenger.showSnackBar(SnackBar(content: Text(refused?.message ?? success)));
  return refused == null;
}
