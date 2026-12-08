/// P5 — one door to every procurement setting, and one glossary.
///
/// ── THE PROBLEM THIS SOLVES ────────────────────────────────────────────
///
/// The desk toolbar grew a button per panel: Margins, Vendor pipeline,
/// Sheet codes, Services registry, Pipelines. Seven peers with no
/// grouping, and no way to tell from the outside which one holds the
/// switch you are looking for. "Turn WhatsApp off for hotels" lives in
/// Pipelines; "stop fanning out automatically" lives in Vendor pipeline;
/// "this service is closed" lives in Services registry. Nothing on the
/// screen says so, so the answer was to open all of them in turn.
///
/// This is a hub, not a rewrite. Every panel still owns its own storage
/// and its own dialog — moving settings between documents would risk the
/// live configuration for a cosmetic gain. What changes is that each one
/// now states, in a sentence, WHICH QUESTIONS it answers, so the choice
/// is made before the dialog opens rather than after.
///
/// ── AND THE GLOSSARY ───────────────────────────────────────────────────
///
/// The lifecycle work added a lot of words — Selected, Won, Held, Need
/// Booking, Booking Received, Payment Received, Issued — and words that
/// different people define differently are how a supplier gets told to
/// issue a ticket nobody has paid for. They are defined here once, and
/// `tool/build/check_glossary.mjs` fails the build if a status exists in
/// the backend and not in this list.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/sheets/sheets_sync.dart';
import 'vendor_pipeline_dialogs.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

/// One settings group: what it owns, and what it cannot answer.
class _Group {
  const _Group({
    required this.icon,
    required this.title,
    required this.owns,
    required this.answers,
    required this.open,
  });

  final IconData icon;
  final String title;

  /// One sentence: the boundary of this panel.
  final String owns;

  /// The questions somebody actually arrives with. This is the part
  /// that removes the hunting.
  final List<String> answers;
  final void Function(BuildContext, WidgetRef) open;
}

/// Vendor-facing status vocabulary. Mirrors VENDOR_STATUS in
/// functions/vendor-status.js — guarded by tool/build/check_glossary.mjs,
/// which fails the build if the backend gains a status this list does
/// not define.
const kVendorStatusGlossary = <(String, String)>[
  (
    'AWAITING VENDOR RESPONSE',
    'The request is on their sheet and we are waiting. Nothing is wrong.'
  ),
  (
    'RECEIVED',
    'Their quotation has been pulled onto the desk. They are done for now.'
  ),
  (
    'QUOTATION SELECTED',
    'WE picked their price to quote the customer. Nothing is sold yet — '
        'they hold the rate, and the customer may still say no.'
  ),
  (
    'QUOTATION LOST',
    'We quoted someone else. Said immediately so they release any space '
        'they were holding for us.'
  ),
  (
    'QUOTATION WON — CONFIRMED',
    'The CUSTOMER confirmed. This is a sale and the vendor may act on it. '
        'Never the same thing as Selected.'
  ),
  (
    'NEED BOOKING',
    'The client accepted the price and wants the seat or room HELD before '
        'paying. Reserve it and send back the reference — do not issue.'
  ),
  (
    'BOOKING RECEIVED',
    'Their reservation is filed on our side. They hold it and wait; they '
        'must NOT issue until payment shows on the row.'
  ),
  (
    'PAYMENT RECEIVED — PLEASE ISSUE',
    'The money is in. Issue now, and put the issued document back in the '
        'same booking columns.'
  ),
  ('ISSUED', 'The ticket or voucher is with us. The row is finished.'),
  ('REQUEST CANCELLED', 'Dropped. No action needed from them.'),
];

/// What the CUSTOMER sees. Mirrors CUSTOMER_STATUS in functions/track.js.
/// Deliberately six plain steps: no vendor stage is representable, which
/// is the rule — a customer must never learn there are vendors at all.
const kCustomerStatusGlossary = <(String, String)>[
  ('Inquiry Under Review', 'We have it and are reading it.'),
  (
    'Processing Your Request',
    'Everything procurement does, said in one line. Sent to vendors, '
        'waiting, partial replies and quotations received all read as '
        'this — because none of them are the customer\'s business.'
  ),
  ('Quotation Ready', 'A price has been chosen for them.'),
  ('Quotation Sent', 'It has left the building.'),
  ('Awaiting Your Payment', 'The ball is with them.'),
  ('Booking Confirmed', 'It exists. Ticket or voucher issued.'),
  ('Completed', 'Closed after travel.'),
];

