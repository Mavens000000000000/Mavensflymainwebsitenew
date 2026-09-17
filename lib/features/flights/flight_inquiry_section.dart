import 'dart:async' show unawaited;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../core/marketing/attribution.dart' show currentAttribution;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/a11y/spoken_label.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/autocomplete_options.dart';
import '../../core/widgets/focus_ring.dart';
import '../../core/widgets/external_links.dart';
import '../../data/content/flight_data.dart';
import '../../data/models/hotel_procurement.dart';
import '../../data/models/inquiry.dart';
import '../../data/models/procurement.dart';
import '../../data/repositories.dart';
import '../../data/submit_request.dart';

import 'passport_picker_stub.dart'
    if (dart.library.js_interop) 'passport_picker_web.dart';

enum _TripType { oneWay, roundTrip, multiCity }

class _Segment {
  /// Anchors this leg on screen so validation can scroll straight to
  /// the row that is actually short.
  final key = GlobalKey();
  final from = TextEditingController();
  final to = TextEditingController();
  final fromFocus = FocusNode();
  final toFocus = FocusNode();
  // Two weeks out, matching the hotel and transfer forms. A pre-filled
  // date the customer can change beats an empty one that blocks the
  // submit — most enquiries are "roughly then", and the desk confirms
  // exact dates on WhatsApp anyway.
  DateTime? date = DateTime.now().add(const Duration(days: 14));

  void dispose() {
    from.dispose();
    to.dispose();
    fromFocus.dispose();
    toFocus.dispose();
  }
}

/// "Find Your Perfect Flights" — flight inquiry form (NOT a live
/// booking engine). Collects every segment the traveler needs and
/// files a Ticketing-department CRM lead; the team quotes back on
/// WhatsApp or email.
class FlightInquirySection extends ConsumerStatefulWidget {
  const FlightInquirySection({
    super.key,
    this.campaign,
    this.campaignId,
    this.onSubmitted,
    this.headerGradient,
    this.lockedAirline,
    this.collectPassports = false,
    this.ctaColor,
    this.ctaOnColor,
    this.title = 'Find Your Perfect Flights',
    this.subtitle =
        'Share your travel details and we\'ll get back to you within 3–4 hours.',
  });

  /// Tags the request so a promotion's enquiries can be told apart on the
  /// Procurement Desk. Human-readable; carries the UTM trail.
  final String? campaign;

  /// The campaign SLUG (marketingPages doc id). This is the field the
  /// backend routes on: its presence diverts the request to the
  /// campaign's own vendor selection and sheet instead of the service
  /// panel, so a promotional fare never goes out to every ticketing
  /// supplier by default. See CampaignRouting.
  final String? campaignId;

  /// Submit-button colours. Null keeps the site's default navy, so
  /// every existing mount of this form is unchanged; the campaign page
  /// passes its own so the page's one action wears the page's colour.
  final Color? ctaColor;
  final Color? ctaOnColor;

  /// Overrides the header band's default navy. A campaign page passes
  /// its own palette so the form reads as part of the campaign rather
  /// than as the main site's form dropped into a coloured page.
  final Gradient? headerGradient;

  /// Fired once, after a request is confirmed. The campaign page uses
  /// it to count the lead — without it a campaign's conversion rate is
  /// permanently zero however well the page performs.
  final void Function(String requestNumber)? onSubmitted;

  /// Fixes the airline and hides the picker. A promotion for one carrier
  /// that still shows a full airline list is an invitation to enquire
  /// about a fare the promotion does not cover.
  final String? lockedAirline;

  /// Offers one optional passport slot per selected traveller, each
  /// with a small gender heading. Off for the ordinary site form; the
  /// campaign page turns it on because its whole pitch is "send your
  /// passport before the window opens and your file is ready first".
  ///
  /// The scans land in a STAFF-ONLY subcollection under the request —
  /// they never touch a vendor sheet, a WhatsApp message, or any
  /// public mirror. Same privacy contract as booking documents.
  final bool collectPassports;

  final String title;
  final String subtitle;

  @override
  ConsumerState<FlightInquirySection> createState() =>
      _FlightInquirySectionState();
}

