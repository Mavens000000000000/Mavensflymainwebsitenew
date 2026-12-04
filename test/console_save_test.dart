/// Console redesign batch S2 — the awaited write with plain words
/// (D2 §3.17), shared by the booking and enquiry repairs and reused by
/// S3 and S4.
library;

import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/widgets/console_save.dart';

void main() {
  group('guardedWrite says what happened, never the exception', () {
    test('a write that lands gives no problem', () async {
      var ran = 0;
      expect(await guardedWrite(() async => ran++), isNull);
      expect(ran, 1);
    });

    test('a refusal (FirebaseException code) gives the permission sentence',
        () async {
      final p = await guardedWrite(() async => throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
          message: 'Missing or insufficient permissions.'));
      expect(p, isNotNull);
      expect(p!.noAnswer, isFalse);
      expect(p.reason, kNoPermission);
    });

    test('a refusal seen only in the text still reads as one', () async {
      final p = await guardedWrite(() async =>
          throw Exception('[cloud_firestore/permission-denied] nope'));
      expect(p!.reason, kNoPermission);
    });

    test('another database code is named as received', () async {
      final p = await guardedWrite(() async => throw FirebaseException(
          plugin: 'cloud_firestore', code: 'unavailable'));
      expect(p!.reason, 'The database answered "unavailable".');
    });

    test('anything else: plain words, no type name, no message', () async {
      final p =
          await guardedWrite(() async => throw StateError('internal detail'));
      expect(p!.reason,
          'Something went wrong on this screen. Try again; if it repeats, '
          'tell an admin.');
      expect(p.reason.contains('StateError'), isFalse);
      expect(p.reason.contains('internal detail'), isFalse);
    });

    testWidgets('no answer in time unlocks with "may still be saved"',
        (t) async {
      final never = Completer<void>();
      WriteProblem? p;
      var done = false;
      unawaited(guardedWrite(() => never.future).then((v) {
        p = v;
        done = true;
      }));
      await t.pump(const Duration(seconds: 19));
      expect(done, isFalse);
      await t.pump(const Duration(seconds: 2));
      expect(done, isTrue);
      expect(p!.noAnswer, isTrue);
      expect(p!.reason,
          'No answer from the database after 20 seconds. Check your '
          'connection; the change may still be saved when the connection '
          'returns.');
    });
  });

  test('the permission sentence is runGuarded\'s, word for word (pinned)',
      () {
    // Nothing pinned this sentence before batch S2. It is now said in two
    // places, so both are held to the same words.
    expect(
        kNoPermission,
        'Your account does not have permission for this action. Ask an '
        'admin to grant it under User Management.');
    final ui = File('lib/features/admin/widgets/admin_ui.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r"'\s*\n\s*'"), '');
    expect(ui.contains(kNoPermission), isTrue);
  });

  testWidgets('SaveStatusLine draws the three tones and nothing for null',
      (t) async {
    Future<void> show(SaveLine? l) => t.pumpWidget(
        MaterialApp(home: Scaffold(body: SaveStatusLine(l))));
    await show(null);
    expect(find.byType(Text), findsNothing);
    await show(const SaveLine('Saving department…', SaveTone.working));
    expect(find.text('Saving department…'), findsOneWidget);
    expect(find.byType(Icon), findsNothing);
    await show(const SaveLine('Department saved: Visas.', SaveTone.done));
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
    await show(const SaveLine('Department change not confirmed.',
        SaveTone.problem));
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });
}
