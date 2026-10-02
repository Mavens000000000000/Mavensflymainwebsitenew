import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/brand_images.dart';
import '../../core/a11y/spoken_label.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/autocomplete_options.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/smart_image.dart';
import '../../data/content/flight_data.dart';
import '../../data/models/inquiry.dart';
import '../../data/repositories.dart';

/// "Customize Your Umrah Package" — the 5-step preference wizard from
/// the owner's original site (Travel → Travelers → Package → Duration
/// → Contact). Files an Umrah-department CRM lead; the Umrah desk
/// replies with a tailored plan on WhatsApp or email.
///
/// The copy here says "our Umrah desk", not "certified Umrah experts".
/// See lib/core/constants/credentials.dart: this site publishes numbers
/// it holds and avoids credential adjectives it cannot evidence, because
/// Punjab Consumer Protection Act 2005 s.21(h) makes representing an
/// approval or endorsement you do not have an offence. "Certified" is
/// exactly such an adjective, and nothing on file says by whom.
class UmrahCustomizerSection extends ConsumerStatefulWidget {
  const UmrahCustomizerSection({super.key});

  @override
  ConsumerState<UmrahCustomizerSection> createState() =>
      _UmrahCustomizerSectionState();
}

/// Homepage variant: the wizard card floating on a Nabawi photo band —
/// same staging as the reference design.
class UmrahCustomizerBand extends StatelessWidget {
  const UmrahCustomizerBand({super.key});

