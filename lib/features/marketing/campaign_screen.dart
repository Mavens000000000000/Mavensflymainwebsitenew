/// The public campaign page — /promo/{slug}.
///
/// Renders whatever the Marketing Pages CMS PUBLISHED for the slug;
/// the Saudia campaign's researched defaults (marketing_page.dart) are
/// the fallback until a document exists, so the ad link works from day
/// one and the marketing team takes over without a deploy.
///
/// The premium sections (hero, booking window, passport-in-advance,
/// B2B tiers, indicative fare, payment policy, FAQ) are driven by the
/// document's `campaign` block ([CampaignConfig]); the legacy content
/// map keeps working underneath it — WhatsApp number, prefill, trust
/// strip and terms all come from the same admin editor.
///
/// Deliberately OUTSIDE the AppShell: a paid visitor gets a slim header
/// and a micro-footer, not the full site nav — every extra link is
/// click leakage from a paid click (docs/specs/saudia-landing-spec.md).
///
/// Attribution: utm_* query parameters are captured on load and ride
/// into the enquiry (campaign + source fields on the CRM lead), so a
/// Meta campaign's leads are traceable end to end.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../data/api_base.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/models/marketing_page.dart';
import '../flights/flight_inquiry_section.dart';

class CampaignScreen extends StatelessWidget {
  const CampaignScreen({super.key, required this.slug, this.utm = const {}});
  final String slug;
  final Map<String, String> utm;

  @override
  Widget build(BuildContext context) {
    if (!FirebaseBootstrap.initialized) {
      return CampaignPageView(
          slug: slug,
          content: saudiPromoSeed,
          campaign: saudiCampaignSeed,
          utm: utm);
    }
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      // Doc id == slug: a single public `get`, which the rules allow —
      // a slug query would be a `list`, which they deliberately do not.
      stream: FirebaseFirestore.instance
          .collection('marketingPages')
          .doc(slug)
          .snapshots(),
      builder: (context, snap) {
        MarketingPage? page;
        if (snap.hasData && snap.data!.exists) {
          page = MarketingPage.fromMap(
              snap.data!.id, snap.data!.data() ?? const {});
        }
        // No doc yet: the seeded Saudia campaign keeps the ad link
        // alive. A doc that exists but is not live: campaign closed.
        if (page == null) {
          if (slug == 'saudi-promo-tickets') {
            return CampaignPageView(
                slug: slug,
                content: saudiPromoSeed,
                campaign: saudiCampaignSeed,
                utm: utm);
          }
          return const CampaignPageView(
              slug: '', content: {}, live: false);
        }
        final content = page.published.isNotEmpty
            ? page.published
            : (slug == 'saudi-promo-tickets' ? saudiPromoSeed : page.draft);
        return CampaignPageView(
            slug: slug,
            content: content,
            campaign: page.campaign ??
                (slug == 'saudi-promo-tickets'
                    ? saudiCampaignSeed
                    : const CampaignConfig()),
            live: page.liveNow,
            utm: utm);
      },
    );
  }
}

/// The rendered campaign page, decoupled from Firestore so it can be
/// built directly (tests, previews). [live] false shows the friendly
/// "promotion ended" state — paused/archived/out-of-window pages never
/// leak their content.
class CampaignPageView extends StatefulWidget {
  const CampaignPageView({
    super.key,
    required this.slug,
    required this.content,
    this.campaign = const CampaignConfig(),
    this.live = true,
    this.utm = const {},
  });

  final String slug;
  final Map<String, dynamic> content;
  final CampaignConfig campaign;
  final bool live;
  final Map<String, String> utm;

  @override
  State<CampaignPageView> createState() => _CampaignPageViewState();
}

class _CampaignPageViewState extends State<CampaignPageView> {
  final _formKey = GlobalKey();
  final _detailsKey = GlobalKey();
  bool _viewCounted = false;