class _FlightInquirySectionState
    extends ConsumerState<FlightInquirySection> {
  final _formKey = GlobalKey<FormState>();
  _TripType _trip = _TripType.oneWay;
  final List<_Segment> _segments = [_Segment()];
  DateTime? _returnDate;
  String? _airline;
  final _otherAirline = TextEditingController();
  int _adults = 1, _children = 0, _infants = 0;
  String _travelClass = 'Economy';
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  bool _submitting = false;
  bool _submitted = false;

  /// One optional slot per traveller: gender + a picked scan. Keyed by
  /// slot index so shrinking the pax count simply orphans the extras
  /// (and _travellerCount stops rendering — and submitting — them).
  final Map<int, String> _passportGender = {};
  final Map<int, PickedPassport> _passportFile = {};
  final Set<int> _passportPicking = {};

  /// What happened to the uploads, shown on the confirmation. Empty =
  /// nothing attached; the upload is best-effort and NEVER holds the
  /// request itself hostage.
  String _passportUploadNote = '';

  int get _travellerCount =>
      (_adults + _children + _infants).clamp(0, 9);

  /// Which traveller slot [i] belongs to. Slots run adults first, then
  /// children, then infants — the same order as the steppers above
  /// them, so "1 adult + 1 infant" reads PASSENGER 1 · ADULT and
  /// PASSENGER 2 · INFANT instead of two anonymous numbers nobody can
  /// match to a passport.
  String _travellerType(int i) {
    if (i < _adults) return 'Adult';
    if (i < _adults + _children) return 'Child';
    return 'Infant';
  }
  /// Shown on the confirmation and copyable — the customer's handle on
  /// everything that happens next.
  String? _requestNumber;

  @override
  void initState() {
    super.initState();
    _airline = widget.lockedAirline;
    // Warm the counter so the submit's number transaction is nearly
    // free — part of the sub-second submission contract.
    prewarmRequestCounter();
  }

  @override
  void dispose() {
    for (final s in _segments) {
      s.dispose();
    }
    _otherAirline.dispose();
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  void _setTrip(_TripType t) {
    setState(() {
      _trip = t;
      if (t == _TripType.multiCity && _segments.length < 2) {
        _segments.add(_Segment());
      }
      if (t != _TripType.multiCity && _segments.length > 1) {
        for (final s in _segments.sublist(1)) {
          s.dispose();
        }
        _segments.removeRange(1, _segments.length);
      }
    });
  }

  String _fmt(DateTime? d) => d == null
      ? ''
      : '${d.day.toString().padLeft(2, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-${d.year}';

  /// `Sat, 29 Aug 2026` — for the SCREEN only.
  ///
  /// The date controls showed `29-08-2026`, which is a storage format
  /// wearing a label. On a booking form the weekday is load-bearing —
  /// people choose flights by it — and it costs nothing to render.
  /// [_fmt] is untouched, so the WhatsApp message body and everything
  /// downstream keep the exact string they have always sent.
  static const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String _fmtLong(DateTime? d) => d == null
      ? ''
      : '${_wd[d.weekday - 1]}, ${d.day} ${_mo[d.month - 1]} ${d.year}';

  String _composeMessage() {
    final b = StringBuffer('FLIGHT INQUIRY — ');
    b.writeln(switch (_trip) {
      _TripType.oneWay => 'One Way',
      _TripType.roundTrip => 'Round Trip',
      _TripType.multiCity => 'Multi-City',
    });
    for (final (i, s) in _segments.indexed) {
      b.writeln('${i + 1}) ${s.from.text.trim()} › ${s.to.text.trim()}'
          ' — ${_fmt(s.date)}');
    }
    if (_trip == _TripType.roundTrip) {
      b.writeln('Return: ${_fmt(_returnDate)}');
    }
    b.writeln('Travelers: $_adults adult${_adults == 1 ? '' : 's'}, '
        '$_children child${_children == 1 ? '' : 'ren'}, '
        '$_infants infant${_infants == 1 ? '' : 's'} — $_travelClass');
    final other = _otherAirline.text.trim();
    b.writeln('Preferred airline: '
        '${_airline ?? (other.isEmpty ? 'Any' : other)}'
        '${_airline != null && other.isNotEmpty ? ' / $other' : ''}');
    return b.toString();
  }

  bool get _segmentsComplete =>
      _segments.every((s) =>
          s.from.text.trim().isNotEmpty &&
          s.to.text.trim().isNotEmpty &&
          s.date != null) &&
      (_trip != _TripType.roundTrip || _returnDate != null);

  /// One optional passport slot per selected traveller.
  ///
  /// The count FOLLOWS the steppers above it: choose 4 travellers and
  /// four slots appear, drop to 2 and the extras fold away (whatever
  /// was picked in them is not submitted). Every slot is optional —
  /// the campaign's promise is "send it now and your file is prepared
  /// first", not a form that refuses people without a scanner.
  Widget _passportPanel() {
    final n = _travellerCount;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.badge_outlined,
                size: 18, color: widget.ctaColor ?? AppColors.ink800),
            const SizedBox(width: 8),
            // Expanded, because an eyebrow's letter-spacing makes it
            // wider than it reads: at 390px inside the form's padding
            // this row overflowed by 47px, caught by the phone-width
            // test before it reached a phone.
            Expanded(
              child: Text('ATTACH PASSPORTS — OPTIONAL',
                  maxLines: 2,
                  style: AppType.eyebrow(color: AppColors.ink700)),
            ),
          ]),
          const SizedBox(height: 4),
          // Short on purpose: on a phone the old six-line paragraph
          // pushed the first slot below the fold. One line of benefit,
          // one live line tying the slots to the counters (the answer
          // to "where do I add an infant"), one line of privacy.
          Text(
            'Attach now and our team prepares your booking file in '
            'advance — first in line when seats open.',
            style: AppType.bodySmall().copyWith(fontSize: 12.5),
          ),
          const SizedBox(height: 6),
          Text(
            '$_adults Adult${_adults == 1 ? '' : 's'}'
            '${_children > 0 ? ' · $_children Child${_children == 1 ? '' : 'ren'}' : ''}'
            '${_infants > 0 ? ' · $_infants Infant${_infants == 1 ? '' : 's'}' : ''}'
            ' — one slot each. Add travellers above to add slots.',
            style: AppType.bodySmall(
                    color: widget.ctaColor ?? AppColors.ink800)
                .copyWith(fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpace.sm),
          for (var i = 0; i < n; i++) _passportSlot(i),
          const SizedBox(height: 2),
          Row(children: [
            const Icon(Icons.lock_outline,
                size: 12, color: AppColors.textTertiary),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                'Compressed on your device · visible only to the '
                'MavensFly team · never shared with any supplier.',
                maxLines: 2,
                style: AppType.bodySmall(color: AppColors.textTertiary)
                    .copyWith(fontSize: 10.5),
              ),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _passportSlot(int i) {
    final file = _passportFile[i];
    final gender = _passportGender[i];
    final picking = _passportPicking.contains(i);
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.xs + 2),
      padding:
          const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
            color: file != null
                ? (widget.ctaColor ?? AppColors.ink800)
                    .withValues(alpha: 0.45)
                : AppColors.line),
      ),
      child: LayoutBuilder(builder: (context, c) {
        final compact = c.maxWidth < 560;
        // The slot's small heading, and its gender beside it — the two
        // facts the visa file needs per passenger, nothing more.
        // Flexible label, min-sized disc: the heading now carries the
        // traveller type ("PASSENGER 2 · INFANT"), and an eyebrow's
        // letter-spacing makes that wider than it reads — at 390px the
        // unbounded Row overflowed by 31px. The label folds to a second
        // line before the row can ever clip.
        final heading = Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (widget.ctaColor ?? AppColors.ink800)
                  .withValues(alpha: 0.12),
            ),
            child: Text('${i + 1}',
                style: AppType.bodySmall(
                        color: widget.ctaColor ?? AppColors.ink800)
                    .copyWith(
                        fontSize: 11, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
                'PASSENGER ${i + 1} · ${_travellerType(i).toUpperCase()}',
                maxLines: 2,
                style: AppType.eyebrow(color: AppColors.ink500)
                    .copyWith(fontSize: 10.5)),
          ),
        ]);
        // A Wrap, not a Row: Material 3 chips reserve width for their
        // check mark, and the pair plus the label overflowed a 390px
        // phone by 16px. A Wrap folds instead of clipping, at every
        // width, without a second layout branch to keep correct.
        final genderPicker = Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Gender',
                style: AppType.bodySmall(color: AppColors.textTertiary)
                    .copyWith(fontSize: 11)),
            const SizedBox(width: 2),
            for (final g in const ['Male', 'Female'])
              ChoiceChip(
                label: Text(g, style: const TextStyle(fontSize: 11.5)),
                selected: gender == g,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => setState(() =>
                    _passportGender[i] = gender == g ? '' : g),
              ),
          ],
        );
        final attach = file == null
            ? OutlinedButton.icon(
                onPressed: picking ? null : () => _pickPassport(i),
                icon: picking
                    ? const SizedBox(
                        width: 12,
                        height: 12,
                        child:
                            CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.attach_file, size: 15),
                label: Text(picking ? 'Opening…' : 'Attach passport',
                    style: const TextStyle(fontSize: 12)),
              )
            : Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.check_circle,
                    size: 15,
                    color: widget.ctaColor ?? AppColors.success),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: Text(
                    '${file.name} · ${(file.bytes / 1024).round()} KB',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodySmall().copyWith(fontSize: 11.5),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, size: 14),
                  onPressed: () =>
                      setState(() => _passportFile.remove(i)),
                ),
              ]);
        if (compact) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading,
                const SizedBox(height: 6),
                genderPicker,
                const SizedBox(height: 6),
                attach,
              ]);
        }
        return Row(children: [
          heading,
          const Spacer(),
          genderPicker,
          const SizedBox(width: AppSpace.md),
          attach,
        ]);
      }),
    );
  }

  Future<void> _pickPassport(int i) async {
    setState(() => _passportPicking.add(i));
    try {
      final picked = await pickPassportImage();
      if (picked == null) return;
      // Post-downscale a passport page is 150-400 KB; anything near the
      // Firestore document ceiling means the downscale failed, and a
      // write that bounces AFTER the confirmation helps nobody.
      if (picked.bytes > 900 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('That image is too large even after '
                  'compression — try a clearer, closer photo of the '
                  'photo page.')));
        }
        return;
      }
      if (mounted) setState(() => _passportFile[i] = picked);
    } finally {
      if (mounted) setState(() => _passportPicking.remove(i));
    }
  }

  /// Best-effort, AFTER the confirmation. A passport scan failing to
  /// upload must never un-confirm a submitted request — the fallback is
  /// the WhatsApp path the campaign page already offers.
  Future<void> _uploadPassports(String docId) async {
    final n = _travellerCount;
    final slots = [
      for (var i = 0; i < n; i++)
        if (_passportFile[i] != null) i,
    ];
    if (slots.isEmpty || docId.isEmpty) return;
    final col = FirebaseFirestore.instance
        .collection('hotelRequests')
        .doc(docId)
        .collection('documents');
    var ok = 0;
    for (final i in slots) {
      final f = _passportFile[i]!;
      try {
        await col.add({
          'kind': 'passport',
          'passenger': i + 1,
          'traveller': _travellerType(i),
          'gender': _passportGender[i] ?? '',
          'name': f.name,
          'dataUri': f.dataUri,
          'bytes': f.bytes,
          'uploadedAt': DateTime.now().toUtc().toIso8601String(),
        }).timeout(const Duration(seconds: 20));
        ok++;
      } catch (_) {/* counted by omission */}
    }
    // The desk-visible FACT that scans exist — count only, never image
    // data, so nothing here can leak toward a vendor row. An UPDATE by
    // an anonymous visitor: firestore.rules admits exactly these two
    // keys (publicPassportCount) and nothing else. Until it did, this
    // write was refused and swallowed, and every public submission
    // showed 0 passports on the desk.
    if (ok > 0) {
      unawaited(FirebaseFirestore.instance
          .collection('hotelRequests')
          .doc(docId)
          .set({
        'passports': {
          'count': ok,
          'at': DateTime.now().toUtc().toIso8601String(),
        },
      }, SetOptions(merge: true)).then((_) {}, onError: (_) {}));
    }
    if (mounted) {
      setState(() => _passportUploadNote = ok == slots.length
          ? '$ok passport${ok == 1 ? '' : 's'} attached to your file.'
          : ok == 0
              ? 'Your passports could not be uploaded — please send '
                  'them on WhatsApp instead.'
              : '$ok of ${slots.length} passports attached — send the '
                  'rest on WhatsApp.');
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_segmentsComplete) {
      // Name the offending leg and take the user to it. A bare
      // "complete every segment" on a multi-city form leaves them
      // hunting for which row is short — the commonest reason a
      // half-filled enquiry is abandoned instead of finished.
      final i = _segments.indexWhere((s) =>
          s.from.text.trim().isEmpty ||
          s.to.text.trim().isEmpty ||
          s.date == null);
      final ctx = i >= 0 ? _segments[i].key.currentContext : null;
      if (ctx != null) {
        await Scrollable.ensureVisible(ctx,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeInOut,
            alignment: .2);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(i < 0
              ? 'Please choose your return date.'
              : 'Flight ${i + 1} needs a departure city, a destination '
                  'and a travel date.')));
      return;
    }
    setState(() => _submitting = true);

    // The FAST path (shared helper): number + the one procurement
    // write are awaited; the tracking mirror and the CRM lead land
    // right after the confirmation renders. A ticketing enquiry IS a
    // procurement request — it enters the same pipeline every other
    // service uses; this only changes WHEN the customer hears back.
    final now = DateTime.now();
    final first = _segments.first;
    final route = _segments
        .map((s) => '${s.from.text.trim()} › ${s.to.text.trim()}')
        .join(' · ');
    final digits = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    try {
      final outcome = await submitProcurementRequest(
        now: now,
        requestDoc: (number) => HotelRequest(
          service: 'flight',
          number: number,
          customerName: _name.text.trim(),
          phone: _phone.text.trim(),
          email: _email.text.trim(),
          country: 'Flights',
          city: route,
          hotelName: _travelClass,
          checkIn: first.date ?? now,
          checkOut: _returnDate ?? first.date ?? now,
          adults: _adults,
          children: _children,
          notes: _composeMessage() +
              (widget.campaign == null
                  ? ''
                  : '\nCampaign: ${widget.campaign}'),
          timeline: [
            StatusEvent(status: RequestStatus.newRequest.id, at: now)
          ],
          createdAt: now,
        ).toMap()
          // The routing key the backend forks on — absent for the
          // ordinary site form, present for a campaign landing page.
          ..addAll((widget.campaignId ?? '').isEmpty
              ? const <String, dynamic>{}
              : <String, dynamic>{'campaignId': widget.campaignId})
          // ── The itinerary, structured ────────────────────────────
          //
          // HotelRequest is flat — one checkIn, one checkOut — because
          // it was built for a hotel stay. A multi-city itinerary is N
          // segments each with its OWN date, and squashing it into that
          // shape lost every date after the first: a supplier received
          // "Lahore → Jeddah · Madinah → Lahore" with one departure and
          // an EMPTY return, and could not quote the second leg at all.
          // Seen live on MF-REQ-20260815-9145.
          //
          // The segments ride along as structured data so the vendor
          // row can render each leg with its own date, and the flat
          // fields keep their existing meaning for every other reader.
          ..addAll(<String, dynamic>{
            'segments': [
              for (final sg in _segments)
                {
                  'from': sg.from.text.trim(),
                  'to': sg.to.text.trim(),
                  'date': sg.date?.toUtc().toIso8601String() ?? '',
                },
            ],
            'tripType': switch (_trip) {
              _TripType.oneWay => 'One Way',
              _TripType.roundTrip => 'Round Trip',
              _TripType.multiCity => 'Multi-City',
            },
            // Collected by the form since day one and never sent — the
            // Infants column on every vendor sheet has been blank.
            'infants': _infants,
            'cabin': _travelClass,
            if (_returnDate != null)
              'returnDate': _returnDate!.toUtc().toIso8601String(),
          }),
        statusMirror: (number) => {
          'status': RequestStatus.newRequest.id,
          'hotel': '$_travelClass · ${widget.campaign ?? 'Air ticket'}',
          'city': route,
          'phoneKey': digits.length > 9
              ? digits.substring(digits.length - 9)
              : digits,
          'updatedAt': now.toUtc().toIso8601String(),
        },
        // The CRM lead as well, so the ticketing desk's own list is
        // unchanged — this adds procurement, it replaces nothing.
        deferred: (number) =>
            ref.read(customerActionsProvider).submitInquiry(Inquiry(
                  requestRef: number,
                  name: _name.text.trim(),
                  phone: _phone.text.trim(),
                  email: _email.text.trim(),
                  city: _segments.first.from.text.trim(),
                  service: 'Air Ticketing',
                  dept: 'ticketing',
                  // The campaign this form was mounted on. It was
                  // written onto the procurement request and NOT onto
                  // the CRM lead, so a Saudi-Promo enquiry appeared in
                  // Leads & CRM as source "website" with a blank
                  // campaign — and the campaign filter could never find
                  // it. Fixed at the WRITE; a read-side guess would only
                  // ever be a guess.
                  campaign: widget.campaign ?? '',
                  // The first-touch source the visitor arrived with
                  // ('meta-ads', 'google-ads'), not a hard-coded
                  // 'campaign' that hid every paid channel behind one
                  // word; 'campaign' only for a tagless arrival on a
                  // campaign page. The generated forms do the same.
                  source: !currentAttribution().isEmpty
                      ? currentAttribution().source
                      : (widget.campaignId ?? '').isEmpty
                          ? 'website'
                          : 'campaign',
                  // Written onto the procurement request since the
                  // routing fork was built, and never onto the lead —
                  // so the campaign's leadDept and its assign-to-a-
                  // person applied to a document Leads & CRM does not
                  // read. This is the live Saudia promo's own path.
                  campaignId: widget.campaignId ?? '',
                  // The itinerary as the customer gave it, keyed by the
                  // question. `_composeMessage()` is one prose block —
                  // right for WhatsApp, useless to filter or export by.
                  formAnswers: <String, String>{
                    'Trip type': switch (_trip) {
                      _TripType.oneWay => 'One Way',
                      _TripType.roundTrip => 'Round Trip',
                      _TripType.multiCity => 'Multi-City',
                    },
                    'Route': route,
                    if (first.date != null)
                      'Departure date': _fmt(first.date),
                    if (_returnDate != null)
                      'Return date': _fmt(_returnDate),
                    'Adults': '$_adults',
                    if (_children > 0) 'Children': '$_children',
                    if (_infants > 0) 'Infants': '$_infants',
                    'Cabin': _travelClass,
                    if (widget.campaign != null &&
                        widget.campaign!.isNotEmpty)
                      'Campaign': widget.campaign!,
                  },
                  message: _composeMessage(),
                )),
      );
      if (mounted) {
        setState(() {
          _requestNumber = outcome.number;
          _submitted = true;
        });
        widget.onSubmitted?.call(outcome.number);
        // Passports ride AFTER the confirmation, never before it: the
        // request is already saved and numbered, and a scan that fails
        // to upload must not un-confirm it. The note under the number
        // reports what actually landed.
        if (!outcome.offline) {
          unawaited(_uploadPassports(outcome.docId));
        }
      }
      if (outcome.offline) {
        await openWhatsApp(
            service: 'flight',
            message: '${_composeMessage()}\nName: ${_name.text.trim()} '
                '/ ${_phone.text.trim()} / ${_email.text.trim()}');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            duration: const Duration(seconds: 8),
            content: Text(
                'We could not reach the server, so nothing was sent. '
                'Your details are still in the form — try again, or '
                'send them on WhatsApp. ($e)')));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg + 4),
        border: Border.all(color: AppColors.ink100),
        boxShadow: AppShadows.rest,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Navy header band.
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.lg + 4, vertical: AppSpace.lg),
            decoration: BoxDecoration(
                gradient: widget.headerGradient ?? AppColors.inkGradient),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.title,
                    style: AppType.h2(color: Colors.white)
                        .copyWith(fontSize: 24)),
                const SizedBox(height: 4),
                Text(widget.subtitle,
                    style: AppType.bodySmall(
                        color: AppColors.textOnDarkMuted)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.lg + 4),
            child: _submitted ? _confirmation() : _form(),
          ),
        ],
      ),
    );
  }

  // ---- success state -------------------------------------------------------

  Widget _confirmation() {
    return Column(
      children: [
        const Icon(Icons.mark_email_read_outlined,
            size: 46, color: AppColors.ink500),
        const SizedBox(height: AppSpace.md),
        Text('Request submitted successfully',
            style: AppType.h2().copyWith(fontSize: 20)),
        if (_passportUploadNote.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(_passportUploadNote,
              textAlign: TextAlign.center,
              style: AppType.bodySmall(
                      color: _passportUploadNote.contains('could not')
                          ? AppColors.error
                          : AppColors.success)
                  .copyWith(fontSize: 12.5)),
        ],
        const SizedBox(height: 10),
        // The number, big and selectable. It is the customer's handle on
        // every later conversation, so it is the loudest thing here.
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.gold500.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.gold500.withValues(alpha: 0.45)),
          ),
          child: Column(children: [
            Text('REQUEST NUMBER',
                style: AppType.eyebrow(color: AppColors.textTertiary)
                    .copyWith(fontSize: 10, letterSpacing: 1.6)),
            const SizedBox(height: 4),
            // Wrapped in Semantics because SelectableText publishes
            // NOTHING to the accessibility tree on Flutter web — a
            // screen-reader user would be read the heading and then
            // silence, on the one string they most need to keep.
            Semantics(
              label: 'Request number ${_requestNumber ?? ''}',
              child: SelectableText(_requestNumber ?? '—',
                  style: AppType.h3(color: AppColors.gold700)
                      .copyWith(fontSize: 19, letterSpacing: 0.5)),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Text(
          'Our ticketing team is collecting fares from every partner '
          'against this number. You\'ll hear from us on WhatsApp or '
          'email, usually within 3–4 hours during working hours.',
          textAlign: TextAlign.center,
          style: AppType.bodySmall(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpace.md),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: _requestNumber ?? ''));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Request number copied.')));
              },
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Copy Request Number'),
            ),
            OutlinedButton.icon(
              onPressed: () => context.go('/track'),
              icon: const Icon(Icons.travel_explore_outlined, size: 16),
              label: const Text('Track Request'),
            ),
            OutlinedButton.icon(
              onPressed: () => openWhatsApp(
                  service: 'flight',
                  message: 'Assalam o Alaikum! My request number is '
                      '${_requestNumber ?? ''}.'),
              icon: const Icon(Icons.chat, size: 16),
              label: const Text('WhatsApp'),
            ),
            OutlinedButton.icon(
              onPressed: () => setState(() {
                _submitted = false;
                _requestNumber = null;
              }),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Continue'),
            ),
          ],
        ),
      ],
    );
  }

  // ---- form ----------------------------------------------------------------

  Widget _form() {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _QuotedByAPersonNotice(),
          const SizedBox(height: AppSpace.lg),
          // Trip type tabs.
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.ink50,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Row(
              children: [
                for (final (t, label) in const [
                  (_TripType.oneWay, 'One Way'),
                  (_TripType.roundTrip, 'Round Trip'),
                  (_TripType.multiCity, 'Multi-City'),
                ])
                  // A real control, not a tappable rectangle.
                  //
                  // This was a GestureDetector: no keyboard access, no
                  // focus ring, no ripple, nothing announced to a
                  // screen reader, and a 36px target under the 44px
                  // minimum. It is the FIRST thing a visitor touches on
                  // the booking form, and it was the least accessible
                  // thing on the page.
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: _trip == t,
                      label: label,
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          onTap: () => _setTrip(t),
                          borderRadius:
                              BorderRadius.circular(AppRadius.pill),
                          child: AnimatedContainer(
                            duration: AppMotion.fast,
                            constraints:
                                const BoxConstraints(minHeight: 44),
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(
                                vertical: 10),
                            decoration: BoxDecoration(
                              color: _trip == t
                                  ? Colors.white
                                  : Colors.transparent,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                              boxShadow:
                                  _trip == t ? AppShadows.rest : null,
                            ),
                            child: Text(label,
                                textAlign: TextAlign.center,
                                style: AppType.button().copyWith(
                                    fontSize: 13.5,
                                    color: _trip == t
                                        ? AppColors.ink800
                                        : AppColors.textSecondary)),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          // Preferred airline + other.
          Flex(
            direction: wide ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: wide ? 1 : 0,
                child: _labeled(
                  Icons.airlines_outlined,
                  'AIRLINE',
                  widget.lockedAirline != null
                      // A promotion for one carrier that still offers a
                      // full airline list invites enquiries about fares
                      // the promotion does not cover.
                      ? _LockedAirline(name: widget.lockedAirline!)
                      : _AirlinePickerField(
                          value: _airline,
                          onChanged: (v) => setState(() => _airline = v),
                        ),
                ),
              ),
              // Hidden when the airline is locked: a promotion for one
              // carrier that still asks "other airline?" invites the
              // enquiry the promotion cannot serve, and then someone
              // has to write back and say no.
              if (widget.lockedAirline == null) ...[
                SizedBox(
                    width: wide ? AppSpace.md : 0,
                    height: wide ? 0 : AppSpace.md),
                Expanded(
                  flex: wide ? 1 : 0,
                  child: _labeled(
                    Icons.edit_outlined,
                    'OTHER AIRLINE',
                    TextFormField(
                      controller: _otherAirline,
                      decoration: _dec('e.g., Qatar Airways'),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpace.md),
          // Segments.
          for (final (i, s) in _segments.indexed) ...[
            _SegmentCard(
              key: s.key,
              segment: s,
              index: i,
              showIndex: _trip == _TripType.multiCity,
              onRemove: _trip == _TripType.multiCity &&
                      _segments.length > 2
                  ? () => setState(() {
                        _segments.removeAt(i).dispose();
                      })
                  : null,
              onPickDate: () async {
                final now = DateTime.now();
                final picked = await showDatePicker(
                  context: context,
                  initialDate: s.date ?? now.add(const Duration(days: 7)),
                  firstDate: now,
                  lastDate: now.add(const Duration(days: 540)),
                );
                if (picked != null) setState(() => s.date = picked);
              },
              dateLabel:
                  s.date == null ? 'Travel date' : _fmtLong(s.date),
            ),
            const SizedBox(height: AppSpace.sm + 4),
          ],
          if (_trip == _TripType.roundTrip)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm + 4),
              child: _labeled(
                Icons.event_repeat,
                'RETURN DATE',
                OutlinedButton.icon(
                  onPressed: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _returnDate ??
                          now.add(const Duration(days: 14)),
                      firstDate: now,
                      lastDate: now.add(const Duration(days: 540)),
                    );
                    if (picked != null) {
                      setState(() => _returnDate = picked);
                    }
                  },
                  icon: const Icon(Icons.calendar_month_outlined,
                      size: 17),
                  label: Text(_returnDate == null
                      ? 'Select return date'
                      : _fmtLong(_returnDate)),
                ),
              ),
            ),
          if (_trip == _TripType.multiCity)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _segments.length >= 6
                    ? null
                    : () => setState(() => _segments.add(_Segment())),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add another flight segment'),
              ),
            ),
          const SizedBox(height: AppSpace.md),
          // Passengers + class + passport slots.
          LayoutBuilder(builder: (context, c) {
            final compact = c.maxWidth < 760;
            final classField = _labeled(
              Icons.airline_seat_recline_extra_outlined,
              'TRAVEL CLASS',
              DropdownButtonFormField<String>(
                initialValue: _travelClass,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(
                      value: 'Economy', child: Text('Economy')),
                  DropdownMenuItem(
                      value: 'Premium Economy',
                      child: Text('Premium Economy')),
                  DropdownMenuItem(
                      value: 'Business', child: Text('Business')),
                  DropdownMenuItem(
                      value: 'First', child: Text('First')),
                ],
                onChanged: (v) =>
                    setState(() => _travelClass = v ?? 'Economy'),
                decoration: _dec(null),
              ),
            );
            if (compact) {
              // ── PHONE LAYOUT, WHERE THE CAMPAIGN TRAFFIC IS ─────────
              //
              // Four stacked full-width grey boxes (three steppers plus
              // the class dropdown) pushed the passport slots a whole
              // screen away from the counters that create them — the
              // owner's own words on seeing 1 adult + 1 infant: "where
              // is open of infant child". One card now holds all three
              // counters as slim rows, the passport panel sits DIRECTLY
              // beneath it so adding an infant visibly adds a slot, and
              // the class picker follows.
              return Column(children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(
                      AppSpace.md, AppSpace.sm + 4, AppSpace.md, 4),
                  decoration: BoxDecoration(
                    color: AppColors.ink50,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: AppColors.ink200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Icon(Icons.group_outlined,
                            size: 14, color: AppColors.ink500),
                        const SizedBox(width: 6),
                        Text('TRAVELLERS',
                            style: AppType.eyebrow(
                                    color: AppColors.ink800)
                                .copyWith(fontSize: 10.5)),
                      ]),
                      _StepperLine(
                          label: 'Adults',
                          icon: Icons.person_outline,
                          value: _adults,
                          min: 1,
                          onChanged: (v) =>
                              setState(() => _adults = v)),
                      const Divider(
                          height: 1, color: AppColors.ink100),
                      _StepperLine(
                          label: 'Children',
                          icon: Icons.child_care_outlined,
                          value: _children,
                          onChanged: (v) =>
                              setState(() => _children = v)),
                      const Divider(
                          height: 1, color: AppColors.ink100),
                      _StepperLine(
                          label: 'Infants',
                          icon: Icons.baby_changing_station_outlined,
                          value: _infants,
                          onChanged: (v) =>
                              setState(() => _infants = v)),
                    ],
                  ),
                ),
                if (widget.collectPassports) ...[
                  const SizedBox(height: AppSpace.sm + 4),
                  _passportPanel(),
                ],
                const SizedBox(height: AppSpace.sm + 4),
                classField,
              ]);
            }
            // Top-aligned: a field that grows an error message must
            // not drag its neighbours' baselines down with it. The
            // segment card's own Flex already does this — matching it.
            final wide = [
              _Stepper(
                  label: 'Adults',
                  icon: Icons.person_outline,
                  value: _adults,
                  min: 1,
                  onChanged: (v) => setState(() => _adults = v)),
              _Stepper(
                  label: 'Children',
                  icon: Icons.child_care_outlined,
                  value: _children,
                  onChanged: (v) => setState(() => _children = v)),
              _Stepper(
                  label: 'Infants',
                  icon: Icons.baby_changing_station_outlined,
                  value: _infants,
                  onChanged: (v) => setState(() => _infants = v)),
              classField,
            ];
            return Column(children: [
              Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final w in wide) ...[
                      Expanded(child: w),
                      if (w != wide.last)
                        const SizedBox(width: AppSpace.md),
                    ],
                  ]),
              if (widget.collectPassports) ...[
                const SizedBox(height: AppSpace.md),
                _passportPanel(),
              ],
            ]);
          }),
          const SizedBox(height: AppSpace.md),
          // Contact details.
          LayoutBuilder(builder: (context, c) {
            final compact = c.maxWidth < 760;
            final fields = [
              _labeled(
                Icons.badge_outlined,
                'FULL NAME *',
                TextFormField(
                  controller: _name,
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Required'
                      : null,
                  decoration: _dec('Your full name (required)'),
                ),
              ),
              _labeled(
                Icons.chat_outlined,
                'WHATSAPP NUMBER *',
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  validator: (v) {
                    final digits =
                        (v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
                    return digits.length < 10
                        ? 'Valid WhatsApp number required'
                        : null;
                  },
                  decoration: _dec('+92 3XX XXXXXXX (required)'),
                ),
              ),
              _labeled(
                Icons.mail_outline,
                'EMAIL ADDRESS *',
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) =>
                      (v == null || !v.contains('@') || !v.contains('.'))
                          ? 'Valid email required'
                          : null,
                  decoration: _dec('youremail@gmail.com (required)'),
                ),
              ),
            ];
            if (compact) {
              return Column(children: [
                for (final w in fields)
                  Padding(
                      padding:
                          const EdgeInsets.only(bottom: AppSpace.sm + 4),
                      child: w),
              ]);
            }
            return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              for (final w in fields) ...[
                Expanded(child: w),
                if (w != fields.last) const SizedBox(width: AppSpace.md),
              ],
            ]);
          }),
          const SizedBox(height: AppSpace.lg),
          // The page's ONE action should wear the page's colour.
          //
          // On the campaign this button was navy — a third identity
          // after the emerald ground and the gold hero CTA, on the
          // control the whole page exists to get pressed. `ctaColor`
          // defaults to today's ink800, so every other mount of this
          // form is byte-identical.
          FilledButton.icon(
            onPressed: _submitting ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: widget.ctaColor ?? AppColors.ink800,
              foregroundColor: widget.ctaOnColor ?? Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.pill)),
            ),
            icon: const Icon(Icons.send, size: 17),
            label: Text(_submitting ? 'Submitting…' : 'Submit Inquiry',
                style: AppType.button().copyWith(fontSize: 15)),
          ),
        ],
      ),
    );
  }

  /// One radius, every state.
  ///
  /// Only `border` and `enabledBorder` were specified, so focus and
  /// error fell through to the global theme and arrived at a DIFFERENT
  /// corner radius and an off-palette colour — the field visibly
  /// changed shape when you tapped into it.
  ///
  /// `helperText: ' '` permanently reserves the message line. Without
  /// it, the first validation error grows every failing field by ~20px
  /// and the whole form jumps under the reader's thumb at exactly the
  /// moment they are trying to read what went wrong.
  static InputDecoration _dec(String? hint) {
    OutlineInputBorder side(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: BorderSide(color: c, width: w));
    return InputDecoration(
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      helperText: ' ',
      helperStyle: const TextStyle(fontSize: 11, height: 1),
      errorStyle: const TextStyle(fontSize: 11, height: 1),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: side(AppColors.ink100),
      enabledBorder: side(AppColors.ink100),
      // 9.92:1 on white — the focused field is unmistakable without
      // resorting to a colour the palette does not contain.
      focusedBorder: side(AppColors.ink500, 2),
      errorBorder: side(AppColors.error, 1.5),
      focusedErrorBorder: side(AppColors.error, 2),
    );
  }


  static Widget _labeled(IconData icon, String label, Widget child) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(icon, size: 13, color: AppColors.ink500),
          const SizedBox(width: 5),
          Text(label,
              style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: AppColors.ink800)),
        ]),
        const SizedBox(height: 7),
        // The caption above a field is not the field's name: a screen
        // reader reads the control, not the text near it. Flutter fills
        // that gap from hintText — but ONLY while the field is empty, so
        // the name disappears the moment anyone types, and a field that
        // ships pre-filled never has one at all. Naming it here ties the
        // visible caption to the control permanently.
        Semantics(label: spokenLabel(label), child: child),
      ],
    );
  }
}

