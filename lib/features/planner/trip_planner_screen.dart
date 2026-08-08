import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/geometric_pattern.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/responsive.dart';
import '../../data/models/inquiry.dart';
import '../../data/repositories.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Trip Planner — the guided "tell us your plan" wizard.
///
/// Five friendly steps (trip type → month & length → travelers & origin →
/// budget → contact), then the plan is saved as a CRM inquiry AND handed
/// to WhatsApp as a neat brief, so a human takes over within minutes.
/// Works for local and overseas customers alike.
/// ─────────────────────────────────────────────────────────────────────────

class TripPlannerScreen extends ConsumerStatefulWidget {
  const TripPlannerScreen({super.key});

  @override
  ConsumerState<TripPlannerScreen> createState() =>
      _TripPlannerScreenState();
}

class _TripPlannerScreenState extends ConsumerState<TripPlannerScreen> {
  int _step = 0;
  bool _submitting = false;
  bool _done = false;

  // Answers
  String? _tripType;
  String? _month;
  String? _duration;
  int _adults = 2;
  int _children = 0;
  String? _origin;
  String? _budget;
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _notes = TextEditingController();

  static const _tripTypes = [
    (Icons.mosque_outlined, 'Umrah', 'Visa, flights, hotels & Ziyarat'),
    (Icons.travel_explore_outlined, 'International Tour',
        'Baku, Türkiye, Dubai, Europe…'),
    (Icons.flight_takeoff, 'Flights Only', 'Best fares on your route'),
    (Icons.approval_outlined, 'Visa Only', 'Embassy-grade visa file'),
    (Icons.hotel_outlined, 'Hotels Only', 'Makkah & Madinah rooms'),
    (Icons.auto_awesome_outlined, 'Something Custom',
        'Tell us your dream trip'),
  ];

  static const _months = [
    'This month', 'Next month', 'Within 3 months', 'Ramadan',
    'Hajj season', 'Summer holidays', 'December', 'Flexible',
  ];

  static const _durations = [
    '7 nights', '10 nights', '14 nights', '21 nights', 'Flexible',
  ];

  static const _origins = [
    'Lahore', 'Islamabad', 'Karachi', 'Other Pakistan',
    'United Kingdom', 'USA / Canada', 'Gulf (KSA · UAE · Qatar)',
    'Somewhere else',
  ];

  static const _budgets = [
    ('Economy', 'Best value, solid quality'),
    ('Standard', 'Comfort where it matters'),
    ('Premium', 'Near-Haram / 4-star and up'),
    ('Luxury', 'The very best available'),
    ('Not sure yet', 'Show me my options'),
  ];

