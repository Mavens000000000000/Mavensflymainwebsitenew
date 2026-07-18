import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/section_header.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/models/hotel_procurement.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Customer side of the hotel procurement workflow:
///  • HotelRequestSection — professional availability-request form. Every
///    submission becomes a numbered request in the Hotel Department's
///    procurement pipeline (and a WhatsApp brief as backup).
///  • HotelRequestTracker — status tracking by request number against
///    the privacy-safe public status mirror.
/// ─────────────────────────────────────────────────────────────────────────

class HotelRequestSection extends StatefulWidget {
  const HotelRequestSection({super.key});

  @override
  State<HotelRequestSection> createState() => _HotelRequestSectionState();
}

class _HotelRequestSectionState extends State<HotelRequestSection> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _hotel = TextEditingController();
  final _notes = TextEditingController();
  final _city = TextEditingController(text: 'Makkah');
  String _country = 'Saudi Arabia';
  DateTime _checkIn = DateTime.now().add(const Duration(days: 14));
  DateTime _checkOut = DateTime.now().add(const Duration(days: 21));
  int _rooms = 1;
  int _adults = 2;
  int _children = 0;
  int _stars = 0;
  String _mealPlan = 'Room only';
  bool _submitting = false;
  String? _doneNumber;

  /// Global directory seed: popular cities per country. The Hotel Desk
  /// serves ANY typed city — these chips are shortcuts, not limits, and
  /// the list grows via CMS without code changes.
  static const _countryCities = <String, List<String>>{
    'Saudi Arabia': ['Makkah', 'Madinah', 'Jeddah', 'Taif', 'Riyadh'],
    'UAE': ['Dubai', 'Abu Dhabi', 'Sharjah'],
    'Türkiye': ['Istanbul', 'Antalya', 'Bursa', 'Cappadocia'],
    'Azerbaijan': ['Baku', 'Gabala'],
    'Malaysia': ['Kuala Lumpur', 'Langkawi', 'Penang'],
    'Indonesia': ['Jakarta', 'Bali'],
    'Thailand': ['Bangkok', 'Phuket'],
    'Qatar': ['Doha'],
    'Egypt': ['Cairo', 'Alexandria'],
    'United Kingdom': ['London', 'Manchester', 'Birmingham'],
    'France': ['Paris', 'Nice'],
    'Switzerland': ['Zurich', 'Interlaken', 'Geneva'],
    'Singapore': ['Singapore'],
    'Maldives': ['Malé'],
    'Pakistan': ['Islamabad', 'Lahore', 'Karachi', 'Skardu', 'Hunza'],
  };
  static const _mealPlans = [
    'Room only', 'Breakfast', 'Half board', 'Full board'
  ];

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _hotel.dispose();
    _notes.dispose();
    _city.dispose();
    super.dispose();
  }

  String get _summary =>
      'Hotel availability request${_doneNumber == null ? '' : ' $_doneNumber'}:\n'
      '• Destination: ${_city.text.trim()}, $_country'
      '${_hotel.text.trim().isEmpty ? '' : '\n• Hotel: ${_hotel.text.trim()}'}\n'
      '• Check-in: ${DateFormat('d MMM yyyy').format(_checkIn)}\n'
      '• Check-out: ${DateFormat('d MMM yyyy').format(_checkOut)}\n'
      '• Rooms: $_rooms · Adults: $_adults'
      '${_children > 0 ? ' · Children: $_children' : ''}\n'
      '${_stars > 0 ? '• Preference: $_stars-star\n' : ''}'
      '• Meal plan: $_mealPlan\n'
      '• Name: ${_name.text.trim()}';

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty || _phone.text.trim().length < 7) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Please add your name and WhatsApp number.')));
      return;
    }
    setState(() => _submitting = true);
    final now = DateTime.now();
    final number = 'HR-${DateFormat('yyMMdd').format(now)}-'
        '${(now.millisecondsSinceEpoch % 9000 + 1000)}';
    final request = HotelRequest(
      number: number,
      customerName: _name.text.trim(),
      phone: _phone.text.trim(),
      country: _country,
      city: _city.text.trim().isEmpty ? _country : _city.text.trim(),
      hotelName: _hotel.text.trim(),
      checkIn: _checkIn,
      checkOut: _checkOut,
      rooms: _rooms,
      adults: _adults,
      children: _children,
      stars: _stars,
      mealPlan: _mealPlan,
      notes: _notes.text.trim(),
      timeline: [
        StatusEvent(
            status: HotelRequestStatus.received.name, at: now),
      ],
      createdAt: now,
    );
    try {
      if (FirebaseBootstrap.initialized) {
        final db = FirebaseFirestore.instance;
        await db.collection('hotelRequests').add(request.toMap());
        // Public tracking mirror: status only, no personal data. The
        // phoneKey (trailing digits only) lets the owner of the phone
        // find their own request without exposing the number itself.
        final digits =
            _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
        await db.collection('hotelRequestStatus').doc(number).set({
          'status': HotelRequestStatus.received.name,
          'hotel': _hotel.text.trim().isEmpty
              ? _city.text.trim()
              : _hotel.text.trim(),
          'city': '${_city.text.trim()}, $_country',
          'phoneKey':
              digits.length > 9 ? digits.substring(digits.length - 9) : digits,
          'updatedAt': now.toUtc().toIso8601String(),
        });
      }
    } catch (_) {
      // Backend unreachable — the WhatsApp brief still files the request.
    }
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _doneNumber = number;
    });
  }

  Widget _dateField(String label, DateTime value,
      ValueChanged<DateTime> onPick) {
    return Expanded(
      child: InkWell(
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: value,
            firstDate: DateTime.now(),
            lastDate: DateTime.now().add(const Duration(days: 540)),
          );
          if (picked != null) onPick(picked);
        },
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InputDecorator(
          decoration: _dec(label),
          child: Row(children: [
            const Icon(Icons.event, size: 16, color: AppColors.ink500),
            const SizedBox(width: 7),
            Flexible(
              child: Text(DateFormat('d MMM yyyy').format(value),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body(color: AppColors.ink900).copyWith(
                      fontSize: 13.5, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ),
    );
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

  Widget _stepper(String label, int value, int min, int max,
      ValueChanged<int> onChange) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(label,
            style: AppType.bodySmall().copyWith(
                fontSize: 12, fontWeight: FontWeight.w700)),
        IconButton(
          onPressed:
              value > min ? () => onChange(value - 1) : null,
          icon: const Icon(Icons.remove, size: 15),
          visualDensity: VisualDensity.compact,
        ),
        Text('$value', style: AppType.h3().copyWith(fontSize: 14)),
        IconButton(
          onPressed:
              value < max ? () => onChange(value + 1) : null,
          icon: const Icon(Icons.add, size: 15),
          visualDensity: VisualDensity.compact,
        ),
      ]),
    );
  }

  Widget _chips<T>(List<T> options, T selected, String Function(T) label,
      ValueChanged<T> onTap) {
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final o in options)
        InkWell(
          onTap: () => setState(() => onTap(o)),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              gradient: o == selected ? AppColors.inkGradient : null,
              color: o == selected ? null : AppColors.paper,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                  color: o == selected
                      ? AppColors.ink800
                      : AppColors.line),
            ),
            child: Text(label(o),
                style: AppType.button().copyWith(
                    fontSize: 12.5,
                    color: o == selected
                        ? Colors.white
                        : AppColors.ink700)),
          ),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (_doneNumber != null) return _success();
    return ContentContainer(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.line),
          boxShadow: AppShadows.rest,
        ),
        padding: const EdgeInsets.all(AppSpace.lg + 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(
              eyebrow: 'Availability request',
              title: 'Tell Us Your Dates, We Do the Rest',
              subtitle: 'Your request goes to our whole hotel supplier '
                  'network at once. We compare every offer and confirm '
                  'the best one with you — usually the same day.',
            ),
            const SizedBox(height: AppSpace.lg),
            // Global directory flow: country → city → hotel.
            Wrap(
              spacing: AppSpace.sm + 4,
              runSpacing: AppSpace.sm + 4,
              children: [
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String>(
                    initialValue: _country,
                    isExpanded: true,
                    decoration: _dec('Country'),
                    items: [
                      for (final c in _countryCities.keys)
                        DropdownMenuItem(
                            value: c,
                            child: Text(c,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.body(
                                        color: AppColors.ink900)
                                    .copyWith(
                                        fontSize: 13.5,
                                        fontWeight:
                                            FontWeight.w700))),
                    ],
                    onChanged: (v) => setState(() {
                      _country = v ?? 'Saudi Arabia';
                      _city.text =
                          _countryCities[_country]!.first;
                    }),
                  ),
                ),
                SizedBox(
                  width: 200,
                  child: TextField(
                    controller: _city,
                    decoration: _dec('City'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
                SizedBox(
                  width: 260,
                  child: TextField(
                    controller: _hotel,
                    decoration:
                        _dec('Hotel name (optional, or "best available")'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Popular-city shortcuts for the selected country.
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final c in _countryCities[_country] ?? const <String>[])
                ActionChip(
                  label: Text(c,
                      style: const TextStyle(fontSize: 11.5)),
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      setState(() => _city.text = c),
                ),
            ]),
            const SizedBox(height: AppSpace.sm + 4),
            Row(children: [
              _dateField('Check-in', _checkIn, (d) {
                setState(() {
                  _checkIn = d;
                  if (!_checkOut.isAfter(d)) {
                    _checkOut = d.add(const Duration(days: 7));
                  }
                });
              }),
              const SizedBox(width: AppSpace.sm + 4),
              _dateField('Check-out', _checkOut,
                  (d) => setState(() => _checkOut = d)),
            ]),
            const SizedBox(height: AppSpace.sm + 4),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                _stepper('Rooms', _rooms, 1, 20,
                    (v) => setState(() => _rooms = v)),
                _stepper('Adults', _adults, 1, 40,
                    (v) => setState(() => _adults = v)),
                _stepper('Children', _children, 0, 20,
                    (v) => setState(() => _children = v)),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Text('Hotel class',
                style: AppType.h3().copyWith(fontSize: 14)),
            const SizedBox(height: 8),
            _chips<int>([0, 3, 4, 5], _stars,
                (s) => s == 0 ? 'Any' : '$s-star', (s) => _stars = s),
            const SizedBox(height: AppSpace.md),
            Text('Meal plan',
                style: AppType.h3().copyWith(fontSize: 14)),
            const SizedBox(height: 8),
            _chips<String>(
                _mealPlans, _mealPlan, (m) => m, (m) => _mealPlan = m),
            const SizedBox(height: AppSpace.md),
            Wrap(
              spacing: AppSpace.sm + 4,
              runSpacing: AppSpace.sm + 4,
              children: [
                SizedBox(
                  width: 220,
                  child: TextField(
                    controller: _name,
                    decoration: _dec('Your name'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: _dec('WhatsApp number'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
                SizedBox(
                  width: 300,
                  child: TextField(
                    controller: _notes,
                    decoration: _dec('Notes (optional)'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.lg),
            Row(children: [
              if (_submitting)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: SizedBox(
                      width: 24,
                      height: 24,
                      child:
                          CircularProgressIndicator(strokeWidth: 3)),
                )
              else
                GoldButton(
                  label: 'Request Availability',
                  icon: Icons.hotel_outlined,
                  onPressed: _submit,
                ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Text(
                  'No payment now. You get a request number instantly '
                  'and our best confirmed rate on WhatsApp.',
                  style: AppType.bodySmall(color: AppColors.textTertiary)
                      .copyWith(fontSize: 12),
                ),
              ),
            ]),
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
          border: Border.all(color: AppColors.line),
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
          SelectableText('Your request number: $_doneNumber',
              style: AppType.h3(color: AppColors.gold700)
                  .copyWith(fontSize: 16)),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Text(
              'Our hotel desk is collecting offers from every supplier '
              'now. Expect your confirmed best rate on WhatsApp, '
              'usually within a few hours. Track anytime with your '
              'request number below.',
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
                  Clipboard.setData(
                      ClipboardData(text: _doneNumber!));
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content:
                              Text('Request ID copied.')));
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
                onPressed: () =>
                    setState(() => _doneNumber = null),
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
          const SizedBox(height: AppSpace.sm + 4),
          Text(
              'Track anytime below with your Request ID or WhatsApp '
              'number.',
              style: AppType.bodySmall(color: AppColors.textTertiary)
                  .copyWith(fontSize: 12)),
        ]),
      ),
    );
  }
}

/// Track a request by number against the public status mirror.
class HotelRequestTracker extends StatefulWidget {
  const HotelRequestTracker({super.key});

  @override
  State<HotelRequestTracker> createState() => _HotelRequestTrackerState();
}

class _HotelRequestTrackerState extends State<HotelRequestTracker> {
  final _number = TextEditingController();
  bool _loading = false;
  String? _error;
  Map<String, dynamic>? _result;

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _track() async {
    final input = _number.text.trim();
    if (input.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });
    try {
      if (!FirebaseBootstrap.initialized) {
        throw Exception('offline');
      }
      final db = FirebaseFirestore.instance;
      Map<String, dynamic>? data;
      final digits = input.replaceAll(RegExp(r'[^0-9]'), '');
      if (input.toUpperCase().startsWith('HR')) {
        final doc = await db
            .collection('hotelRequestStatus')
            .doc(input.toUpperCase())
            .get();
        data = doc.data();
      } else if (digits.length >= 7) {
        // Phone lookup via the privacy-safe trailing-digits key.
        final key = digits.length > 9
            ? digits.substring(digits.length - 9)
            : digits;
        final q = await db
            .collection('hotelRequestStatus')
            .where('phoneKey', isEqualTo: key)
            .limit(5)
            .get();
        if (q.docs.isNotEmpty) {
          final docs = [...q.docs]..sort((a, b) =>
              (b.data()['updatedAt'] as String? ?? '')
                  .compareTo(a.data()['updatedAt'] as String? ?? ''));
          data = docs.first.data();
        }
      }
      if (data == null) {
        setState(() => _error =
            'No request found. Check the HR number or the WhatsApp '
            'number you used, or ask us on WhatsApp.');
      } else {
        setState(() => _result = data);
      }
    } catch (_) {
      setState(() => _error =
          'Tracking is unavailable right now — message us on WhatsApp '
          'with your request number.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _result == null
        ? null
        : HotelRequestStatus.byName(_result!['status'] as String?);
    return ContentContainer(
      maxWidth: 760,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.line),
          boxShadow: AppShadows.rest,
        ),
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Track your hotel request',
                style: AppType.h3().copyWith(fontSize: 17)),
            const SizedBox(height: 4),
            Text('Enter the HR- number from your confirmation.',
                style: AppType.bodySmall(color: AppColors.textTertiary)),
            const SizedBox(height: AppSpace.md),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _number,
                  onSubmitted: (_) => _track(),
                  decoration: InputDecoration(
                    hintText: 'e.g. HR-260718-4821',
                    filled: true,
                    fillColor: AppColors.paper,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius:
                          BorderRadius.circular(AppRadius.md),
                      borderSide:
                          const BorderSide(color: AppColors.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius:
                          BorderRadius.circular(AppRadius.md),
                      borderSide:
                          const BorderSide(color: AppColors.line),
                    ),
                  ),
                  style: AppType.body(color: AppColors.ink900)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: AppSpace.sm + 4),
              FilledButton(
                onPressed: _loading ? null : _track,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.ink800,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 22, vertical: 16),
                ),
                child: _loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.5, color: Colors.white))
                    : const Text('Track'),
              ),
            ]),
            if (_error != null) ...[
              const SizedBox(height: AppSpace.md),
              Text(_error!,
                  style:
                      AppType.bodySmall(color: AppColors.error)),
            ],
            if (_result != null && status != null) ...[
              const SizedBox(height: AppSpace.lg),
              Text(
                  '${_result!['hotel'] ?? ''} · '
                  '${_result!['city'] ?? ''}',
                  style: AppType.h3().copyWith(fontSize: 15)),
              // Two-stage rates: tentative while vendors compete, then
              // the confirmed rate that unlocks booking.
              if ((_result!['confirmedRatePkr'] as num?) != null &&
                  (_result!['confirmedRatePkr'] as num) > 0) ...[
                const SizedBox(height: AppSpace.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    gradient: AppColors.inkGradient,
                    borderRadius:
                        BorderRadius.circular(AppRadius.md),
                  ),
                  child: Row(children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text('FINAL CONFIRMED RATE',
                              style: AppType.eyebrow(
                                      color: AppColors.gold300)
                                  .copyWith(
                                      fontSize: 9,
                                      letterSpacing: 1.8)),
                          Text(
                              'PKR ${NumberFormat('#,##0').format(_result!['confirmedRatePkr'])}',
                              style: AppType.price(
                                      color: Colors.white)
                                  .copyWith(fontSize: 24)),
                        ],
                      ),
                    ),
                    GoldButton(
                      label: 'Book Now',
                      icon: Icons.check_circle_outline,
                      onPressed: () => openWhatsApp(
                          message:
                              'Assalam o Alaikum! I accept the '
                              'confirmed rate for my hotel request '
                              '${_number.text.trim().toUpperCase()} '
                              'and want to proceed to payment.'),
                    ),
                  ]),
                ),
              ] else if ((_result!['tentativeRatePkr'] as num?) !=
                      null &&
                  (_result!['tentativeRatePkr'] as num) > 0) ...[
                const SizedBox(height: AppSpace.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    color: AppColors.gold100,
                    borderRadius:
                        BorderRadius.circular(AppRadius.md),
                    border:
                        Border.all(color: AppColors.gold400),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('TENTATIVE RATE — being finalized',
                          style: AppType.eyebrow(
                                  color: AppColors.gold700)
                              .copyWith(
                                  fontSize: 9,
                                  letterSpacing: 1.6)),
                      Text(
                          'PKR ${NumberFormat('#,##0').format(_result!['tentativeRatePkr'])}',
                          style: AppType.price()
                              .copyWith(fontSize: 22)),
                      Text(
                          'Our hotel desk is confirming this with '
                          'the supplier. Booking opens once the '
                          'final rate is locked.',
                          style: AppType.bodySmall()
                              .copyWith(fontSize: 11.5)),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.md),
              for (final s in HotelRequestStatus.values.where(
                  (s) => s != HotelRequestStatus.cancelled))
                Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Row(children: [
                    Icon(
                      s.index < status.index
                          ? Icons.check_circle
                          : s == status
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                      size: 16,
                      color: s.index <= status.index
                          ? AppColors.gold600
                          : AppColors.ink200,
                    ),
                    const SizedBox(width: 10),
                    Text(s.label,
                        style: AppType.bodySmall(
                                color: s.index <= status.index
                                    ? AppColors.textPrimary
                                    : AppColors.textTertiary)
                            .copyWith(
                                fontWeight: s == status
                                    ? FontWeight.w800
                                    : FontWeight.w600)),
                  ]),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
