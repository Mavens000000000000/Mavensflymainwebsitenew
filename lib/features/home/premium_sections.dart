import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/geometric_pattern.dart';
import '../../core/widgets/reveal.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/section_header.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Conversion & clarity layer for the landing page.
///
/// Everything here answers a question a real traveler asks before they
/// enquire, in the order they ask it:
///
///   1. "Are these people even open right now?"     → [SupportStatusPill]
///   2. "Why book with an agency at all?"           → [BookDirectRail]
///   3. "Where do I start — this site does a lot."  → [PlanByIntentGrid]
///   4. "How is this better than booking myself?"   → [CompareBand]
///   5. "Is paying them safe?"                      → [PaymentAssuranceStrip]
///
/// House rules honored throughout: tokens only (no raw hex), transform +
/// opacity motion only, every interactive target ≥44px with a Semantics
/// label and a visible hover/focus state.
/// ─────────────────────────────────────────────────────────────────────────

/// Office hours in Pakistan Standard Time (UTC+5), used by
/// [SupportStatusPill]. The desk answers WhatsApp beyond these hours,
/// which is exactly what the "closed" copy promises.
const _openHourPkt = 9;
const _closeHourPkt = 23;

/// Live "is anyone there?" badge.
///
/// The single most under-used trust signal on travel sites: a visitor
/// deciding at 11pm has no idea whether an enquiry disappears into a
/// void. This computes Pakistan local time from the device clock (UTC+5,
/// no DST) and states plainly whether the desk is live, with the reply
/// expectation attached. It self-updates every minute so a tab left open
/// never shows a stale status.
class SupportStatusPill extends StatefulWidget {
  const SupportStatusPill({super.key, this.onDark = true});

  final bool onDark;

  @override
  State<SupportStatusPill> createState() => _SupportStatusPillState();
}