  static const _stepTitles = [
    'What are we planning?',
    'When, and for how long?',
    'Who is traveling?',
    'What is your comfort level?',
    'Where do we send your plan?',
  ];

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _notes.dispose();
    super.dispose();
  }

  bool get _stepReady => switch (_step) {
        0 => _tripType != null,
        1 => _month != null && _duration != null,
        2 => _origin != null,
        3 => _budget != null,
        4 => _name.text.trim().isNotEmpty &&
            _phone.text.trim().length >= 7,
        _ => false,
      };

  String get _summary =>
      'Assalam o Alaikum! I just planned a trip on your website:\n'
      '• Trip: $_tripType\n'
      '• When: $_month · $_duration\n'
      '• Travelers: $_adults adult${_adults == 1 ? '' : 's'}'
      '${_children > 0 ? ' + $_children child${_children == 1 ? '' : 'ren'}' : ''}\n'
      '• Departing from: $_origin\n'
      '• Comfort level: $_budget\n'
      '• Name: ${_name.text.trim()}'
      '${_notes.text.trim().isEmpty ? '' : '\n• Notes: ${_notes.text.trim()}'}';

  Future<void> _submit() async {
    setState(() => _submitting = true);
    // Save the lead for the CRM; never block the customer on backend
    // availability — WhatsApp handoff happens regardless.
    try {
      // Market routing: overseas planners are tagged so the CRM can
      // filter, prioritize and assign them to the international team.
      const overseas = {
        'United Kingdom', 'USA / Canada',
        'Gulf (KSA · UAE · Qatar)', 'Somewhere else',
      };
      await CustomerActions().submitInquiry(Inquiry(
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        message: _summary,
        city: _origin ?? '',
        service: _tripType ?? '',
        source: 'trip-planner',
        campaign: overseas.contains(_origin)
            ? 'overseas-market'
            : 'pakistan-market',
      ));
    } catch (_) {
      // Offline backend: the WhatsApp brief still carries everything.
    }
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _done = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final mobile = context.isMobile;
    return Column(
      children: [
        // Compact hero band.
        Container(
          width: double.infinity,
          decoration:
              const BoxDecoration(gradient: AppColors.inkGradient),
          padding: EdgeInsets.only(
              top: (mobile ? 60 : 76) + 40, bottom: 36),
          child: Stack(
            children: [
              const Positioned.fill(
                  child: GeometricPattern(opacity: 0.05, cell: 90)),
              ContentContainer(
                maxWidth: 860,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('TRIP PLANNER',
                        style: AppType.eyebrow(color: AppColors.gold300)
                            .copyWith(fontSize: 11, letterSpacing: 2.6)),
                    const SizedBox(height: 8),
                    Text(
                      _done
                          ? 'Your plan is with our team'
                          : 'Plan your journey in one minute',
                      style: (mobile
                              ? AppType.h2(color: Colors.white)
                              : AppType.h1(color: Colors.white))
                          .copyWith(height: 1.1),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _done
                          ? 'A travel specialist replies on WhatsApp, '
                              'usually within minutes.'
                          : 'Five quick questions. A human specialist '
                              'answers with a real plan and price.',
                      style: AppType.body(
                          color: AppColors.textOnDarkMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        ContentContainer(
          maxWidth: 860,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.xl),
            child: _done ? _successCard() : _wizardCard(),
          ),
        ),
        const SizedBox(height: AppSpace.xl),
      ],
    );
  }

  // ── Wizard ────────────────────────────────────────────────────────────

  Widget _wizardCard() {
    return Container(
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
          // Step progress: five segments filling with the accent.
          Row(
            children: [
              for (var i = 0; i < 5; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: AnimatedContainer(
                    duration: AppMotion.base,
                    height: 4,
                    decoration: BoxDecoration(
                      gradient:
                          i <= _step ? AppColors.goldGradient : null,
                      color: i <= _step ? null : AppColors.mist,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Text('STEP ${_step + 1} OF 5',
              style: AppType.eyebrow(color: AppColors.gold600)
                  .copyWith(fontSize: 10, letterSpacing: 2)),
          const SizedBox(height: 6),
          Text(_stepTitles[_step],
              style: AppType.h2().copyWith(fontSize: 24)),
          const SizedBox(height: AppSpace.lg),
          AnimatedSwitcher(
            duration: AppMotion.base,
            switchInCurve: AppMotion.easeOut,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween(
                        begin: const Offset(0.06, 0),
                        end: Offset.zero)
                    .animate(anim),
                child: child,
              ),
            ),
            child: KeyedSubtree(
                key: ValueKey(_step), child: _stepBody()),
          ),
          const SizedBox(height: AppSpace.lg + 4),
          Row(
            children: [
              if (_step > 0)
                OutlinedButton.icon(
                  onPressed: () => setState(() => _step--),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.ink800,
                    side: const BorderSide(color: AppColors.ink200),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 15),
                  ),
                  icon: const Icon(Icons.arrow_back, size: 16),
                  label: const Text('Back'),
                ),
              const Spacer(),
              if (_step < 4)
                FilledButton.icon(
                  onPressed: _stepReady
                      ? () => setState(() => _step++)
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.ink800,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 26, vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(AppRadius.pill)),
                  ),
                  icon: Text('Continue',
                      style: AppType.button().copyWith(fontSize: 14)),
                  label: const Icon(Icons.arrow_forward, size: 17),
                )
              else if (_submitting)
                const Padding(
                  padding: EdgeInsets.all(10),
                  child: SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(strokeWidth: 3)),
                )
              else
                GoldButton(
                  label: 'Get My Plan on WhatsApp',
                  icon: Icons.chat,
                  onPressed: _stepReady ? _finish : _nudge,
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _nudge() {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content:
            Text('Please add your name and WhatsApp number first.')));
  }

  Future<void> _finish() async {
    await _submit();
    await openWhatsApp(message: _summary);
  }

  Widget _stepBody() => switch (_step) {
        0 => _choiceGrid(
            options: [for (final t in _tripTypes) (t.$1, t.$2, t.$3)],
            selected: _tripType,
            onSelect: (v) => setState(() => _tripType = v),
          ),
        1 => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _chipsLabel('Travel window'),
              _chips(_months, _month, (v) => setState(() => _month = v)),
              const SizedBox(height: AppSpace.md + 4),
              _chipsLabel('Trip length'),
              _chips(_durations, _duration,
                  (v) => setState(() => _duration = v)),
            ],
          ),
        2 => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                _counter('Adults', _adults, 1,
                    (v) => setState(() => _adults = v)),
                const SizedBox(width: AppSpace.lg),
                _counter('Children', _children, 0,
                    (v) => setState(() => _children = v)),
              ]),
              const SizedBox(height: AppSpace.md + 4),
              _chipsLabel('Departing from'),
              _chips(_origins, _origin,
                  (v) => setState(() => _origin = v)),
            ],
          ),
        3 => _choiceGrid(
            options: [
              for (final b in _budgets)
                (Icons.workspace_premium_outlined, b.$1, b.$2)
            ],
            selected: _budget,
            onSelect: (v) => setState(() => _budget = v),
          ),
        _ => Column(
            children: [
              _field(_name, 'Your name', Icons.person_outline),
              const SizedBox(height: AppSpace.md),
              _field(_phone, 'WhatsApp number (with country code)',
                  Icons.chat_outlined,
                  keyboard: TextInputType.phone),
              const SizedBox(height: AppSpace.md),
              _field(_notes, 'Anything else we should know? (optional)',
                  Icons.edit_note_outlined,
                  lines: 3),
            ],
          ),
      };

  // ── Pieces ────────────────────────────────────────────────────────────

  Widget _chipsLabel(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: AppType.h3().copyWith(fontSize: 14.5)),
      );

  Widget _chips(
      List<String> options, String? selected, ValueChanged<String> onTap) {
    return Wrap(
      spacing: AppSpace.sm,
      runSpacing: AppSpace.sm,
      children: [
        for (final o in options)
          _Focusable(
            onTap: () => onTap(o),
            radius: AppRadius.pill,
            builder: (focused) => AnimatedContainer(
              duration: AppMotion.fast,
              padding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 11),
              decoration: BoxDecoration(
                gradient:
                    selected == o ? AppColors.inkGradient : null,
                color: selected == o ? null : AppColors.paper,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(
                    color: selected == o
                        ? AppColors.ink800
                        : AppColors.line),
                boxShadow: _focusRing(focused),
              ),
              child: Text(o,
                  style: AppType.button().copyWith(
                      fontSize: 13,
                      color: selected == o
                          ? Colors.white
                          : AppColors.ink700)),
            ),
          ),
      ],
    );
  }

  Widget _choiceGrid({
    required List<(IconData, String, String)> options,
    required String? selected,
    required ValueChanged<String> onSelect,
  }) {
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 640 ? 3 : 2;
      final width =
          ((constraints.maxWidth - (columns - 1) * AppSpace.sm) / columns)
              .clamp(0.0, double.infinity);
      return Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        children: [
          for (final (icon, title, sub) in options)
            SizedBox(
              width: width,
              child: _Focusable(
                onTap: () => onSelect(title),
                radius: AppRadius.md,
                builder: (focused) => AnimatedContainer(
                  duration: AppMotion.fast,
                  padding: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    gradient: selected == title
                        ? AppColors.inkGradient
                        : null,
                    color: selected == title ? null : AppColors.paper,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                        color: selected == title
                            ? AppColors.ink800
                            : AppColors.line),
                    boxShadow: _focusRing(focused),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon,
                          size: 24,
                          color: selected == title
                              ? AppColors.gold300
                              : AppColors.ink600),
                      const SizedBox(height: 10),
                      Text(title,
                          style: AppType.h3().copyWith(
                              fontSize: 14.5,
                              color: selected == title
                                  ? Colors.white
                                  : AppColors.ink950)),
                      const SizedBox(height: 3),
                      Text(sub,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.bodySmall(
                                  color: selected == title
                                      ? AppColors.textOnDarkFaint
                                      : AppColors.textSecondary)
                              .copyWith(fontSize: 11.5)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }

  Widget _counter(
      String label, int value, int min, ValueChanged<int> onChange) {
    Widget btn(IconData icon, VoidCallback? onTap) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: onTap == null ? AppColors.mist : AppColors.ink800,
            ),
            child: Icon(icon,
                size: 18,
                color: onTap == null
                    ? AppColors.textTertiary
                    : Colors.white),
          ),
        );
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: AppColors.paper,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          children: [
            Text(label,
                style: AppType.h3().copyWith(fontSize: 14)),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                btn(Icons.remove,
                    value > min ? () => onChange(value - 1) : null),
                Text('$value',
                    style: AppType.price().copyWith(fontSize: 24)),
                btn(Icons.add,
                    value < 30 ? () => onChange(value + 1) : null),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController controller, String label,
      IconData icon,
      {int lines = 1, TextInputType? keyboard}) {
    return TextField(
      controller: controller,
      maxLines: lines,
      keyboardType: keyboard,
      onChanged: (_) => setState(() {}),
      style: AppType.body(color: AppColors.ink900)
          .copyWith(fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20, color: AppColors.ink500),
        filled: true,
        fillColor: AppColors.paper,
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
      ),
    );
  }

  // ── Success ───────────────────────────────────────────────────────────

  Widget _successCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.ink200, width: 1.2),
        boxShadow: AppShadows.rest,
      ),
      padding: const EdgeInsets.all(AppSpace.xl),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.success.withValues(alpha: 0.12),
              border: Border.all(
                  color: AppColors.success.withValues(alpha: 0.5)),
            ),
            child: const Icon(Icons.check_rounded,
                size: 36, color: AppColors.success),
          ),
          const SizedBox(height: AppSpace.md),
          Text('Plan received',
              style: AppType.h2().copyWith(fontSize: 26)),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Text(
              'Our specialist is reading your brief now. If WhatsApp '
              'did not open automatically, tap below and your plan '
              'goes with the message.',
              textAlign: TextAlign.center,
              style: AppType.body(),
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          Wrap(
            spacing: AppSpace.md,
            runSpacing: AppSpace.md,
            alignment: WrapAlignment.center,
            children: [
              GoldButton(
                label: 'Open WhatsApp ${AppConstants.whatsappDisplay}',
                icon: Icons.chat,
                onPressed: () => openWhatsApp(message: _summary),
              ),
              OutlinedButton.icon(
                onPressed: () => context.go('/'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ink800,
                  side: const BorderSide(color: AppColors.ink200),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 24, vertical: 17),
                ),
                icon: const Icon(Icons.home_outlined, size: 17),
                label: const Text('Back to Home'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The focus ring used by every selectable control on this page.
///
/// These cards and chips are InkWells over an opaque AnimatedContainer,
/// so the ink highlight paints on the Material BEHIND the fill and never
/// shows. Measured on /plan: the first six tab stops — every trip-type
/// card — changed nothing on screen at all.
List<BoxShadow> _focusRing(bool focused) => focused
    ? [
        BoxShadow(
          color: AppColors.gold500.withValues(alpha: 0.5),
          spreadRadius: 3,
        ),
      ]
    : const [];

/// An InkWell that tells its child whether it currently has focus.
class _Focusable extends StatefulWidget {
  const _Focusable({
    required this.onTap,
    required this.radius,
    required this.builder,
  });

  final VoidCallback onTap;
  final double radius;
  final Widget Function(bool focused) builder;

  @override
  State<_Focusable> createState() => _FocusableState();
}

class _FocusableState extends State<_Focusable> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(widget.radius),
        onFocusChange: (v) => setState(() => _focused = v),
        child: widget.builder(_focused),
      );
}