  String s(String key) => widget.content[key] as String? ?? '';
  List<dynamic> l(String key) => widget.content[key] as List? ?? const [];

  /// Fire-and-forget campaign analytics through the API — the public
  /// client cannot (and must not) write campaign stats to Firestore.
  void _track(String type) {
    if (widget.slug.isEmpty) return;
    http
        .post(Uri.parse('$kApiBase/campaign/track'),
            headers: {'Content-Type': 'application/json'},
            body: '{"slug":"${widget.slug}","type":"$type"}')
        .timeout(const Duration(seconds: 6))
        .catchError((_) => http.Response('', 0));
  }

  @override
  void initState() {
    super.initState();
    if (widget.live && !_viewCounted) {
      _viewCounted = true;
      _track('view');
    }
  }

  void _openCampaignWhatsApp() {
    _track('wa');
    final number = (s('whatsapp').isEmpty ? '923257359610' : s('whatsapp'))
        .replaceAll(RegExp(r'[^0-9]'), '');
    final text = Uri.encodeComponent(s('whatsappPrefill'));
    openExternal('https://wa.me/$number?text=$text');
  }

  /// Passport-in-advance hand-off. Documents are collected privately on
  /// WhatsApp or at the office — never through public form fields, so
  /// the prefill only asks for the customer's request number.
  void _openPassportWhatsApp() {
    _track('wa');
    openWhatsApp(
      source: 'campaign-passport',
      service: 'flight',
      message: 'AoA — ${_heroTitle()}: I want to submit my passport '
          'details in advance for the promotional booking. '
          'My request number is: ',
    );
  }

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOut);
    }
  }

  String _heroTitle() {
    final c = widget.campaign;
    if (c.heroTitle.isNotEmpty) return c.heroTitle;
    return s('heading').isEmpty ? 'MavensFly Campaign' : s('heading');
  }

  /// Campaign tag carried onto the CRM lead: campaign name plus any UTM
  /// parameters from the ad click, so attribution survives end to end.
  String _campaignTag() {
    final base = _heroTitle();
    if (widget.utm.isEmpty) return base;
    final parts = [
      for (final k in ['utm_source', 'utm_medium', 'utm_campaign',
        'utm_content', 'utm_term'])
        if ((widget.utm[k] ?? '').isNotEmpty) '$k=${widget.utm[k]}',
    ];
    return parts.isEmpty ? base : '$base | ${parts.join('&')}';
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.live) return const _CampaignClosed();
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final cfg = widget.campaign;
    final badge = cfg.badgeLine.isNotEmpty ? cfg.badgeLine : s('badge');
    final ctaPrimary =
        cfg.ctaPrimary.isNotEmpty ? cfg.ctaPrimary : 'Reserve My Seats';
    final ctaSecondary = cfg.ctaSecondary.isNotEmpty
        ? cfg.ctaSecondary
        : 'See Campaign Details';
    final fareNote = cfg.fareNote.isNotEmpty ? cfg.fareNote : s('fareNote');
    final faq = cfg.faq.isNotEmpty
        ? cfg.faq
        : [
            for (final f in l('faqs'))
              if (f is Map) CampaignFaqItem.fromMap(f),
          ];
    final termsLines = cfg.termsLines.isNotEmpty
        ? cfg.termsLines
        : [if (s('terms').isNotEmpty) s('terms')];

    return Scaffold(
      backgroundColor: AppColors.paper,
      // Sticky WhatsApp bar — paid mobile traffic converts on WhatsApp
      // or not at all; the number is never more than a thumb away.
      bottomNavigationBar: narrow
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: AppColors.whatsapp,
                        foregroundColor: Colors.white),
                    onPressed: _openCampaignWhatsApp,
                    icon: const Icon(Icons.chat, size: 20),
                    label: Text(
                        s('primaryCtaLabel').isEmpty
                            ? 'WhatsApp — fast reply'
                            : s('primaryCtaLabel'),
                        overflow: TextOverflow.ellipsis),
                  ),
                ),
              ),
            )
          : null,
      body: SingleChildScrollView(
        child: Column(children: [
          // ── Slim header: logo + badge, nothing to leak clicks into ──
          Container(
            width: double.infinity,
            color: AppColors.ink950,
            padding: EdgeInsets.symmetric(
                horizontal: narrow ? 16 : 48, vertical: 14),
            child: Row(children: [
              Text('MavensFly',
                  style: AppType.h3()
                      .copyWith(color: Colors.white, fontSize: 18)),
              const Spacer(),
              if (badge.isNotEmpty && !narrow)
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.gold500),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(badge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.eyebrow(color: AppColors.gold300)
                            .copyWith(fontSize: 10.5)),
                  ),
                ),
            ]),
          ),
          // ── (a) HERO ────────────────────────────────────────────────
          _CampaignHero(
            narrow: narrow,
            badge: badge,
            title: _heroTitle(),
            subtitle: cfg.heroSubtitle.isNotEmpty
                ? cfg.heroSubtitle
                : s('subheading'),
            bookingWindowText: cfg.bookingWindowText,
            ctaPrimary: ctaPrimary,
            ctaSecondary: ctaSecondary,
            onPrimary: () => _scrollTo(_formKey),
            onSecondary: () => _scrollTo(_detailsKey),
          ),
          // ── (b) Announcement + booking timeline strip ───────────────
          _AnnouncementStrip(
            key: _detailsKey,
            narrow: narrow,
            badgeLine: badge,
            bookingWindowText: cfg.bookingWindowText,
            fareNote: fareNote,
          ),
          // ── (c) Submit your passport in advance ─────────────────────
          _PassportSection(
            narrow: narrow,
            note: cfg.passportNote,
            onWhatsApp: _openPassportWhatsApp,
          ),
          // ── (d) B2B volume incentives ───────────────────────────────
          if (cfg.b2bTiers.isNotEmpty)
            _B2bSection(narrow: narrow, tiers: cfg.b2bTiers),
          // ── (e) Indicative fare panel ───────────────────────────────
          if (fareNote.isNotEmpty)
            _FarePanel(
              narrow: narrow,
              fareNote: fareNote,
              disclaimer: cfg.fareDisclaimer,
            ),
          // ── (f) Advance-payment policy (verbatim, admin-only) ───────
          if (cfg.advancePaymentTerms.trim().isNotEmpty)
            _AdvancePaymentSection(
                narrow: narrow, terms: cfg.advancePaymentTerms),
          // ── (g) How it works ────────────────────────────────────────
          _HowItWorks(narrow: narrow),
          // ── Trust strip (legacy content, admin-editable) ────────────
          if (l('trust').isNotEmpty)
            Container(
              width: double.infinity,
              color: AppColors.ink900,
              padding: EdgeInsets.symmetric(
                  horizontal: narrow ? 20 : 48, vertical: AppSpace.lg),
              child: Wrap(
                spacing: AppSpace.xl,
                runSpacing: AppSpace.sm,
                children: [
                  for (final t in l('trust'))
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.verified_outlined,
                          size: 16, color: AppColors.gold400),
                      const SizedBox(width: 6),
                      // Flexible so a long trust line wraps within the
                      // strip instead of overflowing a phone width.
                      Flexible(
                        child: Text('$t',
                            style: AppType.bodySmall().copyWith(
                                color:
                                    Colors.white.withValues(alpha: .9))),
                      ),
                    ]),
                ],
              ),
            ),
          // ── (h) FAQ ─────────────────────────────────────────────────
          if (faq.isNotEmpty)
            _CampaignSection(
              narrow: narrow,
              title: 'Questions travelers ask us',
              child: Column(children: [
                for (final f in faq)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(f.q,
                        style: AppType.h3().copyWith(fontSize: 15)),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(f.a,
                              style: AppType.body()
                                  .copyWith(fontSize: 14, height: 1.5)),
                        ),
                      ),
                    ],
                  ),
              ]),
            ),
          // ── (i) Final CTA + the existing procurement-wired form ─────
          Container(
            key: _formKey,
            width: double.infinity,
            color: AppColors.ink50,
            padding: EdgeInsets.symmetric(
                horizontal: narrow ? 12 : 48, vertical: AppSpace.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: FlightInquirySection(
                campaign: _campaignTag(),
                lockedAirline: 'Saudia',
                title: s('formTitle').isEmpty
                    ? 'Request your promotional fare'
                    : s('formTitle'),
                subtitle: 'No payment now — we confirm the fare in '
                    'writing first.',
              ),
            ),
          ),
          // ── Micro-footer + terms ────────────────────────────────────
          Container(
            width: double.infinity,
            color: AppColors.ink950,
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(children: [
              Text(
                  'MavensFly Travel & Tours - Lahore, Pakistan - '
                  '+92 325 7359610',
                  textAlign: TextAlign.center,
                  style: AppType.bodySmall()
                      .copyWith(color: Colors.white70, fontSize: 12)),
              for (final line in termsLines)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(line,
                      textAlign: TextAlign.center,
                      style: AppType.bodySmall()
                          .copyWith(color: Colors.white38, fontSize: 10.5)),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _CampaignClosed extends StatelessWidget {
  const _CampaignClosed();
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.paper,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.flight_land,
                  size: 44, color: AppColors.ink300),
              const SizedBox(height: AppSpace.md),
              Text('This promotion has ended.',
                  textAlign: TextAlign.center, style: AppType.h2()),
              const SizedBox(height: AppSpace.sm),
              Text('New promotional fares are announced regularly — '
                  'see what is running now.',
                  textAlign: TextAlign.center, style: AppType.bodySmall()),
              const SizedBox(height: AppSpace.md),
              FilledButton(
                onPressed: () => GoRouter.of(context).go('/'),
                child: const Text('See current offers'),
              ),
            ]),
          ),
        ),
      );
}