class _SupportStatusPillState extends State<SupportStatusPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  Timer? _tick;
  late DateTime _pkt = _nowPkt();

  static DateTime _nowPkt() =>
      DateTime.now().toUtc().add(const Duration(hours: 5));

  bool get _open => _pkt.hour >= _openHourPkt && _pkt.hour < _closeHourPkt;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted) return;
      setState(() => _pkt = _nowPkt());
      // The desk can open or close while the tab sits idle; keep the
      // pulse in step with the status it represents.
      _syncPulse();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  /// Reduced motion (or a closed desk) gets a static dot, never a
  /// looping one.
  void _syncPulse() {
    final motionOff = AppMotion.reduced(context);
    if (motionOff || !_open) {
      if (_pulse.isAnimating) _pulse.stop();
      _pulse.value = 0;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    final dot = open ? AppColors.success : AppColors.gold400;
    final label = open
        ? 'Travel desk is online now'
        : 'Desk reopens ${_openHourPkt > 12 ? _openHourPkt - 12 : _openHourPkt}'
            ':00 AM PKT';
    final sub = open
        ? 'Typical WhatsApp reply: under 5 minutes'
        : 'Message anytime — first reply in the morning';

    final fg = widget.onDark ? Colors.white : AppColors.textPrimary;
    final fgMuted =
        widget.onDark ? AppColors.textOnDarkFaint : AppColors.textTertiary;

    return Semantics(
      label: '$label. $sub.',
      button: true,
      // Same reason as GoldButton: the label above already says both
      // lines, so without this the two inner Texts add their own nodes
      // and the whole status gets announced twice over.
      excludeSemantics: true,
      child: Tooltip(
        message: 'Chat with the travel desk on WhatsApp',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => openWhatsApp(
              source: 'hero_status_pill',
              message: 'Assalam o Alaikum! I have a question about a trip.',
            ),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: widget.onDark
                    ? Colors.white.withValues(alpha: 0.07)
                    : AppColors.mist,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(
                  color: widget.onDark
                      ? Colors.white.withValues(alpha: 0.18)
                      : AppColors.line,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Halo pulse: transform + opacity only.
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AnimatedBuilder(
                          animation: _pulse,
                          builder: (context, _) {
                            final t = _pulse.value;
                            if (t == 0) return const SizedBox.shrink();
                            return Opacity(
                              opacity: (1 - t) * 0.6,
                              child: Container(
                                width: 8 + 10 * t,
                                height: 8 + 10 * t,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: dot,
                                ),
                              ),
                            );
                          },
                        ),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: dot,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 9),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: AppType.button()
                            .copyWith(fontSize: 12.5, color: fg),
                      ),
                      Text(
                        sub,
                        style: AppType.bodySmall(color: fgMuted)
                            .copyWith(fontSize: 11),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Why book through us" rail — the four commitments that separate a
/// government-registered agency from a price-comparison tab.
///
/// Placed immediately below the hero because it answers the objection a
/// visitor forms in the first three seconds, before they scroll away to
/// an OTA. Deliberately concrete: every line is a promise the desk can
/// be held to, not an adjective.
class BookDirectRail extends StatelessWidget {
  const BookDirectRail({super.key});

  static const _promises = [
    (
      Icons.price_change_outlined,
      'Quoted price is final',
      'No booking fee, no surprise line item at the end.',
    ),
    (
      Icons.verified_user_outlined,
      // 2026-11-09 (owner): registration status confirmed — this promise
      // now reads "Government Registered" (no number). The "licensed"
      // claim stays removed pending a real DTS number (credentials.dart).
      AppConstants.trustRegistered,
      'A registered business with a real office and real accountability.',
    ),
    (
      Icons.support_agent,
      'One named human, start to finish',
      'The person who quotes you is the person who fixes problems.',
    ),
    (
      Icons.event_available_outlined,
      // Non-breaking hyphen (U+2011). At four columns the plain
      // hyphen let Flutter break the word, and the rail rendered
      // "Plans change — we re-" / "issue" — a heading split
      // mid-word, which reads as a rendering fault rather than a
      // line break.
      'Plans change \u2014 we re\u2011issue',
      'Date moves and cancellations handled by us, not a help centre.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(
          bottom: BorderSide(color: AppColors.line),
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xl),
      child: ContentContainer(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 980
                ? 4
                : constraints.maxWidth >= 620
                    ? 2
                    : 1;
            final width =
                ((constraints.maxWidth - (columns - 1) * AppSpace.lg) /
                        columns)
                    .clamp(0.0, double.infinity);
            return Wrap(
              spacing: AppSpace.lg,
              runSpacing: AppSpace.lg,
              children: [
                for (final (icon, title, body) in _promises)
                  SizedBox(
                    width: width,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.gold100,
                            borderRadius:
                                BorderRadius.circular(AppRadius.sm),
                            border:
                                Border.all(color: AppColors.gold200),
                          ),
                          child: Icon(icon,
                              size: 20, color: AppColors.gold700),
                        ),
                        const SizedBox(width: AppSpace.md - 4),
                        Expanded(
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: AppType.h3(
                                        color: AppColors.textPrimary)
                                    .copyWith(fontSize: 14.5),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                body,
                                style: AppType.bodySmall(
                                        color: AppColors.textTertiary)
                                    .copyWith(
                                        fontSize: 12.5, height: 1.45),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One traveler intent → one destination route.
class _Intent {
  const _Intent(this.icon, this.title, this.body, this.cta, this.route);

  final IconData icon;
  final String title;
  final String body;
  final String cta;
  final String route;
}

/// "What brings you here?" — path selection.
///
/// This site serves five genuinely different audiences (pilgrims,
/// holiday families, visa applicants, corporates, trade agents) through
/// one navigation bar. Asking the visitor to self-identify collapses a
/// 20-section homepage into a single relevant next click, and it is the
/// pattern every enterprise gateway converges on for exactly that
/// reason.
class PlanByIntentGrid extends StatelessWidget {
  const PlanByIntentGrid({super.key});

  static const _intents = [
    _Intent(
      Icons.mosque_outlined,
      'I want to perform Umrah',
      'Visa, flights, Haram-side hotels and Ziyarat as one package — '
          'or any single piece of it.',
      'Build my Umrah',
      '/umrah-packages',
    ),
    _Intent(
      Icons.family_restroom,
      'I am planning a family holiday',
      'Baku, Türkiye, Dubai and Europe with hotels, transfers and '
          'guides already arranged.',
      'See tours',
      '/tours',
    ),
    _Intent(
      Icons.approval_outlined,
      'I need a visa',
      'Embassy-grade file preparation for 15+ countries, with the '
          'government fee shown separately.',
      'Check visa rates',
      '/visas',
    ),
    _Intent(
      Icons.groups_outlined,
      'I am booking for a group',
      'Blocked group seats and mosque or corporate delegations, '
          'quoted per head.',
      'Request group fare',
      '/group-tickets',
    ),
    _Intent(
      Icons.explore_outlined,
      'I am still deciding',
      'Tell us the budget and the dates — we come back with two or '
          'three honest options.',
      'Plan with a human',
      '/plan',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return ContentContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            eyebrow: 'Start here',
            title: 'What brings you to MavensFly?',
            subtitle:
                'Pick the sentence that sounds like you. Every path below '
                'lands on a real quote — not a brochure.',
          ),
          const SizedBox(height: AppSpace.xl),
          // Not a grid of cards.
          //
          // This section was six identically-sized white boxes, each
          // with a rounded icon tile, a bold line and three lines of
          // body — the single most template-shaped structure on the
          // web, and the reason the page kept reading as generic
          // however well the colour was graded. Cards are the lazy
          // container: they say "here are six things" and nothing
          // about what the things are or how they differ.
          //
          // What this section actually is, is an index. Six sentences,
          // one of which is about the reader, and they are meant to be
          // SCANNED — read the left column, stop at yours, go. So it is
          // set as an index: full-width rules, the sentence at heading
          // scale carrying the row, the detail and the action hanging
          // to the right where the eye only goes once it has stopped.
          // Denser, faster to scan, and unmistakably not six boxes.
          const _IntentIndex(intents: _intents),
        ],
      ),
    );
  }
}

class _IntentIndex extends StatelessWidget {
  const _IntentIndex({required this.intents});

  final List<_Intent> intents;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // A rule above the first row as well as below every row: the
        // index reads as a bounded table rather than as a list that
        // happens to have lines between its items.
        const _IndexRule(),
        // Staggered arrival. The whole section used to slide in as one
        // slab, which is what a scroll-reveal library does; an index
        // that fills in row by row is what a designer does. 55ms apart
        // is the gap where the sequence is legible without the last row
        // feeling late — six rows land inside 300ms.
        for (final (n, i) in intents.indexed)
          Reveal(
            offset: 14,
            delay: Duration(milliseconds: n * 55),
            child: _IntentRow(intent: i),
          ),
      ],
    );
  }
}

class _IndexRule extends StatelessWidget {
  const _IndexRule();

  // width MUST be explicit. A Column lays its children out with a LOOSE
  // cross-axis constraint, so a SizedBox(height: 1) wrapping a ColoredBox
  // takes the child's intrinsic width — which is zero. The rule was in
  // the tree and measured 0px wide; pixel-sampling the built page found
  // #C9D7E9 on every rule between rows and nothing at all above the
  // first one.
  @override
  Widget build(BuildContext context) => const SizedBox(
      height: 1, width: double.infinity, child: ColoredBox(color: AppColors.line));
}

class _IntentRow extends StatefulWidget {
  const _IntentRow({required this.intent});

  final _Intent intent;

  @override
  State<_IntentRow> createState() => _IntentRowState();
}

class _IntentRowState extends State<_IntentRow> {
  bool _hovered = false;
  bool _focused = false;

  void _go() => context.go(widget.intent.route);

  @override
  Widget build(BuildContext context) {
    final i = widget.intent;
    final active = _hovered || _focused;
    final narrow = MediaQuery.sizeOf(context).width < 860;
    return Semantics(
      button: true,
      label: '${i.title}. ${i.cta}.',
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: InkWell(
          onTap: _go,
          onFocusChange: (v) => setState(() => _focused = v),
          child: DecoratedBox(
            decoration: BoxDecoration(
              // The hover ground is the wash the page's own light
              // already casts — no new colour enters the system, the
              // row simply steps into the light for a moment.
              color: active ? AppColors.gold100 : Colors.transparent,
              // KEYBOARD FOCUS NEEDS ITS OWN MARK, not the hover tint.
              //
              // The cards these rows replaced drew an explicit gold ring
              // on focus. The rows inherited only the tint — gold100
              // (#E8F2FC) on a ground that is already about #EEF3FA,
              // which is a two percent difference and is not a focus
              // indicator. Tabbing to a row and screenshotting it, the
              // focused row is essentially indistinguishable.
              //
              // A leading bar is the index's own idiom for "this one",
              // reads at a glance, and carries real contrast. The border
              // is declared in BOTH states — transparent when unfocused —
              // so it always occupies its 3px and the text never shifts
              // sideways when focus arrives.
              border: Border(
                bottom: const BorderSide(color: AppColors.line),
                left: BorderSide(
                  color: _focused ? AppColors.gold600 : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: AnimatedPadding(
              duration: AppMotion.fast,
              curve: AppMotion.easeOut,
              // The whole row slides a few pixels into the margin on
              // hover. On an index, movement toward the reader is the
              // affordance; a card had to grow a shadow to say the same
              // thing.
              padding: EdgeInsets.fromLTRB(
                active ? AppSpace.md : 0,
                narrow ? AppSpace.lg : AppSpace.lg + 4,
                AppSpace.sm,
                narrow ? AppSpace.lg : AppSpace.lg + 4,
              ),
              child: narrow
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _title(i, active),
                        const SizedBox(height: AppSpace.sm),
                        Text(
                          i.body,
                          style: AppType.bodySmall(
                              color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: AppSpace.sm + 2),
                        _action(i, active),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                            width: 360, child: _title(i, active)),
                        const SizedBox(width: AppSpace.xl),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              i.body,
                              style: AppType.bodySmall(
                                  color: AppColors.textSecondary),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.xl),
                        SizedBox(
                          width: 168,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: _action(i, active),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _title(_Intent i, bool active) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              i.icon,
              size: 19,
              // See the departure board: ink300 does not reach 3:1 on
              // any ground this page paints.
              color: active ? AppColors.gold600 : AppColors.textTertiary,
            ),
          ),
          const SizedBox(width: AppSpace.sm + 4),
          Expanded(
            child: Text(
              i.title,
              style: AppType.h3(color: AppColors.textPrimary)
                  .copyWith(fontSize: 19, height: 1.25),
            ),
          ),
        ],
      );

  Widget _action(_Intent i, bool active) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            i.cta,
            style: AppType.button()
                .copyWith(fontSize: 13, color: AppColors.gold700),
          ),
          const SizedBox(width: 6),
          AnimatedSlide(
            offset: active ? const Offset(0.3, 0) : Offset.zero,
            duration: AppMotion.fast,
            curve: AppMotion.easeOut,
            child: const Icon(Icons.arrow_forward,
                size: 15, color: AppColors.gold700),
          ),
        ],
      );
}

/// One comparison row: what is at stake, how we handle it, and what it
/// costs you to handle it alone.
class _CompareRow {
  const _CompareRow(this.aspect, this.ours, this.theirs);

  final String aspect;
  final String ours;
  final String theirs;
}

/// "Agency vs doing it yourself" — the honest comparison band.
///
/// Every traveler silently runs this comparison against Booking.com and
/// a flight aggregator before enquiring. Running it for them, in plain
/// language and without rubbishing the alternative, is the highest-trust
/// version of the argument — and it is the section that turns a browser
/// into an enquiry.
class CompareBand extends StatelessWidget {
  const CompareBand({super.key});

  static const _rows = [
    _CompareRow(
      'Umrah visa + insurance',
      'Filed by us, tracked to issue',
      'Your problem, on your deadline',
    ),
    _CompareRow(
      'Hotel next to the Haram',
      'Contracted trade allocation',
      'Public inventory, peak pricing',
    ),
    _CompareRow(
      'Flight schedule change',
      'We re-issue and tell you first',
      'An email and a call queue',
    ),
    _CompareRow(
      'Ziyarat, transfers, SIM',
      'Arranged before you land',
      'Negotiated at the kerb',
    ),
    _CompareRow(
      'Something goes wrong at 2 AM',
      'A named person on WhatsApp',
      'A ticket number',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    // Below this width three columns stop being a table and start being
    // a squeeze — each row becomes its own card instead.
    final stacked = MediaQuery.sizeOf(context).width < 860;
    // Deliberately a LIGHT band: it sits between two dark sections and
    // gives the page a breath, and a five-row comparison is far easier
    // to scan in dark-on-light than the reverse.
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: AppColors.bandGradient,
        border: Border(
          top: BorderSide(color: AppColors.ink300, width: 1.2),
          bottom: BorderSide(color: AppColors.ink300, width: 1.2),
        ),
      ),
      padding:
          const EdgeInsets.symmetric(vertical: AppSpace.section - 24),
      child: Stack(
        children: [
          const Positioned.fill(
            child: GeometricPattern(
                opacity: 0.05, cell: 120, color: AppColors.ink500),
          ),
          ContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(
                  eyebrow: 'An honest comparison',
                  title: 'What an agency actually does for you',
                  subtitle:
                      'You can absolutely book every piece of this yourself. '
                      'Here is exactly what changes when you do not.',
                ),
                const SizedBox(height: AppSpace.xl),
                if (!stacked) ...[
                  _header(),
                  const SizedBox(height: AppSpace.sm),
                ],
                for (final row in _rows)
                  stacked ? _stackedRow(row) : _tableRow(row),
                const SizedBox(height: AppSpace.lg),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline,
                        size: 15, color: AppColors.textTertiary),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'Same airlines. Same hotels. The difference is who '
                        'is accountable when the plan moves.',
                        style: AppType.bodySmall(
                                color: AppColors.textTertiary)
                            .copyWith(fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    Widget cell(String text, {bool highlight = false}) => Expanded(
          flex: 3,
          child: Text(
            text.toUpperCase(),
            style: AppType.eyebrow(
                    color: highlight
                        ? AppColors.gold700
                        : AppColors.textTertiary)
                .copyWith(fontSize: 10.5, letterSpacing: 2),
          ),
        );
    return Row(
      children: [
        const Expanded(flex: 3, child: SizedBox.shrink()),
        cell('With MavensFly', highlight: true),
        cell('On your own'),
      ],
    );
  }

  Widget _tableRow(_CompareRow row) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm + 2),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: AppSpace.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Text(
                  row.aspect,
                  style: AppType.h3(color: AppColors.textPrimary)
                      .copyWith(fontSize: 15),
                ),
              ),
              Expanded(
                flex: 3,
                child: _marked(row.ours, positive: true),
              ),
              Expanded(
                flex: 3,
                child: _marked(row.theirs, positive: false),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stackedRow(_CompareRow row) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: Container(
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              row.aspect,
              style: AppType.h3(color: AppColors.textPrimary)
                  .copyWith(fontSize: 15),
            ),
            const SizedBox(height: AppSpace.sm),
            _marked(row.ours, positive: true, showColumnLabel: true),
            const SizedBox(height: 6),
            _marked(row.theirs, positive: false, showColumnLabel: true),
          ],
        ),
      ),
    );
  }

  /// A claim with its verdict mark. The icon is never the only carrier
  /// of meaning — the copy states the outcome on its own — so this
  /// reads correctly to a screen reader and to color-blind visitors.
  /// Stacked cards lose the column headers, so they re-attach the
  /// "MavensFly / On your own" label inline.
  static Widget _marked(String text,
      {required bool positive, bool showColumnLabel = false}) {
    final color =
        positive ? AppColors.textSecondary : AppColors.textTertiary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            positive ? Icons.check_circle : Icons.remove_circle_outline,
            size: 15,
            color: positive ? AppColors.gold600 : AppColors.textTertiary,
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                if (showColumnLabel)
                  TextSpan(
                    text: positive ? 'MavensFly: ' : 'On your own: ',
                    style: AppType.bodySmall(
                            color: positive
                                ? AppColors.gold700
                                : AppColors.textTertiary)
                        .copyWith(
                            fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                TextSpan(text: text),
              ],
            ),
            style: AppType.bodySmall(color: color)
                .copyWith(fontSize: 13, height: 1.45),
          ),
        ),
      ],
    );
  }
}

