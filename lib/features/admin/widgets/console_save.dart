/// An awaited write with plain words (D2 §3.17's guarded action, for a
/// write that runs INSIDE a dialog or a panel, where `runGuarded`'s
/// snackbar is the wrong place). Batch S2; reused by S3 and S4.
///
/// The write is the screen's own repository call, unchanged. What this
/// adds is the answer: null when it landed, otherwise what to say, in
/// words that never print an exception (D2 §3.6, §3.17).
library;

import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';

/// How long a write may go unanswered before the screen unlocks. A
/// Firestore web write waits for the server, so offline a busy Save
/// would otherwise lock the dialog for ever. The write is not cancelled:
/// it may still land when the connection returns, and the words say so.
const kWriteAnswerWait = Duration(seconds: 20);

/// `runGuarded`'s sentence (admin_ui.dart), word for word, so a refusal
/// reads the same in a toast and inside a dialog.
const kNoPermission =
    'Your account does not have permission for this action. '
    'Ask an admin to grant it under User Management.';

/// What went wrong with a write, in plain words.
class WriteProblem {
  const WriteProblem({required this.noAnswer, required this.reason});

  /// True when the database did not answer in time: the write may still
  /// land later.
  final bool noAnswer;

  /// One or two plain sentences; never an exception's text.
  final String reason;
}

/// Runs [op] and returns null when it landed, otherwise what to say.
Future<WriteProblem?> guardedWrite(Future<void> Function() op,
    {Duration wait = kWriteAnswerWait}) async {
  try {
    await op().timeout(wait);
    return null;
  } on TimeoutException {
    return WriteProblem(
        noAnswer: true,
        reason: 'No answer from the database after ${wait.inSeconds} '
            'seconds. Check your connection; the change may still be '
            'saved when the connection returns.');
  } catch (e) {
    return WriteProblem(noAnswer: false, reason: writeProblemReason(e));
  }
}

/// The reason for a failed write: the permission sentence, the
/// database's own code, or a plain fallback. The code is read from the
/// exception first; matching the text is only the fallback.
String writeProblemReason(Object e) {
  final code = e is FirebaseException ? e.code : null;
  if (code == 'permission-denied' ||
      (code == null && e.toString().contains('permission-denied'))) {
    return kNoPermission;
  }
  if (code != null && code.isNotEmpty) {
    return 'The database answered "$code".';
  }
  return 'Something went wrong on this screen. Try again; if it repeats, '
      'tell an admin.';
}

/// How a status line reads.
enum SaveTone { working, done, problem }

/// One status line: "Saving …", "… saved", or the problem.
class SaveLine {
  const SaveLine(this.text, this.tone);
  final String text;
  final SaveTone tone;
}

/// Draws a [SaveLine] in the console's existing alert style; nothing when
/// [line] is null.
class SaveStatusLine extends StatelessWidget {
  const SaveStatusLine(this.line, {super.key});
  final SaveLine? line;

  @override
  Widget build(BuildContext context) {
    final l = line;
    if (l == null) return const SizedBox.shrink();
    final colour = switch (l.tone) {
      SaveTone.working => cc.textSecondary,
      SaveTone.done => cc.success,
      SaveTone.problem => cc.error,
    };
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (l.tone != SaveTone.working) ...[
          Icon(
              l.tone == SaveTone.done
                  ? Icons.check_circle_outline
                  : Icons.error_outline,
              size: 15,
              color: colour),
          const SizedBox(width: 6),
        ],
        Expanded(child: Text(l.text, style: AppType.bodySmall(color: colour))),
      ]),
    );
  }
}
