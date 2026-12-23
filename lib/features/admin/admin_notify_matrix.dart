/// WHO IS TOLD WHAT — the owner's matrix, and each person's own filter.
///
/// ── TWO SCREENS, ONE RULE ──────────────────────────────────────────────
///
/// The admin matrix is an UPPER BOUND: it says which channels an event
/// may ever use. A member of staff can then switch a channel off for
/// themselves inside that — and can never switch one back on that the
/// owner disabled. Both panels are drawn from the same catalogue and
/// answer through the same [notifyChannelLive], so the screen cannot
/// promise something the server will not do.
///
/// In-app is not switchable anywhere. The notification centre is the
/// record, and a system where an event can be dropped entirely cannot
/// answer "was I told?".
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/notify_events.dart';
import '../../data/notifications.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';

Color notifyPriorityColour(String p) => switch (p) {
      'urgent' => cc.error,
      'high' => cc.gold700,
      'normal' => cc.ink500,
      _ => cc.textTertiary,
    };

Future<void> showNotifyMatrix(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => const _NotifyMatrixDialog(),
    );

class _NotifyMatrixDialog extends ConsumerStatefulWidget {
  const _NotifyMatrixDialog();
  @override
  ConsumerState<_NotifyMatrixDialog> createState() =>
      _NotifyMatrixDialogState();
}