final _groups = <_Group>[
  _Group(
    icon: Icons.hub_outlined,
    title: 'Vendor pipeline',
    owns: 'The connection to the supplier sheets, and the master switches '
        'over the whole distribution.',
    answers: [
      'Stop sending anything at all (master switch)',
      'Stop sending automatically — hold every request for a manual Send',
      'How often supplier sheets are read back',
      'The Sheet Gateway URL and shared token',
      'How many suppliers one request may reach',
      'Email the customer when a rate is approved',
      'The unread-quotation WhatsApp chase, and its timer',
      'Quiet hours, and who gets the internal ping',
    ],
    open: (c, r) => showVendorPipelineDialog(
        c, r, r.read(integrationSettingsProvider).value),
  ),
  _Group(
    icon: Icons.category_outlined,
    title: 'Services registry',
    owns: 'Each service on its own terms: what it is called, whether it '
        'is open, and what a request must carry before it may go out.',
    answers: [
      'Close a service without deleting it',
      'Rename what a service is called on documents',
      'The margin % applied to that service',
      'Which fields a request MUST have before it fans out',
      'The reply-by SLA, and the currency',
    ],
    open: (c, r) => showServiceRegistryDialog(c, r),
  ),
  _Group(
    icon: Icons.alt_route,
    title: 'Notification pipelines',
    owns: 'Per service: which CHANNEL fires, and when. The sheet and the '
        'WhatsApp are independent — one off does not turn the other off.',
    answers: [
      'Turn WhatsApp off for one service but keep the sheet',
      'Stop the "quote received" ping for a service',
      'Arm the fast fallback reminder, and set its delay',
      'Auto-send an approved quotation without a desk click',
    ],
    open: (c, r) => showNotificationPipelinesDialog(c, r),
  ),
];