// ── (a) HERO ──────────────────────────────────────────────────────────

/// Full-bleed navy→deep-blue aviation hero: gradient sky, a drawn
/// aircraft silhouette and a dashed flight arc (all vector — no image
/// bytes on a paid click's critical path), the campaign badge, the big
/// title and the booking-window chip. Reads as a MavensFly campaign for
/// Saudi Airlines promotional fares — no carrier logos, no partnership
/// wording.
class _CampaignHero extends StatelessWidget {
  const _CampaignHero({
    required this.narrow,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.bookingWindowText,
    required this.ctaPrimary,
    required this.ctaSecondary,
    required this.onPrimary,
    required this.onSecondary,
  });

  final bool narrow;
  final String badge;
  final String title;
  final String subtitle;
  final String bookingWindowText;
  final String ctaPrimary;
  final String ctaSecondary;
  final VoidCallback onPrimary;
  final VoidCallback onSecondary;

  @override
  Widget build(BuildContext context) {
    // Static vector sky behind live text: its own layer, so scrolling
    // never re-rasterizes the paint (same pattern as the landing page).
    return RepaintBoundary(
      child: Container(
        width: double.infinity,
        decoration:
            const BoxDecoration(gradient: AppColors.inkGradient),
        child: Stack(children: [
          const Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _HeroSkyPainter()),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
                horizontal: narrow ? 20 : 48,
                vertical: narrow ? 44 : 88),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (badge.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .06),
                          border: Border.all(
                              color: AppColors.gold400
                                  .withValues(alpha: .65)),
                          borderRadius:
                              BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(badge.toUpperCase(),
                            style:
                                AppType.eyebrow(color: AppColors.gold300)
                                    .copyWith(fontSize: 10.5)),
                      ),
                    SizedBox(height: narrow ? 18 : 26),
                    Semantics(
                      headingLevel: 1,
                      child: Text(title,
                          style: narrow
                              ? AppType.displayMobile(
                                  color: Colors.white)
                              : AppType.display(color: Colors.white)),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.md),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 620),
                        child: Text(subtitle,
                            style: AppType.body(
                                    color: AppColors.textOnDarkMuted)
                                .copyWith(
                                    fontSize: narrow ? 15 : 17,
                                    height: 1.6)),
                      ),
                    ],
                    if (bookingWindowText.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.lg),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .10),
                          border:
                              Border.all(color: AppColors.lineOnDark),
                          borderRadius:
                              BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.schedule,
                                  size: 16, color: AppColors.gold300),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(bookingWindowText,
                                    style: AppType.bodySmall(
                                            color: Colors.white)
                                        .copyWith(
                                            fontWeight:
                                                FontWeight.w700)),
                              ),
                            ]),
                      ),
                    ],
                    SizedBox(height: narrow ? 26 : 34),
                    Wrap(
                        spacing: AppSpace.md,
                        runSpacing: AppSpace.sm + 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          GoldButton(
                              label: ctaPrimary,
                              icon: Icons.airplane_ticket_outlined,
                              onPressed: onPrimary),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(
                                  color: Colors.white54),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 24, vertical: 18),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                      AppRadius.sm)),
                            ),
                            onPressed: onSecondary,
                            child: Text(ctaSecondary,
                                style: AppType.button()
                                    .copyWith(color: Colors.white)),
                          ),
                        ]),
                  ],
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Vector night-flight sky: a dashed great-circle arc with waypoint
/// dots and a stylized airliner silhouette, all at whisper alpha so the
/// headline stays the loudest thing on the band. Pure static paint —
/// painted once behind a RepaintBoundary, never animated.
class _HeroSkyPainter extends CustomPainter {
  const _HeroSkyPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;