/// One flight segment: from + to (worldwide autocomplete) + date.
class _SegmentCard extends StatelessWidget {
  const _SegmentCard({
    super.key,
    required this.segment,
    required this.index,
    required this.showIndex,
    required this.onPickDate,
    required this.dateLabel,
    this.onRemove,
  });

  final _Segment segment;
  final int index;
  final bool showIndex;
  final VoidCallback onPickDate;
  final String dateLabel;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final fields = Flex(
      direction: wide ? Axis.horizontal : Axis.vertical,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: wide ? 3 : 0,
          child: _FlightInquirySectionState._labeled(
              Icons.flight_takeoff,
              'FROM',
              _PlaceField(
                  controller: segment.from,
                  focusNode: segment.fromFocus,
                  hint: 'City or country')),
        ),
        SizedBox(
            width: wide ? AppSpace.md : 0,
            height: wide ? 0 : AppSpace.sm + 4),
        Expanded(
          flex: wide ? 3 : 0,
          child: _FlightInquirySectionState._labeled(
              Icons.flight_land,
              'TO',
              _PlaceField(
                  controller: segment.to,
                  focusNode: segment.toFocus,
                  hint: 'Destination')),
        ),
        SizedBox(
            width: wide ? AppSpace.md : 0,
            height: wide ? 0 : AppSpace.sm + 4),
        Expanded(
          flex: wide ? 2 : 0,
          child: _FlightInquirySectionState._labeled(
            Icons.calendar_month_outlined,
            'TRAVEL DATE',
            SizedBox(
              width: double.infinity,
              child: FocusRing(
                radius: AppRadius.md,
                child: OutlinedButton(
                onPressed: onPickDate,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 15),
                  alignment: Alignment.centerLeft,
                  side: const BorderSide(color: AppColors.ink100),
                  shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(AppRadius.md)),
                ),
                child: Text(dateLabel,
                    style: AppType.bodySmall(
                        color: dateLabel == 'Travel date'
                            ? AppColors.textTertiary
                            : AppColors.textPrimary)),
              ),
              ),
            ),
          ),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: AppColors.ink50,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.ink200),
      ),
      child: showIndex
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('SEGMENT ${index + 1}',
                        style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.4,
                            color: AppColors.ink500)),
                    const Spacer(),
                    if (onRemove != null)
                      IconButton(
                        tooltip: 'Remove segment',
                        onPressed: onRemove,
                        icon: const Icon(Icons.close,
                            size: 16, color: AppColors.textTertiary),
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                fields,
              ],
            )
          : fields,
    );
  }
}

