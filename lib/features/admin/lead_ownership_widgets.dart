/// The ownership side of a lead: the dashboard counters, the claim
/// dialog, the owner's actions, a manager's reassignment and the team
/// performance report.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/lead_ownership.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';

Color leadStageColor(LeadStage s) => switch (s) {
      LeadStage.available => StatusTone.waiting,
      LeadStage.released => StatusTone.waiting,
      LeadStage.claimed => StatusTone.working,
      LeadStage.inProgress => StatusTone.working,
      LeadStage.followUp => StatusTone.needsReview,
      LeadStage.converted => StatusTone.good,
      LeadStage.lost => StatusTone.bad,
      LeadStage.closed => StatusTone.bad,
    }
        .color;

/// May [me] work this lead (log contact, follow up, close, release)?
bool canWorkLead(StaffMember? me, Lead lead) =>
    me != null && (isLeadManager(me) || lead.heldBy(me.email));

/// The ten numbers above the leads table. Tapping one filters to it.
class LeadCountsStrip extends StatelessWidget {
  const LeadCountsStrip(
      {super.key, required this.counts, required this.manager, this.onPick});

  final LeadCounts counts;
  final bool manager;
  final void Function(String key)? onPick;

  @override
  Widget build(BuildContext context) {
    Widget card(String key, String label, num value, {Color? color}) =>
        InkWell(
          key: ValueKey('lead-count-$key'),
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onPick == null ? null : () => onPick!(key),
          child: Container(
            width: 138,
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.smd, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              color: cc.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: cc.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$value',
                    style: AppType.h2(color: color ?? cc.textPrimary).copyWith(
                        fontSize: 22,
                        height: 1.1,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(height: 2),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodySmall(color: cc.textTertiary)
                        .copyWith(fontSize: 11.5)),
              ],
            ),
          ),
        );
    return Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
      card('all', manager ? 'Total leads' : 'Leads I can see', counts.total),
      card('new', 'New / unassigned', counts.fresh, color: cc.gold600),
      card('available', 'Available', counts.available, color: cc.gold600),
      card('assigned', manager ? 'Assigned' : 'My leads', counts.assigned,
          color: cc.ink500),
      card('handling', 'Being handled', counts.handling, color: cc.ink500),
      card('due', 'Follow-ups due', counts.followUpsDue,
          color: StatusTone.needsReview.color),
      card('overdue', 'Overdue', counts.overdue, color: cc.error),
      card('converted', 'Converted', counts.converted, color: cc.success),
      card('lost', 'Lost', counts.lost, color: cc.textTertiary),
      card('closed', 'Closed', counts.closed, color: cc.textTertiary),
    ]);
  }
}

/// An available lead, before anyone holds it: what was asked for, and
/// the button that takes it. The customer's contact details are shown
/// once the lead is claimed. True when this login now holds the lead.
Future<bool> showLeadClaimDialog(
    BuildContext context, WidgetRef ref, Lead lead) async {
  var busy = false;
  final claimed = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Row(children: [
          const Expanded(child: Text('Available lead')),
          StatusPill(lead.stage.label, leadStageColor(lead.stage)),
        ]),
        content: SizedBox(
          width: dialogWidth(context, 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DetailRow('Lead ID',
                  lead.requestRef.isEmpty ? lead.id : lead.requestRef),
              DetailRow('Enquiry', lead.service.isEmpty ? '—' : lead.service),
              DetailRow('Category', serviceCategoryLabel(lead.dept)),
              DetailRow('Source', lead.source),
              DetailRow('Received',
                  lead.createdAt?.toString().substring(0, 16) ?? '—'),
              const SizedBox(height: AppSpace.sm),
              Text(
                  'Claim this lead to see the customer\'s contact details '
                  'and work it. Once claimed it is yours alone: nobody '
                  'else can open it until you release it.',
                  style: AppType.bodySmall(color: cc.textTertiary)),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: busy ? null : () => Navigator.pop(context, false),
              child: const Text('Not now')),
          FilledButton.icon(
            key: const ValueKey('lead-claim'),
            icon: const Icon(Icons.how_to_reg_outlined, size: 18),
            label: Text(busy ? 'Claiming…' : 'Claim lead'),
            onPressed: busy
                ? null
                : () async {
                    setState(() => busy = true);
                    final ok = await runGuarded(context,
                        () => ref.read(leadOwnershipApiProvider).claim(lead),
                        success: 'The lead is yours.');
                    if (!context.mounted) return;
                    if (ok) {
                      Navigator.pop(context, true);
                    } else {
                      setState(() => busy = false);
                    }
                  },
          ),
        ],
      ),
    ),
  );
  return claimed ?? false;
}