    // Dashed flight arc from lower-left to upper-right.
    final arc = Path()
      ..moveTo(-w * .05, h * .92)
      ..quadraticBezierTo(w * .45, h * .05, w * 1.02, h * .38);
    final dashPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = Colors.white.withValues(alpha: .16);
    for (final metric in arc.computeMetrics()) {
      const dash = 10.0, gap = 9.0;
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(
            metric.extractPath(d, (d + dash).clamp(0, metric.length)),
            dashPaint);
        d += dash + gap;
      }
      // Waypoint dots along the arc.
      final dot = Paint()
        ..color = AppColors.gold300.withValues(alpha: .55);
      for (final f in const [0.16, 0.52, 0.88]) {
        final t = metric.getTangentForOffset(metric.length * f);
        if (t != null) canvas.drawCircle(t.position, 3, dot);
      }
    }

    // Stylized airliner silhouette (top view), upper right, nose toward
    // the top-right corner — following the arc's direction of travel.
    final plane = Path()
      ..moveTo(0, -62) // nose
      ..quadraticBezierTo(7, -54, 7, -26) // fuselage to wing root
      ..lineTo(74, 16) // leading edge, right wing
      ..lineTo(74, 26)
      ..lineTo(7, 4) // trailing edge back to fuselage
      ..lineTo(7, 40)
      ..lineTo(28, 56) // right tailplane
      ..lineTo(28, 64)
      ..lineTo(4, 56)
      ..quadraticBezierTo(0, 66, -4, 56) // tail cone
      ..lineTo(-28, 64)
      ..lineTo(-28, 56)
      ..lineTo(-7, 40)
      ..lineTo(-7, 4)
      ..lineTo(-74, 26)
      ..lineTo(-74, 16)
      ..lineTo(-7, -26)
      ..quadraticBezierTo(-7, -54, 0, -62)
      ..close();
    canvas
      ..save()
      ..translate(w * .78, h * .30)
      ..rotate(.62)
      ..scale((w / 900).clamp(.8, 1.6))
      ..drawPath(
          plane, Paint()..color = Colors.white.withValues(alpha: .08))
      ..restore();
  }

  @override
  bool shouldRepaint(_HeroSkyPainter oldDelegate) => false;
}