/// Autocomplete over every country and major city on Earth; free text
/// is also accepted for anything not in the list.
class _PlaceField extends StatelessWidget {
  const _PlaceField(
      {required this.controller,
      required this.focusNode,
      required this.hint});

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      textEditingController: controller,
      focusNode: focusNode,
      optionsBuilder: (value) {
        final q = value.text.trim().toLowerCase();
        if (q.length < 2) return const Iterable<String>.empty();
        return FlightData.places
            .where((p) => p.toLowerCase().contains(q))
            .take(8);
      },
      onSelected: (_) {},
      fieldViewBuilder:
          (context, textController, focus, onFieldSubmitted) {
        return TextFormField(
          controller: textController,
          focusNode: focus,
          onFieldSubmitted: (_) => onFieldSubmitted(),
          decoration: _FlightInquirySectionState._dec(hint),
        );
      },
      optionsViewBuilder: (context, onSelected, options) =>
          AutocompleteOptions(
              options: options,
              onSelected: onSelected,
              icon: Icons.place_outlined),
    );
  }
}

/// Compact airline avatar: bundled logo where available, monogram
/// roundel otherwise.
class _AirlineAvatar extends StatelessWidget {
  const _AirlineAvatar({required this.name, this.size = 26});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = FlightData.airlineLogo[name];
    if (asset != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.asset(asset,
            width: size, height: size, fit: BoxFit.contain),
      );
    }
    final letters = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty && RegExp(r'[A-Za-z]').hasMatch(w[0]))
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
          shape: BoxShape.circle, gradient: AppColors.inkGradient),
      // 'MF', not an airplane glyph: neither bundled face contains
      // U+2708, so it fell back to a runtime Noto download and drew a
      // box until that arrived. An avatar placeholder is initials.
      child: Text(letters.isEmpty ? 'MF' : letters,
          style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.36,
              fontWeight: FontWeight.w800)),
    );
  }
}

