import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/focus_ring.dart';
import '../../core/utils/export/pdf_lazy.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/section_header.dart';
import '../../data/models/hotel_procurement.dart';
import '../../data/models/procurement.dart';
import '../../data/request_number.dart';
import '../../data/submit_request.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Generalized procurement request form: the same vendor-network engine
/// the Hotel Desk runs, for TRANSPORT and AIR TICKETS. Every submission
/// files an MF-REQ- reference into the shared procurement pipeline,
/// distributes to that desk's vendors, and is trackable with the same
/// public tracker.
/// ─────────────────────────────────────────────────────────────────────────

class ServiceRequestSection extends StatefulWidget {
  const ServiceRequestSection({super.key, required this.service});

  /// 'transport' or 'flight'.
  final String service;

  @override
  State<ServiceRequestSection> createState() =>
      _ServiceRequestSectionState();
}

class _ServiceRequestSectionState extends State<ServiceRequestSection> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _notes = TextEditingController();
  DateTime _date = DateTime.now().add(const Duration(days: 14));
  int _pax = 2;
  String _option = '';
  bool _submitting = false;
  String? _doneNumber;

  bool get _isFlight => widget.service == 'flight';

  List<String> get _options => _isFlight
      ? const ['Economy', 'Business', 'Group fare', 'Umrah fare']
      : const ['Car (up to 4)', 'SUV (up to 7)', 'Van (up to 7)',
          'Coaster (up to 22)', 'Bus'];


  @override
  void initState() {
    super.initState();
    // Warm the counter so the submit's number transaction is nearly
    // free — part of the sub-second submission contract.
    prewarmRequestCounter();
    _option = _options.first;
    if (_isFlight) {
      _from.text = 'Lahore';
      _to.text = 'Jeddah';
    } else {
      _from.text = 'Jeddah Airport';
      _to.text = 'Makkah Hotel';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _from.dispose();
    _to.dispose();
    _notes.dispose();
    super.dispose();
  }

  String get _summary =>
      '${_isFlight ? 'Air ticket' : 'Transport'} request'
      '${_doneNumber == null ? '' : ' $_doneNumber'}:\n'
      '• Route: ${_from.text.trim()} › ${_to.text.trim()}\n'
      '• Date: ${DateFormat('d MMM yyyy').format(_date)}\n'
      '• Travelers: $_pax\n'
      '• ${_isFlight ? 'Cabin' : 'Vehicle'}: $_option\n'
      '• Name: ${_name.text.trim()}'
      '${_notes.text.trim().isEmpty ? '' : '\n• Notes: ${_notes.text.trim()}'}';

  Future<void> _submit() async {
    // Ten digits at least — "+92 300" is seven characters and no number.
    // The ticketing, marketing and booking forms already ask for ten.
    if (_name.text.trim().isEmpty ||
        _phone.text.replaceAll(RegExp(r'[^0-9]'), '').length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Please add your name and WhatsApp number.')));
      return;
    }
    setState(() => _submitting = true);
    final now = DateTime.now();
    // One reference format for every service. A per-service prefix meant
    // the tracker had to teach customers which letters their enquiry got.
    //
    // The FAST path (shared helper): number + the one procurement write
    // awaited, the tracking mirror deferred — confirmation in about a
    // second, per the performance brief.
    final route = '${_from.text.trim()} › ${_to.text.trim()}';
    final digits = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    String number;
    try {
      final outcome = await submitProcurementRequest(
        now: now,
        requestDoc: (n) => HotelRequest(
          service: widget.service,
          number: n,
          customerName: _name.text.trim(),
          phone: _phone.text.trim(),
          // Lower-cased: the My Account hub matches on the token's email, which Firebase keeps in lower case.
          email: _email.text.trim().toLowerCase(),
          country: _isFlight ? 'Flights' : 'Saudi Arabia',
          city: route,
          hotelName: _option,
          checkIn: _date,
          checkOut: _date,
          adults: _pax,
          notes: _notes.text.trim(),
          timeline: [
            StatusEvent(status: RequestStatus.newRequest.id, at: now),
          ],
          createdAt: now,
        ).toMap()
          // `_option` is a CABIN on a flight and a VEHICLE on a
          // transfer, and it was only ever written to `hotelName`. The
          // flight row reads that as a cabin fallback, so flights were
          // fine — but the transport row reads `vehicleType`, which
          // nothing set, so every transport request from this form
          // reached the supplier with an EMPTY Vehicle type. They were
          // being asked to price a transfer without being told whether
          // it is a car or a coach.
          ..addAll(_isFlight
              ? <String, dynamic>{'cabin': _option}
              : <String, dynamic>{
                  'vehicleType': _option,
                  // The route belongs in `route` as well as `city`: the
                  // transport row shows City / Sector and Route as
                  // separate columns, and both were being handed the
                  // same "A → B" string.
                  'route': route,
                  'dates': _date.toUtc().toIso8601String(),
                  'pax': _pax,
                }),
        statusMirror: (n) => {
          'status': RequestStatus.newRequest.id,
          'hotel': '$_option · $route',
          'city': route,
          'phoneKey': digits.length > 9
              ? digits.substring(digits.length - 9)
              : digits,
          'updatedAt': now.toUtc().toIso8601String(),
        },
      );
      number = outcome.number;
    } catch (_) {
      // Offline backend — the WhatsApp brief still files the request.
      number = offlineRequestNumber(now: now);
    }
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _doneNumber = number;
    });
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: AppColors.paper,
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide:
              const BorderSide(color: AppColors.gold500, width: 1.6),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_doneNumber != null) return _success();
    return ContentContainer(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.ink200, width: 1.2),
          boxShadow: AppShadows.rest,
        ),
        padding: const EdgeInsets.all(AppSpace.lg + 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              eyebrow: _isFlight
                  ? 'Fare quotation request'
                  : 'Transfer quotation request',
              title: _isFlight
                  ? 'Every Airline Partner, One Request'
                  : 'Every Fleet Partner, One Request',
              subtitle: _isFlight
                  ? 'Your route goes to our whole ticketing network at '
                      'once. We compare every fare and confirm the best '
                      'one with you, usually the same day.'
                  : 'Your transfer goes to our whole Saudi fleet network '
                      'at once. We compare every offer and confirm the '
                      'best one with you.',
            ),
            const SizedBox(height: AppSpace.lg),
            // Fields size to the column, not to a number typed once for
            // a desktop mock.
            //
            // These were hard-coded at 210 / 180 / 240 / 280px inside a
            // Wrap. On a 390px phone the content column is about 318px,
            // so a 210px "From" sat with 108px of dead row beside it and
            // every input read as cut short rather than as deliberately
            // narrow — on the page where this company takes its ticket
            // requests, from the device most of its customers use.
            //
            // Below 520 the column is too narrow to pair anything, so
            // each field takes the whole width; above it the original
            // rhythm is untouched.
            LayoutBuilder(builder: (context, c) {
              final narrow = c.maxWidth < 520;
              double w(double desktop) => narrow ? c.maxWidth : desktop;
              return Wrap(
              spacing: AppSpace.sm + 4,
              runSpacing: AppSpace.sm + 4,
              children: [
                SizedBox(
                  width: w(210),
                  child: TextField(
                    controller: _from,
                    decoration: _dec('From'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
                SizedBox(
                  width: w(210),
                  child: TextField(
                    controller: _to,
                    decoration: _dec('To'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
                SizedBox(
                  width: w(180),
                  child: FocusRing(
                    radius: AppRadius.md,
                    child: InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _date,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now()
                            .add(const Duration(days: 540)),
                      );
                      if (picked != null) {
                        setState(() => _date = picked);
                      }
                    },
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: InputDecorator(
                      decoration: _dec('Date'),
                      child: Row(children: [
                        const Icon(Icons.event,
                            size: 16, color: AppColors.ink500),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                              DateFormat('d MMM yyyy').format(_date),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.body(
                                      color: AppColors.ink900)
                                  .copyWith(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700)),
                        ),
                      ]),
                    ),
                  ),
                  ),
                ),
                SizedBox(
                  // Full width on a phone like every field above it; its
                  // intrinsic ~180px otherwise.
                  width: narrow ? c.maxWidth : null,
                  child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.paper,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: Row(
                      mainAxisSize:
                          narrow ? MainAxisSize.max : MainAxisSize.min,
                      children: [
                    Text('Travelers',
                        style: AppType.bodySmall().copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w700)),
                    IconButton(
                      onPressed: _pax > 1
                          ? () => setState(() => _pax--)
                          : null,
                      icon: const Icon(Icons.remove, size: 15),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
                    ),
                    Text('$_pax',
                        style: AppType.h3().copyWith(fontSize: 14)),
                    IconButton(
                      onPressed: _pax < 45
                          ? () => setState(() => _pax++)
                          : null,
                      icon: const Icon(Icons.add, size: 15),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
                    ),
                  ]),
                ),
                ),
              ],
            );
            }),
            const SizedBox(height: AppSpace.md),
            Text(_isFlight ? 'Cabin / fare type' : 'Vehicle',
                style: AppType.h3().copyWith(fontSize: 14)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final o in _options)
                FocusRing(
                  child: InkWell(
                  onTap: () => setState(() => _option = o),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                      gradient:
                          o == _option ? AppColors.inkGradient : null,
                      color: o == _option ? null : AppColors.paper,
                      borderRadius:
                          BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                          color: o == _option
                              ? AppColors.ink800
                              : AppColors.line),
                    ),
                    child: Text(o,
                        style: AppType.button().copyWith(
                            fontSize: 12.5,
                            color: o == _option
                                ? Colors.white
                                : AppColors.ink700)),
                  ),
                  ),
                ),
            ]),
            const SizedBox(height: AppSpace.md),
            LayoutBuilder(builder: (context, c) {
              final narrow = c.maxWidth < 520;
              double w(double desktop) => narrow ? c.maxWidth : desktop;
              return Wrap(
              spacing: AppSpace.sm + 4,
              runSpacing: AppSpace.sm + 4,
              children: [
                SizedBox(
                  width: w(210),
                  child: TextField(
                    controller: _name,
                    decoration: _dec('Your name'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
                SizedBox(
                  width: w(210),
                  child: TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: _dec('WhatsApp number'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
                SizedBox(
                  width: w(240),
                  child: TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration:
                        _dec('Email (for written confirmation)'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
                SizedBox(
                  width: w(280),
                  child: TextField(
                    controller: _notes,
                    decoration: _dec('Notes (optional)'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
              ],
            );
            }),
            const SizedBox(height: AppSpace.lg),
            if (_submitting)
              const Padding(
                padding: EdgeInsets.all(8),
                child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 3)),
              )
            else
              GoldButton(
                label: _isFlight
                    ? 'Request Fare Quotes'
                    : 'Request Transfer Quotes',
                icon: _isFlight
                    ? Icons.flight_takeoff
                    : Icons.airport_shuttle_outlined,
                onPressed: _submit,
              ),
            const SizedBox(height: AppSpace.sm2),
            Text(
              'No payment now. You get a request number instantly and '
              'our best confirmed quote on WhatsApp.',
              style: AppType.bodySmall(color: AppColors.textTertiary)
                  .copyWith(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _success() {
    return ContentContainer(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.ink200, width: 1.2),
          boxShadow: AppShadows.rest,
        ),
        padding: const EdgeInsets.all(AppSpace.xl),
        child: Column(children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.success.withValues(alpha: 0.12),
              border: Border.all(
                  color: AppColors.success.withValues(alpha: 0.5)),
            ),
            child: const Icon(Icons.check_rounded,
                size: 34, color: AppColors.success),
          ),
          const SizedBox(height: AppSpace.md),
          Text('Request received', style: AppType.h2()),
          const SizedBox(height: 6),
          // Same web gap as the flight form: SelectableText is silent
          // to screen readers unless wrapped.
          Semantics(
            label: 'Your request number: $_doneNumber',
            child: SelectableText('Your request number: $_doneNumber',
                style: AppType.h3(color: AppColors.gold700)
                    .copyWith(fontSize: 16)),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Text(
              'Our ${_isFlight ? 'ticketing' : 'transport'} desk is '
              'collecting quotes from every partner now. Expect the '
              'best confirmed offer on WhatsApp, usually within hours.',
              textAlign: TextAlign.center,
              style: AppType.body(),
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          Wrap(
            spacing: AppSpace.sm + 4,
            runSpacing: AppSpace.sm + 4,
            alignment: WrapAlignment.center,
            children: [
              GoldButton(
                label: 'Share on WhatsApp',
                icon: Icons.chat,
                onPressed: () => openWhatsApp(
                    message: 'Assalam o Alaikum!\n$_summary'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: _doneNumber!));
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Request ID copied.')));
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ink800,
                  side: const BorderSide(color: AppColors.ink200),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 22, vertical: 16),
                ),
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('Copy Request ID'),
              ),
              OutlinedButton.icon(
                onPressed: () => LazyPdf.exportPdf(
                  context,
                  '${_isFlight ? 'Fare' : 'Transfer'} Quotation Request '
                  '$_doneNumber',
                  const ['Field', 'Detail'],
                  [
                    ['Request ID', _doneNumber!],
                    ['Route', '${_from.text.trim()} › ${_to.text.trim()}'],
                    ['Date', DateFormat('d MMM yyyy').format(_date)],
                    ['Travelers', '$_pax'],
                    [_isFlight ? 'Cabin / fare' : 'Vehicle', _option],
                    ['Name', _name.text.trim()],
                  ],
                  note: 'Quotation request received — our '
                      '${_isFlight ? 'ticketing' : 'transport'} desk is '
                      'collecting offers from the partner network.',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ink800,
                  side: const BorderSide(color: AppColors.ink200),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 22, vertical: 16),
                ),
                icon: const Icon(Icons.download_outlined, size: 16),
                label: const Text('Download Receipt (PDF)'),
              ),
              OutlinedButton.icon(
                onPressed: () => setState(() => _doneNumber = null),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ink800,
                  side: const BorderSide(color: AppColors.ink200),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 22, vertical: 16),
                ),
                icon: const Icon(Icons.travel_explore, size: 16),
                label: const Text('Continue Browsing'),
              ),
            ],
          ),
        ]),
      ),
    );
  }
}