class _NotifyMatrixDialogState extends ConsumerState<_NotifyMatrixDialog> {
  /// eventId -> {enabled, whatsapp, push, priority}. Only what the owner
  /// has actually touched: an absent entry means "the catalogue's
  /// default", which is what lets a default change later reach
  /// everybody who never overrode it.
  Map<String, Map<String, dynamic>> _events = {};
  bool _loaded = false;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(notificationSettingsProvider).value;
    if (!_loaded && settings != null) {
      _loaded = true;
      final stored = (settings['events'] as Map?) ?? const {};
      _events = {
        for (final e in stored.entries)
          '${e.key}': Map<String, dynamic>.from(e.value as Map? ?? const {}),
      };
    }
    final matrix = {
      'events': _events,
      'whatsappEnabled': settings?['whatsappEnabled'] ?? true,
      'pushEnabled': settings?['pushEnabled'] ?? true,
      // Was missing: notifyChannelLive checks matrix['emailEnabled'],
      // so with the global email switch OFF the Email column still
      // showed every tick as live (az-audit 2026-12-07).
      'emailEnabled': settings?['emailEnabled'] ?? true,
    };
    final waOff = settings?['whatsappEnabled'] == false;
    final pushOff = settings?['pushEnabled'] == false;
    final emailOff = settings?['emailEnabled'] == false;

    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpace.md),
      child: SizedBox(
        width: dialogWidth(context, 900),
        height: MediaQuery.sizeOf(context).height * .86,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.lg, AppSpace.md, AppSpace.sm, 0),
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Notification events', style: AppType.h2Page()),
                    Text(
                        'What the business notifies about, and on which '
                        'channel. Staff can switch a channel off for '
                        'themselves — never back on.',
                        style: AppType.bodySmall(
                            color: cc.textTertiary)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close),
                onPressed:
                    _saving ? null : () => Navigator.of(context).pop(),
              ),
            ]),
          ),
          if (waOff || pushOff || emailOff)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg, AppSpace.sm, AppSpace.lg, 0),
              child: Row(children: [
                Icon(Icons.info_outline,
                    size: 15, color: cc.gold700),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                      '${[
                        if (waOff) 'WhatsApp',
                        if (pushOff) 'Push',
                        if (emailOff) 'Email',
                      ].join(' and ')} '
                      '${(waOff ? 1 : 0) + (pushOff ? 1 : 0) + (emailOff ? 1 : 0) > 1 ? 'are' : 'is'} switched off '
                      'for everything in the settings card above. These '
                      'ticks will take effect when it is switched back '
                      'on.',
                      style: AppType.bodySmall(color: cc.gold700)),
                ),
              ]),
            ),
          const Divider(height: AppSpace.lg),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
              children: [
                for (final g in notifyEventGroups()) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                        4, AppSpace.smd, 4, AppSpace.sm),
                    child: Text(g.group.toUpperCase(),
                        style: AppType.eyebrow(color: cc.textTertiary)),
                  ),
                  for (final e in g.events) _row(e, matrix),
                ],
                const SizedBox(height: AppSpace.md),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: LayoutBuilder(builder: (context, box) {
              final note = Text(
                  '${_events.length} event(s) overridden. Anything not '
                  'touched follows the built-in default, so a future '
                  'change to that default still reaches you.',
                  style: AppType.bodySmall(color: cc.textTertiary));
              // A Wrap: on the narrowest phones the two buttons do
              // not fit one line, and a Row would overflow.
              final buttons = Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpace.sm,
                runSpacing: 4,
                children: [
                  TextButton(
                    onPressed: _events.isEmpty
                        ? null
                        : () => setState(_events.clear),
                    child: const Text('Reset all to defaults'),
                  ),
                  FilledButton.icon(
                    icon: const Icon(Icons.save_outlined, size: 16),
                    label: const Text('Save'),
                    onPressed: _saving ? null : _save,
                  ),
                ],
              );
              // Beside the buttons the sentence needs ~300 px; in a
              // phone-width dialog it was one word a line and the
              // list above it shrank to a few rows.
              if (box.maxWidth >= 560) {
                return Row(children: [
                  Expanded(child: note),
                  const SizedBox(width: AppSpace.sm),
                  buttons,
                ]);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  note,
                  const SizedBox(height: AppSpace.sm),
                  Align(alignment: Alignment.centerRight, child: buttons),
                ],
              );
            }),
          ),
        ]),
      ),
    );
  }

  Widget _row(NotifyEvent e, Map<String, dynamic> matrix) {
    final over = _events[e.id] ?? const {};
    final enabled = over['enabled'] != false;
    final priority = notifyPriority(e.id, matrix: matrix);
    final labelBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(e.label,
            style: AppType.body().copyWith(
                fontSize: 13,
                color:
                    enabled ? cc.textPrimary : cc.textTertiary)),
        Text(
            [
              kNotifyAudienceLabels[e.audience] ?? e.audience,
              if (e.about.isNotEmpty) e.about,
            ].join(' · '),
            // No line cap: this is the only place the description
            // of an event can be read.
            style: AppType.bodySmall(color: cc.textTertiary)
                .copyWith(fontSize: 10.5)),
      ],
    );
    final priorityField = SizedBox(
      width: 108,
      child: DropdownButtonFormField<String>(
        initialValue: priority,
        isDense: true,
        decoration: const InputDecoration(
            isDense: true, border: OutlineInputBorder()),
        items: [
          for (final p in kNotifyPriorities)
            DropdownMenuItem(
              value: p,
              child: Text(p,
                  style: TextStyle(
                      fontSize: 11.5,
                      color: notifyPriorityColour(p))),
            ),
        ],
        onChanged: enabled
            ? (v) => _set(e.id, 'priority', v ?? e.priority)
            : null,
      ),
    );
    final channelToggles = <Widget>[
      for (final ch in kNotifyChannels)
        SizedBox(
          width: 70,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(kNotifyChannelLabels[ch] ?? ch,
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 9.5)),
            Checkbox(
              value: notifyChannelLive(e.id, ch, matrix: matrix),
              // In-app is the record. It is shown so the row reads
              // completely, and it cannot be unticked.
              onChanged: ch == 'inApp' || !enabled
                  ? null
                  : (v) => _set(e.id, ch, v == true),
            ),
          ]),
        ),
      SizedBox(
        width: 74,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('On',
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 9.5)),
          Switch(
            value: enabled,
            activeThumbColor: cc.gold600,
            onChanged: (v) => _set(e.id, 'enabled', v),
          ),
        ]),
      ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: AdminPanel(
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.smd, vertical: 6),
          // The controls are ~470px of fixed width (priority 108 +
          // 4 channels × 70 + On 74): in a phone-width dialog the
          // one-row layout crushed the event label to nothing. Below
          // 640 the label takes the top line and the controls wrap
          // underneath it.
          child: LayoutBuilder(builder: (context, box) {
            if (box.maxWidth >= 640) {
              return Row(children: [
                Expanded(flex: 4, child: labelBlock),
                const SizedBox(width: AppSpace.sm),
                priorityField,
                ...channelToggles,
              ]);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                labelBlock,
                const SizedBox(height: 6),
                Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [priorityField, ...channelToggles],
                ),
              ],
            );
          }),
        ),
      ),
    );
  }

  void _set(String id, String key, Object value) {
    setState(() {
      final next = Map<String, dynamic>.from(_events[id] ?? const {});
      next[key] = value;
      _events[id] = next;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await runGuarded(
      context,
      () => ref.read(adminRepoProvider).saveSettings('notifications', {
        'events': _events,
      }),
      denied: 'Changing notification policy needs settings permission.',
      success: 'Saved. It applies to the next notification sent, '
          'including any still queued.',
    );
    if (mounted) setState(() => _saving = false);
  }
}

// ── The other half: one person's own filter ──────────────────────────

Future<void> showMyNotifications(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => const _MyNotifyDialog(),
    );

class _MyNotifyDialog extends ConsumerStatefulWidget {
  const _MyNotifyDialog();
  @override
  ConsumerState<_MyNotifyDialog> createState() => _MyNotifyDialogState();
}

class _MyNotifyDialogState extends ConsumerState<_MyNotifyDialog> {
  Map<String, Map<String, dynamic>> _mine = {};
  bool _loaded = false;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(staffSelfProvider).value;
    final settings = ref.watch(notificationSettingsProvider).value ?? const {};
    final raw = ref.watch(myNotifyPrefsProvider).value ?? const {};
    if (!_loaded && raw.isNotEmpty) {
      _loaded = true;
      final stored = (raw['events'] as Map?) ?? const {};
      _mine = {
        for (final e in stored.entries)
          '${e.key}': Map<String, dynamic>.from(e.value as Map? ?? const {}),
      };
    }
    final matrix = {
      'events': (settings['events'] as Map?) ?? const {},
      'whatsappEnabled': settings['whatsappEnabled'] ?? true,
      'pushEnabled': settings['pushEnabled'] ?? true,
      // Same omission as the admin matrix: without this the Email
      // column below ignores the global email kill switch.
      'emailEnabled': settings['emailEnabled'] ?? true,
    };
    final verified = me?.phoneVerified ?? false;

    return AlertDialog(
      title: const Text('My notifications'),
      content: SizedBox(
        width: dialogWidth(context, 620),
        height: MediaQuery.sizeOf(context).height * .7,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Text(
              'Switch off what you do not want. You cannot switch on a '
              'channel the admin has disabled — those are shown greyed.',
              style: AppType.bodySmall()),
          const SizedBox(height: 6),
          Row(children: [
            Icon(verified ? Icons.check_circle : Icons.error_outline,
                size: 15,
                color: verified ? cc.success : cc.gold700),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                  verified
                      ? 'WhatsApp goes to ${me?.phone ?? ''} (verified).'
                      : 'Your mobile number is not verified, so you will '
                          'receive no WhatsApp at all. Ask an admin to '
                          'verify it under User Management.',
                  style: AppType.bodySmall(
                      color: verified
                          ? cc.textSecondary
                          : cc.gold700)),
            ),
          ]),
          const Divider(height: AppSpace.lg),
          Expanded(
            child: ListView(children: [
              for (final g in notifyEventGroups()) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, AppSpace.sm, 0, 4),
                  child: Text(g.group.toUpperCase(),
                      style: AppType.eyebrow(color: cc.textTertiary)),
                ),
                for (final e in g.events) _row(e, matrix),
              ],
            ]),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
        FilledButton(
          onPressed: _saving ? null : () => _save(me?.email ?? ''),
          child: const Text('Save'),
        ),
      ],
    );
  }

  Widget _row(NotifyEvent e, Map<String, dynamic> matrix) {
    final user = {'events': _mine};
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: LayoutBuilder(builder: (context, box) {
        final label = Text(e.label,
            style: AppType.bodySmall().copyWith(fontSize: 12.5));
        // Email included: the server honours a per-person email
        // opt-out (its channel resolver checks the person's prefs
        // for every channel), but this dialog offered no way to
        // set one — staff could silence WhatsApp and push, never
        // email (az-audit 2026-12-07).
        Widget cell(String ch) =>
            Row(mainAxisSize: MainAxisSize.min, children: [
              Checkbox(
                value: notifyChannelLive(e.id, ch,
                    matrix: matrix, user: user),
                // Greyed when the admin has it off: the tick is not
                // yours to give, and pretending otherwise is how a
                // person believes they are covered and is not.
                onChanged: notifyChannelLive(e.id, ch, matrix: matrix)
                    ? (v) => setState(() {
                          final next = Map<String, dynamic>.from(
                              _mine[e.id] ?? const {});
                          next[ch] = v == true;
                          _mine[e.id] = next;
                        })
                    : null,
              ),
              Text(kNotifyChannelLabels[ch] ?? ch,
                  style: AppType.bodySmall(color: cc.textTertiary)
                      .copyWith(fontSize: 10.5)),
            ]);
        // A cell is a 48 px checkbox and its word: 52 px hold
        // "WhatsApp", and more when the reader's text is larger. At 84
        // in all every row overflowed by 15 px, and in a phone-width
        // dialog the label was one letter a line, so under 520 the
        // label takes a line and the channels the next.
        if (box.maxWidth >= 520) {
          final word = MediaQuery.textScalerOf(context).scale(52);
          return Row(children: [
            Expanded(child: label),
            for (final ch in ['whatsapp', 'push', 'email'])
              SizedBox(width: 48 + word, child: cell(ch)),
          ]);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label,
            Wrap(spacing: AppSpace.sm, children: [
              for (final ch in ['whatsapp', 'push', 'email']) cell(ch),
            ]),
          ],
        );
      }),
    );
  }

  Future<void> _save(String email) async {
    if (email.isEmpty) {
      // Was a silent return — the button simply looked dead
      // (tiny-things NEW-07).
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Your sign-in has no email address, so there is no '
              'profile to save these preferences to.')));
      return;
    }
    setState(() => _saving = true);
    final saved = await runGuarded(
      context,
      () => FirebaseFirestore.instance.collection('staff').doc(email).set(
          {'notify': {'events': _mine}}, SetOptions(merge: true)),
      denied: 'Your account could not save its own preferences.',
      success: 'Saved.',
    );
    if (mounted) {
      setState(() => _saving = false);
      // The dialog used to close even when the save failed, throwing
      // the toggles away on top of the error (NEW-07). It closes on
      // success only.
      if (saved && context.mounted) Navigator.pop(context);
    }
  }
}

/// The signed-in operator's own notification preferences.
final myNotifyPrefsProvider =
    StreamProvider<Map<String, dynamic>>((ref) {
  final me = ref.watch(staffSelfProvider).value;
  if (me == null || me.email.isEmpty) return Stream.value(const {});
  return FirebaseFirestore.instance
      .collection('staff')
      .doc(me.email)
      .snapshots()
      .map((d) => Map<String, dynamic>.from(
          (d.data()?['notify'] as Map?) ?? const {}));
});