Future<String?> _askReason(BuildContext context,
    {required String title, required String label, bool required = true}) {
  final text = TextEditingController();
  String? error;
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: SizedBox(
          width: dialogWidth(context, 420),
          child: TextField(
            key: const ValueKey('lead-reason'),
            controller: text,
            autofocus: true,
            maxLines: 2,
            decoration: InputDecoration(labelText: label, errorText: error),
          ),
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final v = text.text.trim();
              if (required && v.length < 3) {
                setState(() => error = 'Say why, in a few words.');
                return;
              }
              Navigator.pop(context, v);
            },
            child: const Text('Confirm'),
          ),
        ],
      ),
    ),
  );
}

/// Why [s] could not work [leads] once they were theirs, or null. It takes
/// both: Website Leads in the login's own menu, where a lead is found and
/// worked, and the database's leave to change it. A lead given to anybody
/// else would stand in nobody's list but the managers'.
String? cannotHandle(StaffMember s, Iterable<Lead> leads) {
  // Nobody ever saved this login's permissions: its console shows what the
  // department needs, and the database lets it do anything with what it
  // finds there, until User Management gives it the department defaults.
  final neverSaved = !s.permsConfigured && s.perms.isEmpty;
  bool may(String perm) => neverSaved || staffCan(s, perm);
  final opens = staffCan(s, 'crm.view');
  final inquiries = opens && may('crm.edit');
  final bookings = opens && may('bookings.view') && may('bookings.update');
  if (leads.every((l) => l.kind == LeadKind.booking ? bookings : inquiries)) {
    return null;
  }
  return inquiries
      ? 'Cannot handle website bookings'
      : bookings
          ? 'Cannot handle inquiries'
          : 'Cannot handle leads';
}

/// The logins that are switched on, by name, for a window that gives leads
/// to one of them. The list is watched here, by the window itself: one that
/// nobody watches is never loaded, and the window would offer nobody
/// (24 Dec 2026).
class LeadPeople extends ConsumerWidget {
  const LeadPeople({super.key, required this.builder});

  /// Builds the choice from the names. [note] says why they are not there.
  final Widget Function(
      BuildContext context, List<StaffMember> people, Widget? note) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staff = ref.watch(staffListProvider);
    final me = ref.watch(staffSelfProvider).value?.email;
    final people = [
      for (final s in staff.value ?? const <StaffMember>[])
        if (s.enabled) s,
    ]..sort((a, b) =>
        staffShown(a).toLowerCase().compareTo(staffShown(b).toLowerCase()));
    // Until the server answers, the database library gives what the page
    // already holds: nobody, or only the one who looks. Without a connection
    // it stays at that, and the window offered nothing but "Unassign".
    final note = staff.hasError && !staff.hasValue
        ? 'The names could not be read. ${failureText(staff.error!)}'
        : people.every((s) => s.email == me)
            ? 'Loading the names… They appear here by themselves; if they do '
                'not, check the connection.'
            : null;
    return builder(
        context,
        people,
        note == null
            ? null
            : Text(note, style: AppType.bodySmall(color: cc.textTertiary)));
  }
}

/// One person in a list of names: name and department, and under them in
/// grey why a lead cannot go to them.
class _PersonLine extends StatelessWidget {
  const _PersonLine(this.person, this.why);
  final StaffMember person;
  final String? why;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.xs2),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_nameAndDepartment(person),
                  style:
                      why == null ? null : TextStyle(color: cc.textTertiary)),
              if (why != null)
                Text(why!, style: AppType.bodySmall(color: cc.textTertiary)),
            ]),
      );
}

String _nameAndDepartment(StaffMember s) =>
    '${staffShown(s)} · ${s.department.label}';