/// Airline field that opens a searchable, height-capped picker —
/// a 120-airline dropdown was unusable on the landing page.
class _AirlinePickerField extends StatelessWidget {
  const _AirlinePickerField(
      {required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String?> onChanged;

  Future<void> _open(BuildContext context) async {
    // '' = "Any airline"; null = dismissed without choosing.
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => const _AirlinePickerDialog(),
    );
    if (picked == null) return;
    onChanged(picked.isEmpty ? null : picked);
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => _open(context),
        child: Container(
          padding: const EdgeInsets.symmetric(
              horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.ink100),
          ),
          child: Row(
            children: [
              if (value != null) ...[
                _AirlineAvatar(name: value!, size: 22),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(value ?? 'Any airline',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodySmall(
                        color: value == null
                            ? AppColors.textTertiary
                            : AppColors.textPrimary)),
              ),
              const Icon(Icons.arrow_drop_down,
                  color: AppColors.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}

class _AirlinePickerDialog extends StatefulWidget {
  const _AirlinePickerDialog();

  @override
  State<_AirlinePickerDialog> createState() =>
      _AirlinePickerDialogState();
}

class _AirlinePickerDialogState extends State<_AirlinePickerDialog> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final matches = FlightData.airlines
        .where((a) => q.isEmpty || a.toLowerCase().contains(q))
        .toList(growable: false);
    return Dialog(
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 540),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.md, AppSpace.md, AppSpace.md, AppSpace.sm),
              child: TextField(
                controller: _search,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search airlines…',
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 19),
                  suffixIcon: q.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close, size: 17),
                          onPressed: () => setState(_search.clear),
                        ),
                  border: OutlineInputBorder(
                      borderRadius:
                          BorderRadius.circular(AppRadius.pill),
                      borderSide:
                          const BorderSide(color: AppColors.ink100)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius:
                          BorderRadius.circular(AppRadius.pill),
                      borderSide:
                          const BorderSide(color: AppColors.ink100)),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                ),
              ),
            ),
            const Divider(height: 1, color: AppColors.ink100),
            Expanded(
              child: matches.isEmpty
                  ? Center(
                      child: Text(
                          'No airline matches "$q" — use the '
                          '"Other airline" box instead.',
                          textAlign: TextAlign.center,
                          style: AppType.bodySmall(
                              color: AppColors.textTertiary)),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                          vertical: AppSpace.sm),
                      itemCount: matches.length + (q.isEmpty ? 1 : 0),
                      itemBuilder: (context, i) {
                        if (q.isEmpty && i == 0) {
                          return _row(
                            context,
                            leading: Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.ink50,
                                border: Border.all(
                                    color: AppColors.ink100),
                              ),
                              child: const Icon(Icons.flight,
                                  size: 14, color: AppColors.ink500),
                            ),
                            label: 'Any airline',
                            value: '',
                          );
                        }
                        final name = matches[i - (q.isEmpty ? 1 : 0)];
                        return _row(context,
                            leading: _AirlineAvatar(name: name),
                            label: name,
                            value: name);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context,
      {required Widget leading,
      required String label,
      required String value}) {
    return InkWell(
      onTap: () => Navigator.pop(context, value),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md + 2, vertical: 9),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall()),
            ),
          ],
        ),
      ),
    );
  }
}