// ── (b) Announcement + booking timeline strip ─────────────────────────

class _AnnouncementStrip extends StatelessWidget {
  const _AnnouncementStrip({
    super.key,
    required this.narrow,
    required this.badgeLine,
    required this.bookingWindowText,
    required this.fareNote,
  });

  final bool narrow;
  final String badgeLine;
  final String bookingWindowText;
  final String fareNote;

  @override
  Widget build(BuildContext context) {
    final cells = <(IconData, String, String)>[
      (
        Icons.campaign_outlined,
        'CAMPAIGN',
        badgeLine.isEmpty
            ? 'MavensFly campaign for promotional fares'
            : badgeLine
      ),
      (
        Icons.schedule,
        'BOOKING WINDOW',
        bookingWindowText.isEmpty
            ? 'To be announced — submit your request early'
            : bookingWindowText
      ),
      if (fareNote.isNotEmpty)
        (Icons.airplane_ticket_outlined, 'INDICATIVE FARES', fareNote),
    ];
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(gradient: AppColors.bandGradient),
      padding: EdgeInsets.symmetric(
          horizontal: narrow ? 20 : 48, vertical: AppSpace.xl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Flex(
            direction: narrow ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, c) in cells.indexed) ...[
                if (i > 0)
                  SizedBox(
                      width: narrow ? 0 : AppSpace.md,
                      height: narrow ? AppSpace.sm + 4 : 0),
                Expanded(
                  flex: narrow ? 0 : 1,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpace.md + 2),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.line),
                      boxShadow: AppShadows.rest,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Icon(c.$1,
                              size: 16, color: AppColors.gold700),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(c.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.eyebrow(
                                        color: AppColors.textTertiary)
                                    .copyWith(
                                        fontSize: 10,
                                        letterSpacing: 1.8)),
                          ),
                        ]),
                        const SizedBox(height: 8),
                        Text(c.$3,
                            style: AppType.body().copyWith(
                                fontSize: 14.5,
                                height: 1.45,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary)),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── (c) Submit your passport in advance ───────────────────────────────