/// How a colleague reads in a list of names.
String staffShown(StaffMember s) => s.name.isEmpty ? s.email : s.name;

/// Who holds the lead, and the ownership actions this login has on it.
/// [onChanged] runs after one of them succeeded (the dialog closes: the
/// lead may no longer be this login's to read).
class LeadOwnershipBar extends ConsumerWidget {
  const LeadOwnershipBar(
      {super.key, required this.lead, required this.onChanged});

  final Lead lead;
  final VoidCallback onChanged;

  Future<void> _reassign(BuildContext context, WidgetRef ref) async {
    String? to;
    final reason = TextEditingController();
    String? error;
    final chosen = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Reassign lead'),
          content: SingleChildScrollView(child: SizedBox(
            width: dialogWidth(context, 440),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (lead.owner.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.sm),
                    child: Text(
                        'Now with ${lead.ownerName}. They lose access '
                        'the moment this is confirmed; the history stays.',
                        style: AppType.bodySmall(color: cc.textTertiary)),
                  ),
                ),
              LeadPeople(
                builder: (context, people, note) {
                  final others = [
                    for (final s in people)
                      if (s.email.toLowerCase() != lead.owner)
                        (who: s, why: cannotHandle(s, [lead])),
                  ];
                  // Switched off while this window is open: the choice goes
                  // with the name. The box would show another name than the
                  // one that is sent.
                  if (!others.any((o) => o.who.email == to && o.why == null)) {
                    to = null;
                  }
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropdownButtonFormField<String>(
                          key: const ValueKey('lead-reassign-to'),
                          initialValue: to,
                          isExpanded: true,
                          // Null: a line of the list is as tall as it needs,
                          // and the reason in grey can be read on a phone.
                          itemHeight: null,
                          decoration:
                              const InputDecoration(labelText: 'Give it to'),
                          selectedItemBuilder: (_) => [
                            for (final o in others)
                              Text(_nameAndDepartment(o.who),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                          ],
                          items: [
                            for (final o in others)
                              DropdownMenuItem(
                                  value: o.who.email,
                                  enabled: o.why == null,
                                  child: _PersonLine(o.who, o.why)),
                          ],
                          onChanged: (v) => setState(() => to = v),
                        ),
                        if (note != null)
                          Padding(
                              padding: const EdgeInsets.only(top: AppSpace.xs),
                              child: note),
                      ]);
                },
              ),
              const SizedBox(height: AppSpace.md),
              TextField(
                key: const ValueKey('lead-reason'),
                controller: reason,
                maxLines: 2,
                decoration: InputDecoration(
                    labelText: 'Reason for reassigning', errorText: error),
              ),
            ]),
          )),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (to == null || reason.text.trim().length < 3) {
                  setState(() => error = to == null
                      ? 'Choose who takes the lead.'
                      : 'Say why, in a few words.');
                  return;
                }
                Navigator.pop(context, to);
              },
              child: const Text('Reassign'),
            ),
          ],
        ),
      ),
    );
    if (chosen == null || !context.mounted) return;
    final ok = await runGuarded(
        context,
        () => ref
            .read(leadOwnershipApiProvider)
            .reassign(lead, to: chosen, reason: reason.text.trim()),
        success: 'Lead reassigned.');
    if (ok) onChanged();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(staffSelfProvider).value;
    final manager = isLeadManager(me);
    final mine = me != null && lead.heldBy(me.email);
    return Container(
      padding: const EdgeInsets.all(AppSpace.smd),
      decoration: BoxDecoration(
        color: cc.mist,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
      ),
      child: Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StatusPill(lead.stage.label, leadStageColor(lead.stage)),
          Text(
              lead.owner.isEmpty
                  ? 'Nobody holds this lead'
                  : mine
                      ? 'You hold this lead'
                      : 'Held by ${lead.ownerName}',
              style: AppType.body(color: cc.textPrimary)
                  .copyWith(fontWeight: FontWeight.w600)),
          if (lead.resubmitCount > 0)
            StatusPill('sent ${lead.resubmitCount + 1}×', cc.ink500),
          if (lead.isAvailable)
            FilledButton.icon(
              key: const ValueKey('lead-claim'),
              icon: const Icon(Icons.how_to_reg_outlined, size: 16),
              label: const Text('Claim lead'),
              onPressed: () async {
                final ok = await runGuarded(context,
                    () => ref.read(leadOwnershipApiProvider).claim(lead),
                    success: 'The lead is yours.');
                if (ok) onChanged();
              },
            ),
          if (lead.owner.isNotEmpty && lead.isOpen && (mine || manager))
            OutlinedButton.icon(
              key: const ValueKey('lead-release'),
              icon: const Icon(Icons.lock_open_outlined, size: 16),
              label: const Text('Release lead'),
              onPressed: () async {
                final reason = await _askReason(context,
                    title: 'Release this lead?',
                    label: 'Reason (optional)',
                    required: false);
                if (reason == null || !context.mounted) return;
                final ok = await runGuarded(
                    context,
                    () => ref
                        .read(leadOwnershipApiProvider)
                        .release(lead, reason: reason),
                    success: 'Lead released. It is available again.');
                if (ok) onChanged();
              },
            ),
          if (manager)
            OutlinedButton.icon(
              key: const ValueKey('lead-reassign'),
              icon: const Icon(Icons.swap_horiz, size: 16),
              label: Text(lead.owner.isEmpty ? 'Assign' : 'Reassign'),
              onPressed: () => _reassign(context, ref),
            ),
        ],
      ),
    );
  }
}

