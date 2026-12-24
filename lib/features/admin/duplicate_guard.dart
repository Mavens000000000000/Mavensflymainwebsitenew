/// Duplicate auto-detect (owner, 25 Dec 2026): a manual entry that
/// looks like one already in the system stops at Save with a red
/// warning in English — recheck it, open the existing entry, or post
/// anyway with a reason that stays on record. An exact duplicate
/// (same hotel confirmation, ticket/PNR reference, passport + visa)
/// cannot be posted anyway: it is the same record twice.
///
/// The check runs only on the Save/Post click, against data already
/// loaded on the screen, so nothing slows down and the website
/// prerender is untouched. A cancelled old entry never warns, and a
/// genuine repeat on different dates or a different amount passes.
library;

import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/typography.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/cms_models.dart';

class DuplicateHit {
  const DuplicateHit({
    required this.exact,
    required this.headline,
    required this.detail,
    this.existingNumber = '',
  });

  /// True when this is certainly the same record again: no Post anyway.
  final bool exact;

  /// One English line naming what matched.
  final String headline;

  /// The existing entry in words: number, customer, service, dates,
  /// amount, who entered it and when.
  final String detail;

  final String existingNumber;
}

/// What the operator chose at the red warning.
enum DuplicateChoice { recheck, openExisting, postAnyway }

class DuplicateDecision {
  const DuplicateDecision(this.choice, [this.reason = '']);
  final DuplicateChoice choice;

  /// Why it was posted anyway. Required for [DuplicateChoice.postAnyway].
  final String reason;
}