class _PassportSection extends StatelessWidget {
  const _PassportSection({
    required this.narrow,
    required this.note,
    required this.onWhatsApp,
  });

  final bool narrow;
  final String note;
  final VoidCallback onWhatsApp;

  @override
  Widget build(BuildContext context) {
    return _CampaignSection(
      narrow: narrow,
      title: 'Submit Your Passport in Advance',
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(narrow ? AppSpace.md + 4 : AppSpace.lg),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.line),
          boxShadow: AppShadows.rest,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (note.isNotEmpty) ...[
              Text(note,
                  style: AppType.body().copyWith(fontSize: 15.5)),
              const SizedBox(height: AppSpace.md),
            ],
            for (final line in const [
              'Documents are collected privately on WhatsApp or at our '
                  'Lahore office — never through public form fields on '
                  'this page.',
              'Quote your request number so your documents attach to '
                  'the right booking file.',
              'Your details stay with our ticketing desk and are used '
                  'only to prepare this booking.',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(Icons.lock_outline,
                            size: 16, color: AppColors.gold700),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(line,
                              style: AppType.bodySmall()
                                  .copyWith(height: 1.5))),
                    ]),
              ),
            const SizedBox(height: AppSpace.sm),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.whatsapp,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 22, vertical: 16)),
              onPressed: onWhatsApp,
              icon: const Icon(Icons.chat, size: 18),
              label: const Text('Send Passport Details on WhatsApp'),
            ),
          ],
        ),
      ),
    );
  }
}

// ── (d) B2B volume incentives ─────────────────────────────────────────

class _B2bSection extends StatelessWidget {
  const _B2bSection({required this.narrow, required this.tiers});

