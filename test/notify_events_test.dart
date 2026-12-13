// The console's half of the notification catalogue.
//
// The server decides who is told; this copy exists so the admin matrix
// and a person's own preferences can be drawn without a round trip. The
// only thing that matters here is that the SCREEN and the SERVER answer
// the same question the same way — a checkbox that promises something
// the server will not do is worse than no checkbox.
//
// (The two catalogues are pinned id-by-id against notify-events.js by
// tool/rules/notifyevents.test.mjs; these are the Dart-side rules.)
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/notify_events.dart';

void main() {
  group('the catalogue holds together', () {
    test('every id is unique and every event has a home', () {
      final ids = kNotifyEvents.map((e) => e.id).toList();
      expect(ids.length, ids.toSet().length);
      for (final e in kNotifyEvents) {
        expect(e.label.trim(), isNotEmpty, reason: e.id);
        expect(e.group.trim(), isNotEmpty, reason: e.id);
        expect(kNotifyPriorities, contains(e.priority), reason: e.id);
        expect(kNotifyAudienceLabels.containsKey(e.audience), isTrue,
            reason: '${e.id}: ${e.audience}');
        expect(e.channels, contains('inApp'),
            reason: '${e.id} could be dropped entirely');
      }
    });

    test('the groups cover every event exactly once', () {
      final grouped =
          notifyEventGroups().expand((g) => g.events).toList();
      expect(grouped.length, kNotifyEvents.length);
      expect(grouped.map((e) => e.id).toSet().length, grouped.length);
    });

    test('a lookup refuses rather than guessing', () {
      expect(notifyEventById('booking.deadline'), isNotNull);
      expect(notifyEventById('nope'), isNull);
      expect(notifyEventById(''), isNull);
    });
  });

  group('the admin is the upper bound, the user is a filter', () {
    test('in-app can never be switched off, by anybody', () {
      for (final e in kNotifyEvents) {
        expect(
            notifyChannelLive(e.id, 'inApp', matrix: {
              'events': {e.id: {'enabled': false, 'inApp': false}},
            }, user: {
              'events': {e.id: {'inApp': false}},
            }),
            isTrue,
            reason: '${e.id}: the bell is the record');
      }
    });

    test('a user may take a channel away', () {
      expect(notifyChannelLive('lead.new', 'whatsapp'), isTrue);
      expect(
          notifyChannelLive('lead.new', 'whatsapp', user: {
            'events': {'lead.new': {'whatsapp': false}},
          }),
          isFalse);
    });

    test('a user may NOT put back one the admin removed', () {
      expect(
          notifyChannelLive('lead.new', 'whatsapp', matrix: {
            'events': {'lead.new': {'whatsapp': false}},
          }, user: {
            'events': {'lead.new': {'whatsapp': true}},
          }),
          isFalse,
          reason: 'this is the rule the brief states outright');
    });

    test('an admin may switch ON a channel the catalogue left off', () {
      expect(notifyChannelLive('lead.status', 'whatsapp'), isFalse);
      expect(
          notifyChannelLive('lead.status', 'whatsapp', matrix: {
            'events': {'lead.status': {'whatsapp': true}},
          }),
          isTrue);
    });

    test('a disabled event keeps only the bell', () {
      final matrix = {
        'events': {'lead.new': {'enabled': false}},
      };
      expect(notifyChannelLive('lead.new', 'inApp', matrix: matrix), isTrue);
      expect(
          notifyChannelLive('lead.new', 'whatsapp', matrix: matrix), isFalse);
      expect(notifyChannelLive('lead.new', 'push', matrix: matrix), isFalse);
    });

    test('the global kill switches reach every event', () {
      for (final e in kNotifyEvents) {
        expect(
            notifyChannelLive(e.id, 'whatsapp',
                matrix: {'whatsappEnabled': false}),
            isFalse,
            reason: e.id);
        expect(
            notifyChannelLive(e.id, 'push', matrix: {'pushEnabled': false}),
            isFalse,
            reason: e.id);
      }
    });

    test('an unknown event answers in-app and nothing else', () {
      expect(notifyChannelLive('made.up', 'inApp'), isTrue);
      expect(notifyChannelLive('made.up', 'whatsapp'), isFalse);
    });
  });

  group('priority', () {
    test('comes from the catalogue', () {
      expect(notifyPriority('booking.deadline'), 'urgent');
      expect(notifyPriority('lead.status'), 'low');
    });

    test('an admin may raise it, and a typo may not lower it', () {
      expect(
          notifyPriority('lead.status', matrix: {
            'events': {'lead.status': {'priority': 'urgent'}},
          }),
          'urgent');
      expect(
          notifyPriority('lead.status', matrix: {
            'events': {'lead.status': {'priority': 'URGENT!!'}},
          }),
          'low');
    });
  });

  group('the screens do what they say', () {
    final panel =
        File('lib/features/admin/admin_notify_matrix.dart')
            .readAsStringSync();

    test('both panels answer through the shared rule', () {
      // Two implementations of "is this channel live" is how the admin
      // screen and the staff screen come to disagree.
      expect('notifyChannelLive('.allMatches(panel).length,
          greaterThanOrEqualTo(3));
      expect(panel.contains('resolveChannels'), isFalse,
          reason: 'that is the server function, not this one');
    });

    test('a staff member cannot tick what the admin untick ed', () {
      expect(
          panel.contains(
              'onChanged: notifyChannelLive(e.id, ch, matrix: matrix)'),
          isTrue,
          reason: 'the box is disabled, not merely ignored on save');
    });

    test('in-app is not offered as a choice on either screen', () {
      expect(panel.contains("ch == 'inApp' || !enabled"), isTrue);
      // Email joined the per-person list in the 2026-12-07 audit
      // (the server already honoured a personal email opt-out;
      // the dialog offered no way to set one). In-app stays
      // unoffered — that is what this test guards.
      expect(
          panel.contains(
              "for (final ch in ['whatsapp', 'push', 'email'])"),
          isTrue);
    });

    test('an unverified number is said out loud, not silently ignored',
        () {
      expect(panel.contains('not verified'), isTrue);
    });

    test('it is reachable from the console', () {
      final settings = File('lib/features/admin/admin_settings.dart')
          .readAsStringSync();
      final dash = File('lib/features/admin/admin_dashboard.dart')
          .readAsStringSync();
      expect(settings.contains('showNotifyMatrix(context)'), isTrue);
      expect(dash.contains('showMyNotifications(context)'), isTrue);
    });
  });

  group('the callers name their event', () {
    test('every client pushNotification carries one', () {
      // The legacy `type` word still works, but a new caller that does
      // not name its event gets the generic policy — which for most of
      // them means in-app only, silently.
      for (final path in [
        'lib/features/admin/admin_providers.dart',
        'lib/data/sheets/sheets_sync.dart',
      ]) {
        final src = File(path).readAsStringSync();
        final calls = 'pushNotification('.allMatches(src).length;
        final events = "event: '".allMatches(src).length;
        expect(events, greaterThanOrEqualTo(calls),
            reason: '$path has $calls calls and $events events');
      }
    });

    test('and every named event is a real one', () {
      for (final path in [
        'lib/features/admin/admin_providers.dart',
        'lib/data/sheets/sheets_sync.dart',
      ]) {
        final src = File(path).readAsStringSync();
        for (final m in RegExp(r"event: '([a-z.]+)'").allMatches(src)) {
          expect(notifyEventById(m.group(1)!), isNotNull,
              reason: '$path names ${m.group(1)}');
        }
      }
    });
  });

  group('the notification centre is a way in, not a note', () {
    final dash = File('lib/features/admin/admin_dashboard.dart')
        .readAsStringSync();

    test('it can filter to what is still outstanding', () {
      expect(dash.contains('_unreadOnly'), isTrue);
      expect(dash.contains('Nothing matches that filter.'), isTrue,
          reason: 'an empty filtered list must not read as an empty '
              'inbox');
    });

    test('only the loud ones are labelled', () {
      // A badge on every row is a badge nobody reads.
      expect(dash.contains('if (loud && unread)'), isTrue);
    });

    test('a booking notification opens the booking', () {
      expect(dash.contains('showBookingDetail(context, opens)'), isTrue);
      expect(dash.contains("const prefix = 'confirmedBookings/'"), isTrue);
    });

    test('and one with nothing to open does not promise a tap', () {
      expect(
          dash.contains("if (opens.isNotEmpty || "
              "n.refPath == 'reports/uncosted')\n              'tap to open'"),
          isTrue);
    });

    test('a pre-catalogue notification still renders', () {
      // Documents written before `event` existed carry only `type`.
      expect(dash.contains("_ => switch (n.type) {"), isTrue,
          reason: 'the old icons are the fallback, not a dead branch');
    });
  });

  group('email is the fourth channel', () {
    test('and it is off by default on every event', () {
      expect(kNotifyChannels, contains('email'));
      for (final e in kNotifyEvents) {
        expect(notifyChannelLive(e.id, 'email'), isFalse, reason: e.id);
      }
    });

    test('an admin can switch it on per event', () {
      expect(
          notifyChannelLive('booking.cancelled', 'email', matrix: {
            'events': {'booking.cancelled': {'email': true}},
          }),
          isTrue);
    });

    test('and a user can still turn it off for themselves', () {
      expect(
          notifyChannelLive('booking.cancelled', 'email', matrix: {
            'events': {'booking.cancelled': {'email': true}},
          }, user: {
            'events': {'booking.cancelled': {'email': false}},
          }),
          isFalse);
    });
  });
}