/// One slim traveller row for the phone layout: label left, − n + right.
/// Same 44px touch targets and the same accessibility labels as
/// [_Stepper] — only the geometry differs, so a screen-reader user
/// hears identical controls on every screen size.
class _StepperLine extends StatelessWidget {
  const _StepperLine(
      {required this.label,
      required this.icon,
      required this.value,
      required this.onChanged,
      this.min = 0});

  final String label;
  final IconData icon;
  final int value;
  final int min;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData i, String action, VoidCallback? onTap) => Semantics(
          button: true,
          enabled: onTap != null,
          label: '$action one ${label.toLowerCase()}',
          excludeSemantics: true,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: Border.all(color: AppColors.ink100),
                  ),
                  child: Icon(i,
                      size: 15,
                      color: onTap == null
                          ? AppColors.ink300
                          : AppColors.ink800),
                ),
              ),
            ),
          ),
        );
    return Row(children: [
      Icon(icon, size: 15, color: AppColors.ink500),
      const SizedBox(width: 8),
      Expanded(
        child: Text(label,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.ink800)),
      ),
      btn(Icons.remove, 'Remove',
          value > min ? () => onChanged(value - 1) : null),
      SizedBox(
        width: 26,
        child: Semantics(
          label: '$value ${label.toLowerCase()}',
          excludeSemantics: true,
          child: Text('$value',
              textAlign: TextAlign.center,
              style: AppType.h3().copyWith(fontSize: 16)),
        ),
      ),
      btn(Icons.add, 'Add', value < 9 ? () => onChanged(value + 1) : null),
    ]);
  }
}