/// Payment & safety assurance strip.
///
/// The last unanswered question before someone sends money to a travel
/// company they found online. Stated flatly, right before the closing
/// CTA, where the hesitation actually happens.
class PaymentAssuranceStrip extends StatelessWidget {
  const PaymentAssuranceStrip({super.key});

  static const _items = [
    (
      Icons.account_balance_outlined,
      'Bank transfer or cash',
      'Paid into the company account — never a personal one.',
    ),
    (
      Icons.receipt_long_outlined,
      'Invoice for every rupee',
      'Itemised, issued before payment, matched on file.',
    ),
    (
      Icons.savings_outlined,
      'Deposit, then balance',
      'Hold your package with a part payment, settle before travel.',
    ),
    (
      Icons.lock_outline,
      'Documents handled privately',
      'Passports and CNICs stay with the desk handling your file.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return ContentContainer(
      child: Container(
        padding: const EdgeInsets.symmetric(
            vertical: AppSpace.lg, horizontal: AppSpace.lg),
        decoration: BoxDecoration(
          gradient: AppColors.bandGradient,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.line),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 900
                ? 4
                : constraints.maxWidth >= 560
                    ? 2
                    : 1;
            final width =
                ((constraints.maxWidth - (columns - 1) * AppSpace.lg) /
                        columns)
                    .clamp(0.0, double.infinity);
            return Wrap(
              spacing: AppSpace.lg,
              runSpacing: AppSpace.lg,
              children: [
                for (final (icon, title, body) in _items)
                  SizedBox(
                    width: width,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(icon,
                                size: 18, color: AppColors.ink600),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                title,
                                style: AppType.h3(
                                        color: AppColors.textPrimary)
                                    .copyWith(fontSize: 13.5),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          body,
                          style: AppType.bodySmall(
                                  color: AppColors.textTertiary)
                              .copyWith(fontSize: 12, height: 1.45),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