  @override
  Widget build(BuildContext context) {
    final mobile = context.isMobile;
    return SizedBox(
      width: double.infinity,
      child: Stack(
        children: [
          const Positioned.fill(
              child: SmartImage(url: BrandImages.heroNabawi)),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.ink950.withValues(alpha: 0.45),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
                vertical: mobile ? AppSpace.xl : AppSpace.section - 24),
            child: ContentContainer(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: const UmrahCustomizerSection(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UmrahCustomizerSectionState
    extends ConsumerState<UmrahCustomizerSection> {
  static const _steps = [
    'Travel',
    'Travelers',
    'Package',
    'Duration',
    'Contact'
  ];
  static const _weeks = [
    '1st Week',
    '2nd Week',
    '3rd Week',
    '4th Week',
    'Flexible'
  ];
  static const _hotelCategories = [
    'Economy',
    '3-star Comfort',
    '4-star Premium',
    '5-star Luxury'
  ];
  static const _distances = [
    'Near Haram',
    'Standard (shuttle)',
    'Premium location'
  ];
  static const _transports = ['Private Transport', 'Sharing Bus'];
  static const _durations = [
    '7 nights',
    '10 nights',
    '14 nights',
    '21 nights',
    'Flexible'
  ];

  int _step = 0;
  final _city = TextEditingController(text: 'Lahore, Pakistan');
  final _cityFocus = FocusNode();
  late String _month = _months.first;
  String _week = '3rd Week';
  int _adults = 2, _children = 0, _infants = 0;
  String _hotelCategory = 'Economy';
  final _makkahHotel = TextEditingController();
  final _madinahHotel = TextEditingController();
  String _distance = 'Near Haram';
  String _transport = 'Private Transport';
  String _duration = '10 nights';
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  bool _submitting = false;
  bool _submitted = false;

  List<String> get _months {
    const names = [
      'January', 'February', 'March', 'April', 'May', 'June', //
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    final now = DateTime.now();
    return [
      for (var i = 0; i < 12; i++)
        '${names[(now.month - 1 + i) % 12]} '
            '${now.year + (now.month - 1 + i) ~/ 12}',
    ];
  }

  @override
  void dispose() {
    _city.dispose();
    _cityFocus.dispose();
    _makkahHotel.dispose();
    _madinahHotel.dispose();
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  String? _stepError() {
    switch (_step) {
      case 0:
        return _city.text.trim().isEmpty
            ? 'Please enter your departure city.'
            : null;
      case 4:
        final digits = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
        if (digits.length < 10) return 'Valid WhatsApp number required.';
        final e = _email.text.trim();
        if (!e.contains('@') || !e.contains('.')) {
          return 'Valid email required.';
        }
        return null;
      default:
        return null;
    }
  }

  void _next() {
    final err = _stepError();
    if (err != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    if (_step < 4) {
      setState(() => _step++);
    } else {
      _submit();
    }
  }

  String _composeMessage() => 'CUSTOM UMRAH PLAN REQUEST\n'
      'Departure: ${_city.text.trim()}\n'
      'Travel: $_month — $_week\n'
      'Travelers: $_adults adult${_adults == 1 ? '' : 's'}, '
      '$_children child${_children == 1 ? '' : 'ren'}, '
      '$_infants infant${_infants == 1 ? '' : 's'}\n'
      'Hotel category: $_hotelCategory\n'
      '${_makkahHotel.text.trim().isEmpty ? '' : 'Makkah hotel wish: ${_makkahHotel.text.trim()}\n'}'
      '${_madinahHotel.text.trim().isEmpty ? '' : 'Madinah hotel wish: ${_madinahHotel.text.trim()}\n'}'
      'Distance to Haram: $_distance\n'
      'Transport: $_transport\n'
      'Duration: $_duration '
      '(customer informed: visa charged as per number of days)';

  Future<void> _submit() async {
    setState(() => _submitting = true);
    final inquiry = Inquiry(
      name: _name.text.trim().isEmpty
          ? _phone.text.trim()
          : _name.text.trim(),
      phone: _phone.text.trim(),
      // Lower-cased: the My Account hub matches on the token's email, which Firebase keeps in lower case.
      email: _email.text.trim().toLowerCase(),
      city: _city.text.trim(),
      service: 'Custom Umrah Package',
      dept: 'umrah',
      message: _composeMessage(),
    );
    try {
      await ref.read(customerActionsProvider).submitInquiry(inquiry);
      if (mounted) setState(() => _submitted = true);
    } on BackendOfflineException {
      await openWhatsApp(service: 'umrah',
          message: '${_composeMessage()}\nWhatsApp: '
              '${_phone.text.trim()} / ${_email.text.trim()}');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content:
                Text('Could not submit — please try WhatsApp. ($e)')));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.lg + 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg + 6),
        boxShadow: const [
          BoxShadow(
              color: Color(0x33051020),
              blurRadius: 40,
              offset: Offset(0, 18)),
        ],
      ),
      child: _submitted ? _confirmation() : _wizard(),
    );
  }

  Widget _confirmation() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.verified_outlined,
            size: 46, color: AppColors.ink500),
        const SizedBox(height: AppSpace.md),
        Text('Request received!',
            style: AppType.h2().copyWith(fontSize: 20)),
        const SizedBox(height: 6),
        Text(
          'Our Umrah desk is designing your plan — expect a tailored '
          'quote on WhatsApp or email, usually within a few working '
          'hours.',
          textAlign: TextAlign.center,
          style: AppType.bodySmall(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpace.md),
        OutlinedButton.icon(
          onPressed: () => setState(() {
            _submitted = false;
            _step = 0;
          }),
          icon: const Icon(Icons.refresh, size: 16),
          label: const Text('Plan another trip'),
        ),
      ],
    );
  }

  Widget _wizard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepIndicator(steps: _steps, current: _step),
        const SizedBox(height: AppSpace.lg),
        Text('Customize Your Umrah Package',
            style: AppType.h2().copyWith(fontSize: 22)),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
                width: 3,
                height: 16,
                margin: const EdgeInsets.only(top: 2),
                color: AppColors.gold500),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                  'Tell us your preferences and we\'ll design the '
                  'perfect travel plan for you.',
                  style: AppType.bodySmall(
                      color: AppColors.textSecondary)),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.lg),
        AnimatedSwitcher(
          duration: AppMotion.fast,
          child: KeyedSubtree(
              key: ValueKey(_step), child: _stepContent()),
        ),
        const SizedBox(height: AppSpace.lg),
        Row(
          children: [
            if (_step > 0)
              OutlinedButton.icon(
                onPressed: () => setState(() => _step--),
                icon: const Icon(Icons.arrow_back, size: 15),
                label: const Text('Back'),
              ),
            const Spacer(),
            FilledButton.icon(
              onPressed: _submitting ? null : _next,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.ink800,
                padding: const EdgeInsets.symmetric(
                    horizontal: 26, vertical: 15),
                shape: RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(AppRadius.pill)),
              ),
              icon: Icon(
                  _step == 4 ? Icons.send : Icons.arrow_forward,
                  size: 16),
              label: Text(_submitting
                  ? 'Submitting…'
                  : _step == 4
                      ? 'Get My Plan'
                      : 'Continue'),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.md),
        // Trust footer — mirrors the reference design.
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.gold100.withValues(alpha: .45),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.verified_user_outlined,
                  size: 13, color: AppColors.textTertiary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                    'Your request is handled by the MavensFly Umrah '
                    'desk.',
                    style: AppType.bodySmall(
                            color: AppColors.textTertiary)
                        .copyWith(fontSize: 11.5)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _stepContent() {
    switch (_step) {
      case 0:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _field(Icons.place_outlined, 'DEPARTURE CITY',
                RawAutocomplete<String>(
              textEditingController: _city,
              focusNode: _cityFocus,
              optionsBuilder: (value) {
                final q = value.text.trim().toLowerCase();
                if (q.length < 2) return const Iterable<String>.empty();
                return FlightData.places
                    .where((p) => p.toLowerCase().contains(q))
                    .take(8);
              },
              onSelected: (_) {},
              fieldViewBuilder: (context, c, f, onSubmit) =>
                  TextFormField(
                controller: c,
                focusNode: f,
                onFieldSubmitted: (_) => onSubmit(),
                decoration: _dec('City you are flying from'),
              ),
              optionsViewBuilder: (context, onSelected, options) =>
                  AutocompleteOptions(
                      options: options,
                      onSelected: onSelected,
                      maxHeight: 240),
            )),
            const SizedBox(height: AppSpace.md),
            LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth >= 560;
              final month = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label(Icons.calendar_month_outlined, 'TRAVEL MONTH'),
                  DropdownButtonFormField<String>(
                    initialValue: _month,
                    isExpanded: true,
                    items: [
                      for (final m in _months)
                        DropdownMenuItem(value: m, child: Text(m)),
                    ],
                    onChanged: (v) =>
                        setState(() => _month = v ?? _month),
                    decoration: _dec(null),
                  ),
                ],
              );
              final week = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label(Icons.tag, 'PREFERRED WEEK'),
                  DropdownButtonFormField<String>(
                    initialValue: _week,
                    isExpanded: true,
                    items: [
                      for (final w in _weeks)
                        DropdownMenuItem(value: w, child: Text(w)),
                    ],
                    onChanged: (v) =>
                        setState(() => _week = v ?? _week),
                    decoration: _dec(null),
                  ),
                ],
              );
              if (!wide) {
                return Column(children: [
                  month,
                  const SizedBox(height: AppSpace.md),
                  week
                ]);
              }
              return Row(children: [
                Expanded(child: month),
                const SizedBox(width: AppSpace.md),
                Expanded(child: week),
              ]);
            }),
          ],
        );
      case 1:
        return LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth >= 560;
          final steppers = [
            _CounterTile(
                label: 'Adults',
                caption: '12+ years',
                icon: Icons.person_outline,
                value: _adults,
                min: 1,
                onChanged: (v) => setState(() => _adults = v)),
            _CounterTile(
                label: 'Children',
                caption: '2–11 years',
                icon: Icons.child_care_outlined,
                value: _children,
                onChanged: (v) => setState(() => _children = v)),
            _CounterTile(
                label: 'Infants',
                caption: 'Under 2',
                icon: Icons.baby_changing_station_outlined,
                value: _infants,
                onChanged: (v) => setState(() => _infants = v)),
          ];
          if (!wide) {
            return Column(children: [
              for (final s in steppers)
                Padding(
                    padding:
                        const EdgeInsets.only(bottom: AppSpace.sm + 4),
                    child: s),
            ]);
          }
          return Row(children: [
            for (final s in steppers) ...[
              Expanded(child: s),
              if (s != steppers.last)
                const SizedBox(width: AppSpace.md),
            ],
          ]);
        });
      case 2:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label(Icons.apartment_outlined, 'HOTEL CATEGORY'),
            Wrap(
              spacing: AppSpace.sm + 2,
              runSpacing: AppSpace.sm + 2,
              children: [
                for (final c in _hotelCategories)
                  _DurationChip(
                    label: c,
                    selected: _hotelCategory == c,
                    onTap: () => setState(() => _hotelCategory = c),
                  ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth >= 560;
              final makkah = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _field(Icons.mosque_outlined, 'MAKKAH HOTEL',
                      TextFormField(
                          controller: _makkahHotel,
                          decoration: _dec('e.g. Swissotel'))),
                ],
              );
              final madinah = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _field(Icons.account_balance_outlined, 'MADINAH HOTEL',
                      TextFormField(
                          controller: _madinahHotel,
                          decoration: _dec('e.g. Pullman'))),
                ],
              );
              if (!wide) {
                return Column(children: [
                  makkah,
                  const SizedBox(height: AppSpace.md),
                  madinah
                ]);
              }
              return Row(children: [
                Expanded(child: makkah),
                const SizedBox(width: AppSpace.md),
                Expanded(child: madinah),
              ]);
            }),
            const SizedBox(height: AppSpace.md),
            _label(Icons.map_outlined, 'DISTANCE TO HARAM'),
            Wrap(
              spacing: AppSpace.sm + 2,
              runSpacing: AppSpace.sm + 2,
              children: [
                for (final d in _distances)
                  _DurationChip(
                    label: d,
                    selected: _distance == d,
                    onTap: () => setState(() => _distance = d),
                  ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            _label(Icons.directions_bus_outlined,
                'TRANSPORT PREFERENCE'),
            Wrap(
              spacing: AppSpace.sm + 2,
              runSpacing: AppSpace.sm + 2,
              children: [
                for (final t in _transports)
                  _DurationChip(
                    label: t,
                    selected: _transport == t,
                    onTap: () => setState(() => _transport = t),
                  ),
              ],
            ),
          ],
        );
      case 3:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpace.sm + 2,
              runSpacing: AppSpace.sm + 2,
              children: [
                for (final d in _durations)
                  _DurationChip(
                    label: d,
                    selected: _duration == d,
                    onTap: () => setState(() => _duration = d),
                  ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            // Owner directive: set the visa-cost expectation here,
            // where the customer picks the number of days.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpace.md),
              decoration: BoxDecoration(
                color: AppColors.gold100.withValues(alpha: .55),
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppColors.gold200),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline,
                      size: 16, color: AppColors.ink500),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                        'Visa will be charged as per the number of '
                        'days of your stay.',
                        style: AppType.bodySmall(
                            color: AppColors.textSecondary)),
                  ),
                ],
              ),
            ),
          ],
        );
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _field(Icons.chat_outlined, 'WHATSAPP NUMBER *',
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: _dec('+92 3XX XXXXXXX (required)'),
                )),
            const SizedBox(height: AppSpace.md),
            _field(Icons.mail_outline, 'EMAIL ADDRESS *',
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: _dec('youremail@gmail.com (required)'),
                )),
            const SizedBox(height: AppSpace.md),
            _field(Icons.badge_outlined, 'NAME (OPTIONAL)',
                TextFormField(
                  controller: _name,
                  decoration: _dec('How should we address you?'),
                )),
          ],
        );
    }
  }

  static InputDecoration _dec(String? hint) => InputDecoration(
        hintText: hint,
        isDense: true,
        filled: true,
        fillColor: AppColors.ink50.withValues(alpha: .5),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            borderSide: const BorderSide(color: AppColors.ink100)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            borderSide: const BorderSide(color: AppColors.ink100)),
      );

  /// Caption above a field, plus the same caption as the field's
  /// accessible name.
  ///
  /// Flutter derives a field's name from hintText, but only while the
  /// field is EMPTY. DEPARTURE CITY ships pre-filled with "Lahore,
  /// Pakistan", so it was the one field on the site that announced no
  /// name at all — measured as a real 704x53 input with neither
  /// aria-label nor placeholder. Every other field here loses its name
  /// the moment the visitor types into it.
  static Widget _field(IconData icon, String label, Widget child) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(icon, label),
          Semantics(label: spokenLabel(label), child: child),
        ],
      );


  static Widget _label(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Row(children: [
          Icon(icon, size: 13, color: AppColors.ink500),
          const SizedBox(width: 5),
          Text(text,
              style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: AppColors.ink800)),
        ]),
      );
}