String _norm(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

bool _sameDay(DateTime? a, DateTime? b) =>
    a != null &&
    b != null &&
    a.toUtc().year == b.toUtc().year &&
    a.toUtc().month == b.toUtc().month &&
    a.toUtc().day == b.toUtc().day;

String _day(DateTime? d) => d == null
    ? ''
    : '${d.toUtc().day.toString().padLeft(2, '0')}/'
        '${d.toUtc().month.toString().padLeft(2, '0')}/${d.toUtc().year}';

String _rs(num v) => 'Rs ${v.round()}';

const _kindWords = {
  'hotel': 'Hotel',
  'visa': 'Visa',
  'flight': 'Air ticket',
  'transport': 'Transport',
  'umrah': 'Package',
  'package': 'Package',
  'tour': 'Tour',
  'groupTicket': 'Group ticket',
  'other': 'Other service',
};

/// Booking duplicates for a manual Booking CRM entry about to save.
List<DuplicateHit> bookingDuplicates({
  required String customerName,
  required String phone,
  required String agentId,
  required String kind,
  required String supplierRef,
  required DateTime? startAt,
  required num sellPkr,
  required Map<String, dynamic> fields,
  required List<ConfirmedBooking> existing,
}) {
  final hits = <DuplicateHit>[];
  final ref = _norm(supplierRef);
  final passport = _norm('${fields['passport'] ?? fields['passportNumber'] ?? ''}');
  for (final b in existing) {
    if (b.stage == BookingStage.cancelled) continue;
    for (final c in b.components) {
      if (c.status == ComponentStatus.cancelled) continue;
      final detail = '${b.number} · ${b.customerName} · '
          '${_kindWords[c.kind] ?? c.kind}'
          '${c.startAt == null ? '' : ' · ${_day(c.startAt)}'}'
          ' · ${_rs(c.sellPkr)}'
          '${b.createdBy.isEmpty ? '' : ' · entered by ${b.createdBy}'}'
          '${b.entryAt == null ? '' : ' on ${_day(b.entryAt)}'}';
      // Exact: the supplier's own reference again (hotel confirmation,
      // ticket/PNR, visa file), or the same passport on the same visa.
      if (ref.isNotEmpty && _norm(c.supplierRef) == ref) {
        hits.add(DuplicateHit(
          exact: true,
          headline: 'This ${_kindWords[kind] ?? 'service'} reference '
              '($supplierRef) is already on a booking.',
          detail: detail,
          existingNumber: b.number,
        ));
        continue;
      }
      final otherPassport =
          _norm('${c.fields['passport'] ?? c.fields['passportNumber'] ?? ''}');
      if (kind == 'visa' &&
          passport.isNotEmpty &&
          otherPassport == passport &&
          _sameDay(startAt, c.startAt)) {
        hits.add(DuplicateHit(
          exact: true,
          headline: 'This passport already has a visa entry '
              'for the same travel date.',
          detail: detail,
          existingNumber: b.number,
        ));
        continue;
      }
      // Possible: same customer/agent, same service, same start date,
      // same amount.
      final sameParty = (agentId.isNotEmpty && b.agentId == agentId) ||
          _norm(b.customerName) == _norm(customerName) ||
          (phone.trim().isNotEmpty &&
              _norm(b.phone) == _norm(phone) &&
              _norm(phone).length >= 7);
      if (sameParty &&
          c.kind == kind &&
          _sameDay(startAt, c.startAt) &&
          sellPkr > 0 &&
          (c.sellPkr - sellPkr).abs() < 1) {
        hits.add(DuplicateHit(
          exact: false,
          headline: 'A ${_kindWords[kind] ?? 'service'} booking for '
              'this customer, on the same date and amount, '
              'is already in the system.',
          detail: detail,
          existingNumber: b.number,
        ));
      }
    }
  }
  return _exactFirst(hits);
}

/// Invoice duplicates for a new manual invoice about to save.
List<DuplicateHit> invoiceDuplicates({
  required InvoiceDoc draft,
  required List<InvoiceDoc> existing,
}) {
  final hits = <DuplicateHit>[];
  for (final d in existing) {
    if (d.kind != 'invoice' || d.status == 'cancelled') continue;
    if (d.number == draft.number) continue;
    if (draft.bookingNumber.isNotEmpty &&
        d.bookingNumber == draft.bookingNumber) {
      hits.add(DuplicateHit(
        exact: true,
        headline: 'Booking ${draft.bookingNumber} already has '
            'an invoice.',
        detail: '${d.number} · ${d.customerName} · ${_rs(d.totalPkr)}'
            '${d.createdBy.isEmpty ? '' : ' · entered by ${d.createdBy}'}'
            '${d.createdAt == null ? '' : ' on ${_day(d.createdAt)}'}',
        existingNumber: d.number,
      ));
      continue;
    }
    final sameParty = (draft.agentId.isNotEmpty &&
            d.agentId == draft.agentId) ||
        _norm(d.customerName) == _norm(draft.customerName);
    final sameService = d.dept == draft.dept ||
        (draft.serviceCategory.isNotEmpty &&
            _norm(d.serviceCategory) == _norm(draft.serviceCategory));
    if (sameParty &&
        sameService &&
        draft.totalPkr > 0 &&
        (d.totalPkr - draft.totalPkr).abs() < 1 &&
        _sameDay(d.createdAt, draft.createdAt ?? DateTime.now())) {
      hits.add(DuplicateHit(
        exact: false,
        headline: 'An invoice for this customer, for the same '
            'service and amount, was already raised today.',
        detail: '${d.number} · ${d.customerName} · ${_rs(d.totalPkr)}'
            '${d.createdBy.isEmpty ? '' : ' · entered by ${d.createdBy}'}'
            '${d.createdAt == null ? '' : ' on ${_day(d.createdAt)}'}',
        existingNumber: d.number,
      ));
    }
  }
  return _exactFirst(hits);
}

/// Payment duplicates: the same amount already receipted on this
/// invoice (or for this customer) on the same day.
List<DuplicateHit> paymentDuplicates({
  required InvoiceDoc invoice,
  required num amountPkr,
  required DateTime paidAt,
  required List<InvoiceDoc> existing,
}) {
  final hits = <DuplicateHit>[];
  for (final d in existing) {
    if (d.kind != 'receipt' || d.status == 'cancelled') continue;
    final onThis = d.relatedNumber == invoice.number;
    final sameParty = (invoice.agentId.isNotEmpty &&
            d.agentId == invoice.agentId) ||
        _norm(d.customerName) == _norm(invoice.customerName);
    if ((onThis || sameParty) &&
        amountPkr > 0 &&
        (d.totalPkr - amountPkr).abs() < 1 &&
        _sameDay(d.paidAt ?? d.createdAt, paidAt)) {
      hits.add(DuplicateHit(
        exact: false,
        headline: 'A payment of ${_rs(amountPkr)} for this '
            '${onThis ? 'invoice' : 'customer'} was already '
            'recorded today.',
        detail: 'Receipt ${d.number} · ${d.customerName} · '
            '${_rs(d.totalPkr)}'
            '${d.relatedNumber == null ? '' : ' · against ${d.relatedNumber}'}'
            '${d.createdBy.isEmpty ? '' : ' · entered by ${d.createdBy}'}',
        existingNumber: d.number,
      ));
    }
  }
  return hits;
}

List<DuplicateHit> _exactFirst(List<DuplicateHit> hits) {
  final seen = <String>{};
  final out = <DuplicateHit>[];
  for (final h in [...hits.where((h) => h.exact), ...hits.where((h) => !h.exact)]) {
    if (seen.add('${h.existingNumber}|${h.headline}')) out.add(h);
  }
  return out.take(5).toList();
}

/// The red warning. Returns null when there is nothing to warn about.
/// [canOpenExisting] shows the Open existing button.
Future<DuplicateDecision?> showDuplicateWarning(
  BuildContext context,
  List<DuplicateHit> hits, {
  bool canOpenExisting = false,
}) async {
  if (hits.isEmpty) return null;
  final exact = hits.any((h) => h.exact);
  final reason = TextEditingController();
  var reasonError = '';
  final decision = await showDialog<DuplicateDecision>(
    context: context,
    barrierDismissible: false,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        key: const ValueKey('duplicate-warning'),
        icon: Icon(Icons.error, color: cc.error, size: 40),
        title: Text(
          exact ? 'Duplicate entry — cannot save' : 'Possible duplicate',
          style: TextStyle(color: cc.error, fontWeight: FontWeight.w800),
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exact
                      ? 'This entry is already in the system. '
                          'Please recheck — it cannot be saved again.'
                      : 'This looks like a duplicate entry. '
                          'Please recheck it once before posting.',
                  style: AppType.body(),
                ),
                const SizedBox(height: 12),
                for (final h in hits) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cc.error.withValues(alpha: 0.08),
                      border: Border.all(color: cc.error),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(h.headline,
                            style: AppType.body()
                                .copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text(h.detail, style: AppType.bodySmall()),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (!exact) ...[
                  const SizedBox(height: 4),
                  TextField(
                    key: const ValueKey('duplicate-reason'),
                    controller: reason,
                    decoration: InputDecoration(
                      labelText: 'Reason for posting anyway (required)',
                      errorText: reasonError.isEmpty ? null : reasonError,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            key: const ValueKey('duplicate-recheck'),
            onPressed: () => Navigator.pop(
                context, const DuplicateDecision(DuplicateChoice.recheck)),
            child: const Text('Recheck'),
          ),
          if (canOpenExisting)
            OutlinedButton(
              key: const ValueKey('duplicate-open-existing'),
              onPressed: () => Navigator.pop(context,
                  const DuplicateDecision(DuplicateChoice.openExisting)),
              child: const Text('Open existing'),
            ),
          if (!exact)
            FilledButton(
              key: const ValueKey('duplicate-post-anyway'),
              style: FilledButton.styleFrom(backgroundColor: cc.error),
              onPressed: () {
                if (reason.text.trim().length < 3) {
                  setLocal(() =>
                      reasonError = 'Write why this is not a duplicate.');
                  return;
                }
                Navigator.pop(
                    context,
                    DuplicateDecision(
                        DuplicateChoice.postAnyway, reason.text.trim()));
              },
              child: const Text('Post anyway'),
            ),
        ],
      ),
    ),
  );
  return decision ??
      const DuplicateDecision(DuplicateChoice.recheck);
}