/// − value + stepper matching the reference design.
class _Stepper extends StatelessWidget {
  const _Stepper(
      {required this.label,
      required this.icon,
      required this.value,
      required this.onChanged,
      this.min = 0});

  final String label;
  final IconData icon;
  final int value;
  final int min;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    // A bare +/- disc says nothing on its own, and the count it steps
    // sits in a sibling Text the button does not own. Naming it after
    // the field ("Add one adult") is the only way a screen-reader user
    // knows which of the three steppers they are on.
    Widget btn(IconData i, String action, VoidCallback? onTap) => Semantics(
          button: true,
          enabled: onTap != null,
          label: '$action one ${label.toLowerCase()}',
          excludeSemantics: true,
          // The DISC stays 30px; the TARGET is 44.
          //
          // This is a hand-built InkWell rather than an IconButton, which
          // is why the sweep that gave every stepper a 44px minimum
          // missed it — and why it still measured 30x30 afterwards. The
          // reading was right; the guess that a nested semantics node was
          // reporting the icon was not.
          //
          // The circle is a deliberate visual size, so it keeps it. The
          // InkWell moves out to a 44px box with the disc centred inside,
          // which gives the thumb the fourteen pixels it was missing
          // without changing anything you can see.
          child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(color: AppColors.ink100),
                ),
                // Disabled was ink100 on white — 1.32:1, invisible.
                // A limit the user cannot see reads as a broken button.
                // ink300 measures 3.1:1, which is the AA floor for a
                // disabled control and is legibly "off" rather than
                // absent.
                child: Icon(i,
                    size: 15,
                    color: onTap == null
                        ? AppColors.ink300
                        : AppColors.ink800),
              ),
            ),
          ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(AppSpace.sm + 4),
      decoration: BoxDecoration(
        color: AppColors.ink50,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.ink200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 13, color: AppColors.ink500),
            const SizedBox(width: 5),
            Text(label,
                style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: AppColors.ink800)),
          ]),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              btn(Icons.remove, 'Remove',
                  value > min ? () => onChanged(value - 1) : null),
              Semantics(
                label: '$value ${label.toLowerCase()}',
                excludeSemantics: true,
                child: Text('$value',
                    style: AppType.h3().copyWith(fontSize: 16)),
              ),
              btn(Icons.add, 'Add',
                  value < 9 ? () => onChanged(value + 1) : null),
            ],
          ),
        ],
      ),
    );
  }
}