/// The hub itself.
///
/// `onMargins` and `onSheetCodes` are passed in because those two live
/// on the desk's own state — a hub that reached into another widget's
/// privates to open them would be worse than one extra parameter.
Future<void> showProcurementSettings(
  BuildContext deskContext,
  WidgetRef deskRef, {
  required VoidCallback onMargins,
  required VoidCallback onSheetCodes,
}) {
  return showDialog<void>(
    context: deskContext,
    builder: (context) => AlertDialog(
      title: Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: cc.gold100,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Icon(Icons.settings_outlined,
              size: 17, color: cc.gold600),
        ),
        const SizedBox(width: AppSpace.sm),
        const Expanded(
          child: Text('Procurement settings',
              overflow: TextOverflow.ellipsis),
        ),
      ]),
      content: SizedBox(
        width: dialogWidth(context, 620),
        // Clamped to the window: a fixed 560 overflows a short
        // landscape screen once title and actions are added.
        height: (MediaQuery.sizeOf(context).height * 0.72)
            .clamp(320.0, 560.0)
            .toDouble(),
        child: DefaultTabController(
          length: 2,
          child: Column(children: [
            const ConsoleTabBar(tabs: [
              'Where things live',
              'What the words mean',
            ]),
            Expanded(
              child: TabBarView(children: [
                ListView(children: [
                  const SizedBox(height: AppSpace.sm),
                  Text(
                      'Every switch that governs this desk, and which '
                      'panel holds it. Nothing has moved — this only '
                      'says where to look.',
                      style: AppType.bodySmall(
                          color: cc.textSecondary)),
                  const SizedBox(height: AppSpace.md),
                  for (final g in _groups) ...[
                    // The DESK's context and ref, not the dialog's: the
                    // Open button pops this dialog first, and a target
                    // dialog opened on the popped context during its
                    // close animation silently never appears (the
                    // ~150ms race behind "the button does nothing").
                    // onMargins/onSheetCodes already work this way.
                    _groupTile(context, deskContext, deskRef, g),
                    const SizedBox(height: AppSpace.sm),
                  ],
                  _simpleTile(
                    icon: Icons.percent,
                    title: 'Margins',
                    body: 'The default markup applied when a supplier '
                        'rate becomes a customer price. A finance '
                        'decision, read on every comparison here.',
                    onOpen: () {
                      Navigator.pop(context);
                      onMargins();
                    },
                  ),
                  const SizedBox(height: AppSpace.sm),
                  _simpleTile(
                    icon: Icons.key_outlined,
                    title: 'Sheet codes',
                    body: 'Read-only: the Gateway URL and shared token '
                        'every vendor sheet uses, with one-tap copy. '
                        'Changing them is done in Vendor pipeline.',
                    onOpen: () {
                      Navigator.pop(context);
                      onSheetCodes();
                    },
                  ),
                ]),
                ListView(children: [
                  const SizedBox(height: AppSpace.sm),
                  Text(
                      'One definition each, so the desk, the sheet and '
                      'the supplier cannot mean different things by the '
                      'same word.',
                      style: AppType.bodySmall(
                          color: cc.textSecondary)),
                  const SizedBox(height: AppSpace.md),
                  Text('WHAT THE SUPPLIER\'S SHEET SAYS',
                      style: AppType.eyebrow(color: cc.textTertiary).copyWith(fontSize: 10)),
                  const SizedBox(height: 6),
                  for (final (term, meaning) in kVendorStatusGlossary)
                    _term(term, meaning),
                  const SizedBox(height: AppSpace.lg),
                  Text('WHAT THE CUSTOMER SEES',
                      style: AppType.eyebrow(color: cc.textTertiary).copyWith(fontSize: 10)),
                  const SizedBox(height: 6),
                  for (final (term, meaning) in kCustomerStatusGlossary)
                    _term(term, meaning),
                ]),
              ]),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    ),
  );
}

Widget _groupTile(BuildContext context, BuildContext deskContext,
        WidgetRef deskRef, _Group g) =>
    Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.paper,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: cc.gold100,
              borderRadius: BorderRadius.circular(AppRadius.xs),
            ),
            child: Icon(g.icon, size: 16, color: cc.gold600),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
              child: Text(g.title,
                  style: AppType.h3().copyWith(fontSize: 13.5))),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: cc.ink800,
                visualDensity: VisualDensity.compact),
            onPressed: () {
              Navigator.pop(context);
              g.open(deskContext, deskRef);
            },
            child: const Text('Open', style: TextStyle(fontSize: 12)),
          ),
        ]),
        const SizedBox(height: 6),
        Text(g.owns, style: AppType.bodySmall()),
        const SizedBox(height: 8),
        for (final a in g.answers)
          Padding(
            padding: const EdgeInsets.only(bottom: 2, left: 2),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('· '),
              Expanded(
                  child: Text(a,
                      style: AppType.bodySmall(color: cc.textSecondary)
                          .copyWith(fontSize: 11.5))),
            ]),
          ),
      ]),
    );

Widget _simpleTile({
  required IconData icon,
  required String title,
  required String body,
  required VoidCallback onOpen,
}) =>
    Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.paper,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: cc.gold100,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Icon(icon, size: 16, color: cc.gold600),
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: AppType.h3().copyWith(fontSize: 13.5)),
            const SizedBox(height: 4),
            Text(body, style: AppType.bodySmall()),
          ]),
        ),
        const SizedBox(width: 8),
        // One "Open" grammar for the whole hub — the simple tiles
        // used an outlined button where the group tiles used the
        // navy filled one, for the identical action.
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: cc.ink800,
              visualDensity: VisualDensity.compact),
          onPressed: onOpen,
          child: const Text('Open', style: TextStyle(fontSize: 12)),
        ),
      ]),
    );

Widget _term(String term, String meaning) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(term,
            style: AppType.bodySmall()
                .copyWith(fontWeight: FontWeight.w800, fontSize: 12)),
        Text(meaning,
            style: AppType.bodySmall(color: cc.textSecondary)
                .copyWith(fontSize: 11.5, height: 1.45)),
      ]),
    );