/// What the holder records as the lead is worked: a call, a WhatsApp,
/// an email, a finished follow-up, and the two ways it ends unsold.
class LeadWorkBar extends ConsumerWidget {
  const LeadWorkBar({super.key, required this.lead, required this.onClosed});

  final Lead lead;
  final VoidCallback onClosed;

  Future<void> _log(BuildContext context, WidgetRef ref, String kind,
      String title) async {
    final text = await _askReason(context,
        title: title, label: 'What was said or agreed');
    if (text == null || !context.mounted) return;
    await runGuarded(
        context,
        () => ref
            .read(adminRepoProvider)
            .logLeadInteraction(lead, kind, text),
        success: 'Recorded on the lead.');
  }

  Future<void> _close(BuildContext context, WidgetRef ref,
      {required bool lost}) async {
    final reason = await _askReason(context,
        title: lost ? 'Mark this lead lost?' : 'Close this lead?',
        label: lost ? 'Why was it lost' : 'Why is it being closed');
    if (reason == null || !context.mounted) return;
    final ok = await runGuarded(
        context,
        () => ref
            .read(adminRepoProvider)
            .closeLead(lead, lost: lost, reason: reason),
        success: lost ? 'Lead marked lost.' : 'Lead closed.');
    if (ok) onClosed();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget b(String key, IconData icon, String label, VoidCallback onTap) =>
        OutlinedButton.icon(
            key: ValueKey('lead-$key'),
            icon: Icon(icon, size: 16),
            label: Text(label),
            onPressed: onTap);
    return Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
      b('call', Icons.call_outlined, 'Log call',
          () => _log(context, ref, 'call', 'Log a call')),
      b('whatsapp', Icons.chat_outlined, 'Log WhatsApp',
          () => _log(context, ref, 'whatsapp', 'Log a WhatsApp message')),
      b('email', Icons.mail_outline, 'Log email',
          () => _log(context, ref, 'email', 'Log an email')),
      if (lead.followUpAt != null && lead.isOpen)
        b('followup-done', Icons.task_alt, 'Follow-up done', () async {
          await runGuarded(context,
              () => ref.read(adminRepoProvider).completeFollowUp(lead),
              success: 'Follow-up completed.');
        }),
      if (lead.isOpen) ...[
        b('lost', Icons.thumb_down_alt_outlined, 'Mark lost',
            () => _close(context, ref, lost: true)),
        b('close', Icons.block_outlined, 'Close lead',
            () => _close(context, ref, lost: false)),
      ],
    ]);
  }
}

IconData leadNoteIcon(String kind) => switch (kind) {
      'call' => Icons.call_outlined,
      'whatsapp' => Icons.chat_outlined,
      'email' => Icons.mail_outline,
      'followup' => Icons.task_alt,
      'claim' => Icons.how_to_reg_outlined,
      'release' => Icons.lock_open_outlined,
      'reassign' => Icons.swap_horiz,
      'lost' => Icons.thumb_down_alt_outlined,
      'closed' => Icons.block_outlined,
      'resubmit' => Icons.replay_outlined,
      _ => Icons.history_outlined,
    };