  final bool narrow;
  final List<CampaignTier> tiers;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.ink900,
      padding: EdgeInsets.symmetric(
          horizontal: narrow ? 20 : 48, vertical: AppSpace.xl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                headingLevel: 2,
                child: Text('Group & B2B volume incentives',
                    style: AppType.h2(color: Colors.white)
                        .copyWith(fontSize: narrow ? 22 : 28)),
              ),
              const SizedBox(height: AppSpace.sm),
              Text(
                  'For agents and group organizers booking on this '
                  'campaign — the more seats you confirm, the more the '
                  'group earns.',
                  style: AppType.bodySmall(
                      color: AppColors.textOnDarkMuted)),
              const SizedBox(height: AppSpace.lg),
              Wrap(
                spacing: AppSpace.md,
                runSpacing: AppSpace.md,
                children: [
                  for (final t in tiers)
                    Container(
                      width: narrow ? double.infinity : 296,
                      padding: const EdgeInsets.all(AppSpace.lg),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .05),
                        border:
                            Border.all(color: AppColors.lineOnDark),
                        borderRadius:
                            BorderRadius.circular(AppRadius.lg),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                              crossAxisAlignment:
                                  CrossAxisAlignment.end,
                              children: [
                                Text('${t.tickets}',
                                    style: AppType.price(
                                            color: Colors.white)
                                        .copyWith(fontSize: 40)),
                                const SizedBox(width: 6),
                                Padding(
                                  padding:
                                      const EdgeInsets.only(bottom: 7),
                                  child: Text('TICKETS',
                                      style: AppType.eyebrow(
                                              color:
                                                  AppColors.gold300)
                                          .copyWith(fontSize: 10)),
                                ),
                              ]),
                          const SizedBox(height: 10),
                          Row(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(top: 3),
                                  child: Icon(
                                      Icons.card_giftcard_outlined,
                                      size: 16,
                                      color: AppColors.gold400),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(t.benefit,
                                      style: AppType.body(
                                              color: Colors.white)
                                          .copyWith(
                                              fontSize: 15,
                                              height: 1.4)),
                                ),
                              ]),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              Text(
                  'Incentives are confirmed on your written group '
                  'quotation.',
                  style: AppType.bodySmall(
                          color: AppColors.textOnDarkFaint)
                      .copyWith(fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

// ── (e) Indicative fare panel ─────────────────────────────────────────

class _FarePanel extends StatelessWidget {
  const _FarePanel({
    required this.narrow,
    required this.fareNote,
    required this.disclaimer,
  });

  final bool narrow;
  final String fareNote;
  final String disclaimer;

  @override
  Widget build(BuildContext context) {
    return _CampaignSection(
      narrow: narrow,
      title: 'Indicative promotional fares',
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(narrow ? AppSpace.md + 4 : AppSpace.lg),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.line),
          boxShadow: AppShadows.rest,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(fareNote,
                      style: AppType.h2()
                          .copyWith(fontSize: narrow ? 20 : 26)),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.gold100,
                      border: Border.all(color: AppColors.gold200),
                      borderRadius:
                          BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text('INDICATIVE',
                        style: AppType.eyebrow(color: AppColors.gold700)
                            .copyWith(fontSize: 10)),
                  ),
                ]),
            const SizedBox(height: AppSpace.md),
            Flex(
              direction: narrow ? Axis.vertical : Axis.horizontal,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: narrow ? 0 : 1,
                  child: const _FareMeaning(
                    icon: Icons.trending_flat,
                    title: 'Indicative fare',
                    body: 'The advertised range for this campaign, as '
                        'released for the promotion. It tells you what '
                        'to expect — it is not yet your price.',
                  ),
                ),
                SizedBox(
                    width: narrow ? 0 : AppSpace.md,
                    height: narrow ? AppSpace.sm + 4 : 0),
                Expanded(
                  flex: narrow ? 0 : 1,
                  child: const _FareMeaning(
                    icon: Icons.verified_outlined,
                    title: 'Final confirmed fare',
                    body: 'The exact figure our desk confirms in '
                        'writing through the quotation process — the '
                        'only fare you are ever asked to pay.',
                  ),
                ),
              ],
            ),
            if (disclaimer.isNotEmpty) ...[
              const SizedBox(height: AppSpace.md),
              Text(disclaimer,
                  style: AppType.bodySmall()
                      .copyWith(fontSize: 12, height: 1.5)),
            ],
          ],
        ),
      ),
    );
  }
}