/// Numbered progress dots with connecting rail — reference design.
class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.steps, required this.current});
  final List<String> steps;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 3,
          decoration: BoxDecoration(
            color: AppColors.ink100,
            borderRadius: BorderRadius.circular(2),
          ),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor:
                ((current + 1) / steps.length).clamp(0.0, 1.0),
            child: Container(
              decoration: BoxDecoration(
                gradient: AppColors.inkGradient,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.md),
        Row(
          children: [
            for (final (i, label) in steps.indexed)
              Expanded(
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: AppMotion.fast,
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: i <= current
                            ? AppColors.inkGradient
                            : null,
                        color:
                            i <= current ? null : AppColors.ink50,
                        border: Border.all(
                            color: i <= current
                                ? Colors.transparent
                                : AppColors.ink100),
                      ),
                      child: Text('${i + 1}',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: i <= current
                                  ? Colors.white
                                  : AppColors.textTertiary)),
                    ),
                    const SizedBox(height: 5),
                    Text(label,
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: i == current
                                ? AppColors.ink800
                                : AppColors.textTertiary)),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _CounterTile extends StatelessWidget {
  const _CounterTile(
      {required this.label,
      required this.caption,
      required this.icon,
      required this.value,
      required this.onChanged,
      this.min = 0});

  final String label;
  final String caption;
  final IconData icon;
  final int value;
  final int min;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData i, VoidCallback? onTap) => InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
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
                color:
                    onTap == null ? AppColors.ink100 : AppColors.ink800),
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
            const SizedBox(width: 5),
            Text(caption,
                style: const TextStyle(
                    fontSize: 9.5, color: AppColors.textTertiary)),
          ]),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              btn(Icons.remove,
                  value > min ? () => onChanged(value - 1) : null),
              Text('$value', style: AppType.h3().copyWith(fontSize: 16)),
              btn(Icons.add,
                  value < 30 ? () => onChanged(value + 1) : null),
            ],
          ),
        ],
      ),
    );
  }
}

class _DurationChip extends StatelessWidget {
  const _DurationChip(
      {required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          padding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? AppColors.ink800 : Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
                color: selected ? AppColors.ink800 : AppColors.ink100),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color:
                      selected ? Colors.white : AppColors.textSecondary)),
        ),
      ),
    );
  }
}