/// Team performance, from the leads this manager has loaded.
Future<void> showLeadPerformance(BuildContext context, List<Lead> leads) {
  final rows = leadPerformance(leads);
  String pct(double v) => '${v.toStringAsFixed(v >= 10 ? 0 : 1)}%';
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Team performance'),
      content: SizedBox(
        width: dialogWidth(context, 900),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                  'From the ${leads.length} leads loaded. '
                  '"Load older leads" on the list reaches further back.',
                  style: AppType.bodySmall(color: cc.textTertiary)),
              const SizedBox(height: AppSpace.sm),
              if (rows.isEmpty)
                Text('No lead has an owner yet.',
                    style: AppType.body(color: cc.textTertiary))
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columnSpacing: 22,
                    columns: const [
                      DataColumn(label: Text('Employee')),
                      DataColumn(label: Text('Received'), numeric: true),
                      DataColumn(label: Text('Claimed'), numeric: true),
                      DataColumn(label: Text('Contacted'), numeric: true),
                      DataColumn(label: Text('Follow-ups'), numeric: true),
                      DataColumn(label: Text('Converted'), numeric: true),
                      DataColumn(label: Text('Conversion'), numeric: true),
                      DataColumn(label: Text('Lost'), numeric: true),
                      DataColumn(label: Text('Avg response'), numeric: true),
                    ],
                    rows: [
                      for (final p in rows)
                        DataRow(cells: [
                          DataCell(Text(p.name)),
                          DataCell(Text('${p.received}')),
                          DataCell(Text('${p.claimed}')),
                          DataCell(Text('${p.contacted}')),
                          DataCell(Text('${p.followUpsDone}')),
                          DataCell(Text('${p.converted}')),
                          DataCell(Text(pct(p.conversionPct))),
                          DataCell(Text('${p.lost}')),
                          DataCell(Text(durationLabel(p.averageResponse))),
                        ]),
                    ],
                  ),
                ),
            ],
          ),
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

/// `settings/leadLock`: whether the staff app before 1.4, which lists a
/// whole department's leads, is still let through.
final leadLockLegacyProvider = StreamProvider<bool>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(false);
  return FirebaseFirestore.instance
      .collection('settings')
      .doc('leadLock')
      .snapshots()
      .map((d) => d.data()?['legacyLists'] == true);
});

/// The CEO's switch for it, in Settings.
class LeadLockCard extends ConsumerWidget {
  const LeadLockCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(leadLockLegacyProvider).value ?? false;
    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
      ),
      // The switch paints its press on the nearest Material; without
      // this one the card's own white hid it (the same fault the shared
      // panel had, fixed there on 22 Dec).
      child: Material(
        type: MaterialType.transparency,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Lead privacy', style: AppType.h3()),
          const SizedBox(height: AppSpace.xs),
          Text(
              'A claimed lead is open to the employee who holds it, the '
              'lead managers and nobody else. The mobile staff app before '
              'version 1.4 asks for a whole department\'s leads at once, '
              'which this refuses. Turn the switch on only while those '
              'phones are being updated: while it is on, a department can '
              'read the leads its colleagues hold.',
              style: AppType.bodySmall(color: cc.textTertiary)),
          SwitchListTile(
            key: const ValueKey('lead-lock-legacy'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Allow the older staff app to list '
                'department leads'),
            subtitle: Text(on
                ? 'ON — claimed leads are readable by their department.'
                : 'OFF — claimed leads are private.'),
            value: on,
            onChanged: (v) => runGuarded(
                context,
                () => FirebaseFirestore.instance
                        .collection('settings')
                        .doc('leadLock')
                        .set({
                      'legacyLists': v,
                      'updatedAt': DateTime.now().toUtc().toIso8601String(),
                      'updatedBy':
                          ref.read(staffSelfProvider).value?.email ?? '',
                    }, SetOptions(merge: true)),
                success: v
                    ? 'Older staff app allowed.'
                    : 'Claimed leads are private.'),
          ),
        ]),
      ),
    );
  }
}