/// A promotion's carrier, shown as a fact rather than a choice.
class _LockedAirline extends StatelessWidget {
  const _LockedAirline({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.line),
      ),
      alignment: Alignment.centerLeft,
      child: Row(children: [
        const Icon(Icons.verified_outlined, size: 18, color: AppColors.gold700),
        const SizedBox(width: 8),
        Expanded(
          child: Semantics(
            label: 'Airline: $name',
            child: Text(name,
                style: AppType.body(color: AppColors.ink900)
                    .copyWith(fontWeight: FontWeight.w600)),
          ),
        ),
      ]),
    );
  }
}

/// The one thing a visitor most needs to understand before they fill
/// this in: nobody is booking a seat here, a person is quoting them.
///
/// ── WHY IT LOOKS LIKE THIS ────────────────────────────────────────────
///
/// It used to be a pale wash box with a grey paragraph and a generic
/// (i) — the visual language of small print, which is the language
/// people have been trained to skip. Two things were wrong with that.
///
/// It buried the good news. "Not live ticketing" is a limitation; "a
/// human comes back to you inside the hour with a real fare, and you pay
/// nothing until it is confirmed in writing" is a REASON TO USE US, and
/// it was written as an apology.
///
/// And it made the honest disclosure easy to miss, which is the opposite
/// of honest. A customer who skims past it and then expects an instant
/// e-ticket has been misled by design, however true the sentence was.
///
/// So it leads with the promise, in the brand navy, and keeps the
/// limitation plainly in the second line where it cannot be missed. The
/// three chips are the questions people actually ask before typing:
/// how fast, how will you reach me, and when do I pay.
///
/// Deliberately still. A panel that animates every time the form
/// rebuilds is noise, and the motion guard would be right to fail it.
class _QuotedByAPersonNotice extends StatelessWidget {
  const _QuotedByAPersonNotice();

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    return Container(
      padding: EdgeInsets.fromLTRB(
          narrow ? 16 : 20, narrow ? 16 : 18, narrow ? 16 : 20, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.ink800, AppColors.ink950],
        ),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.rest,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: AppColors.gold300.withValues(alpha: 0.18),
                shape: BoxShape.circle,
                border: Border.all(
                    color: AppColors.gold300.withValues(alpha: 0.55)),
              ),
              child: const Icon(Icons.support_agent,
                  size: 17, color: AppColors.gold300),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text('QUOTED BY A PERSON, NOT A ROBOT',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.eyebrow(color: AppColors.gold300)
                      .copyWith(fontSize: 10.5, letterSpacing: 1.3)),
            ),
          ]),
          const SizedBox(height: 12),
          Text(
              'Tell us the flights you need — our ticketing team comes '
              'back with the real fare.',
              style: AppType.h3(color: Colors.white)
                  .copyWith(fontSize: narrow ? 16 : 18, height: 1.35)),
          const SizedBox(height: 8),
          // The limitation, stated plainly and NOT in grey small print.
          Text(
              'This is not live air-ticketing: nothing is booked or '
              'charged here. Add every segment you need, and check your '
              'contact details are right — that is where the quote goes.',
              style: AppType.bodySmall(color: Colors.white)
                  .copyWith(height: 1.5)),
          const SizedBox(height: 14),
          // LayoutBuilder, not a bare Wrap: a chip sizes itself to its
          // label, and a label wider than the phone it is on overflows
          // the row rather than wrapping. Handing each chip the width it
          // may occupy is what makes the longest one degrade gracefully
          // on a 320px screen instead of painting a debug stripe.
          LayoutBuilder(
            builder: (context, box) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (icon, label) in const [
                  (Icons.schedule, 'Reply in ~1 hour'),
                  (Icons.chat_bubble_outline, 'WhatsApp or email'),
                  (Icons.lock_outline, 'No payment until confirmed'),
                ])
                  _NoticeChip(icon, label, maxWidth: box.maxWidth),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One reassurance, sized to be read at a glance on a phone.
class _NoticeChip extends StatelessWidget {
  const _NoticeChip(this.icon, this.label, {required this.maxWidth});

  final IconData icon;
  final String label;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: AppColors.gold300),
        const SizedBox(width: 6),
        Flexible(
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.bodySmall(color: Colors.white)
                  .copyWith(fontSize: 11.5, fontWeight: FontWeight.w600)),
        ),
      ]),
      ),
    );
  }
}