class _FareMeaning extends StatelessWidget {
  const _FareMeaning(
      {required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 17, color: AppColors.gold700),
          const SizedBox(width: 8),
          Expanded(
              child:
                  Text(title, style: AppType.h3().copyWith(fontSize: 14.5))),
        ]),
        const SizedBox(height: 6),
        Text(body,
            style: AppType.bodySmall().copyWith(height: 1.5)),
      ]),
    );
  }
}

// ── (f) Advance-payment policy ────────────────────────────────────────

class _AdvancePaymentSection extends StatelessWidget {
  const _AdvancePaymentSection(
      {required this.narrow, required this.terms});

  final bool narrow;
  final String terms;

  @override
  Widget build(BuildContext context) {
    return _CampaignSection(
      narrow: narrow,
      title: 'Advance payment policy',
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(narrow ? AppSpace.md + 4 : AppSpace.lg),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.account_balance_outlined,
                size: 22, color: AppColors.ink500),
            const SizedBox(width: AppSpace.md),
            // Admin-authored terms, rendered verbatim — this page never
            // invents or paraphrases financial conditions.
            Expanded(
              child: Text(terms,
                  style: AppType.body()
                      .copyWith(fontSize: 14.5, height: 1.65)),
            ),
          ],
        ),
      ),
    );
  }
}

// ── (g) How it works ──────────────────────────────────────────────────

class _HowItWorks extends StatelessWidget {
  const _HowItWorks({required this.narrow});
  final bool narrow;

  static const _steps = <(String, String)>[
    (
      'Submit your request',
      'Fill the form below — it takes under a minute and you receive '
          'a request number instantly.'
    ),
    (
      'We prepare your booking',
      'Our ticketing desk lines up names, documents and segments '
          'against your request number.'
    ),
    (
      'Booking window opens',
      'The moment the promotional window opens, prepared requests are '
          'booked first at the promotional fare.'
    ),
    (
      'Written confirmation',
      'You receive your exact fare in writing. Payment only after you '
          'confirm — never before.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return _CampaignSection(
      narrow: narrow,
      title: 'How it works',
      child: Flex(
        direction: narrow ? Axis.vertical : Axis.horizontal,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, step) in _steps.indexed) ...[
            if (i > 0)
              SizedBox(
                  width: narrow ? 0 : AppSpace.md,
                  height: narrow ? AppSpace.md : 0),
            Expanded(
              flex: narrow ? 0 : 1,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppColors.goldGradient),
                    child: Text('${i + 1}',
                        style: AppType.button().copyWith(
                            color: Colors.white, fontSize: 15)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(step.$1,
                            style:
                                AppType.h3().copyWith(fontSize: 15)),
                        const SizedBox(height: 4),
                        Text(step.$2,
                            style: AppType.bodySmall()
                                .copyWith(height: 1.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Shared section frame ──────────────────────────────────────────────

class _CampaignSection extends StatelessWidget {
  const _CampaignSection(
      {required this.narrow, required this.title, required this.child});
  final bool narrow;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(
            horizontal: narrow ? 20 : 48, vertical: AppSpace.xl),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title.isNotEmpty) ...[
                  Semantics(
                    headingLevel: 2,
                    child: Text(title,
                        style: AppType.h2()
                            .copyWith(fontSize: narrow ? 22 : 28)),
                  ),
                  const SizedBox(height: AppSpace.md),
                ],
                child,
              ],
            ),
          ),
        ),
      );
}
