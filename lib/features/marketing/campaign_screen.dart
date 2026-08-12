/// The public campaign page — /promo/{slug}.
///
/// Renders whatever the Marketing Pages CMS PUBLISHED for the slug;
/// the Saudia campaign's researched defaults (marketing_page.dart) are
/// the fallback until a document exists, so the ad link works from day
/// one and the marketing team takes over without a deploy.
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
import '../../data/api_base.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/models/marketing_page.dart';
import '../flights/flight_inquiry_section.dart';

class CampaignScreen extends StatefulWidget {
  const CampaignScreen({super.key, required this.slug, this.utm = const {}});
  final String slug;
  final Map<String, String> utm;

  @override
  State<CampaignScreen> createState() => _CampaignScreenState();
}

class _CampaignScreenState extends State<CampaignScreen> {
  final _formKey = GlobalKey();
  bool _viewCounted = false;

  /// Fire-and-forget campaign analytics through the API — the public
  /// client cannot (and must not) write campaign stats to Firestore.
  void _track(String type) {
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
    if (!_viewCounted) {
      _viewCounted = true;
      _track('view');
    }
  }

  void _openWhatsApp(Map<String, dynamic> c) {
    _track('wa');
    final number = (c['whatsapp'] as String? ?? '923257359610')
        .replaceAll(RegExp(r'[^0-9]'), '');
    final text = Uri.encodeComponent(c['whatsappPrefill'] as String? ?? '');
    openExternal('https://wa.me/$number?text=$text');
  }

  void _scrollToForm() {
    final ctx = _formKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!FirebaseBootstrap.initialized) {
      return _CampaignBody(
          content: saudiPromoSeed,
          onWhatsApp: _openWhatsApp,
          onQuote: _scrollToForm,
          formKey: _formKey,
          utm: widget.utm);
    }
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      // Doc id == slug: a single public `get`, which the rules allow —
      // a slug query would be a `list`, which they deliberately do not.
      stream: FirebaseFirestore.instance
          .collection('marketingPages')
          .doc(widget.slug)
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
          if (widget.slug == 'saudi-promo-tickets') {
            return _CampaignBody(
                content: saudiPromoSeed,
                onWhatsApp: _openWhatsApp,
                onQuote: _scrollToForm,
                formKey: _formKey,
                utm: widget.utm);
          }
          return const _CampaignClosed();
        }
        if (!page.liveNow) return const _CampaignClosed();
        final content = page.published.isNotEmpty
            ? page.published
            : (widget.slug == 'saudi-promo-tickets'
                ? saudiPromoSeed
                : page.draft);
        return _CampaignBody(
            content: content,
            onWhatsApp: _openWhatsApp,
            onQuote: _scrollToForm,
            formKey: _formKey,
            utm: widget.utm);
      },
    );
  }
}

class _CampaignClosed extends StatelessWidget {
  const _CampaignClosed();
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.paper,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('This promotion has ended.', style: AppType.h2()),
            const SizedBox(height: AppSpace.md),
            FilledButton(
              onPressed: () => GoRouter.of(context).go('/'),
              child: const Text('See current offers'),
            ),
          ]),
        ),
      );
}

class _CampaignBody extends StatelessWidget {
  const _CampaignBody({
    required this.content,
    required this.onWhatsApp,
    required this.onQuote,
    required this.formKey,
    required this.utm,
  });
  final Map<String, dynamic> content;
  final void Function(Map<String, dynamic>) onWhatsApp;
  final VoidCallback onQuote;
  final GlobalKey formKey;
  final Map<String, String> utm;

  String s(String key) => content[key] as String? ?? '';
  List<dynamic> l(String key) => content[key] as List? ?? const [];

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final c = content;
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
                        backgroundColor: const Color(0xFF25D366),
                        foregroundColor: Colors.white),
                    onPressed: () => onWhatsApp(c),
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
            color: AppColors.ink900,
            padding: EdgeInsets.symmetric(
                horizontal: narrow ? 16 : 48, vertical: 14),
            child: Row(children: [
              Text('MavensFly',
                  style: AppType.h3()
                      .copyWith(color: Colors.white, fontSize: 18)),
              const Spacer(),
              if (s('badge').isNotEmpty && !narrow)
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.gold500),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(s('badge'),
                      style: AppType.eyebrow(color: AppColors.gold500)
                          .copyWith(fontSize: 10.5)),
                ),
            ]),
          ),
          // ── Hero + fare card ──────────────────────────────────────────
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.ink900, AppColors.ink800],
              ),
            ),
            padding: EdgeInsets.symmetric(
                horizontal: narrow ? 20 : 48,
                vertical: narrow ? 36 : 64),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s('heading'),
                      style: AppType.h1().copyWith(
                          color: Colors.white,
                          fontSize: narrow ? 30 : 44,
                          height: 1.15)),
                  const SizedBox(height: AppSpace.md),
                  Text(s('subheading'),
                      style: AppType.body().copyWith(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: narrow ? 15 : 17,
                          height: 1.5)),
                  const SizedBox(height: AppSpace.lg),
                  // Fare card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpace.lg),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s('fareCardTitle'),
                            style: AppType.eyebrow(
                                color: AppColors.textSecondary)),
                        const SizedBox(height: 6),
                        Text(s('fareBand'),
                            style: AppType.h2()
                                .copyWith(fontSize: narrow ? 22 : 28)),
                        if (s('promoPrice').isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Wrap(
                              spacing: 12,
                              crossAxisAlignment:
                                  WrapCrossAlignment.center,
                              children: [
                                if (s('originalPrice').isNotEmpty)
                                  Text(s('originalPrice'),
                                      style: AppType.body().copyWith(
                                          decoration: TextDecoration
                                              .lineThrough,
                                          color:
                                              AppColors.textTertiary)),
                                Text(s('promoPrice'),
                                    style: AppType.h3().copyWith(
                                        color: AppColors.success)),
                                if (s('discountLabel').isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: AppColors.success
                                          .withValues(alpha: .1),
                                      borderRadius:
                                          BorderRadius.circular(999),
                                    ),
                                    child: Text(s('discountLabel'),
                                        style: AppType.eyebrow(
                                            color: AppColors.success)),
                                  ),
                              ]),
                        ],
                        const SizedBox(height: 6),
                        Text(s('fareNote'),
                            style: AppType.bodySmall()
                                .copyWith(fontSize: 11.5)),
                        const SizedBox(height: AppSpace.md),
                        Wrap(spacing: 10, runSpacing: 8, children: [
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF25D366),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 22, vertical: 16)),
                            onPressed: () => onWhatsApp(c),
                            icon: const Icon(Icons.chat, size: 18),
                            label: Text(s('primaryCtaLabel')),
                          ),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 22, vertical: 16)),
                            onPressed: onQuote,
                            child: Text(s('secondaryCtaLabel')),
                          ),
                        ]),
                        if (s('urgencyLine').isNotEmpty) ...[
                          const SizedBox(height: AppSpace.sm),
                          Text(s('urgencyLine'),
                              style: AppType.bodySmall().copyWith(
                                  color: AppColors.error,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // ── Why strip ────────────────────────────────────────────────
          if (l('whyBullets').isNotEmpty)
            _Section(
              narrow: narrow,
              title: s('whyTitle'),
              child: Wrap(
                spacing: AppSpace.md,
                runSpacing: AppSpace.sm,
                children: [
                  for (final b in l('whyBullets'))
                    SizedBox(
                      width: narrow ? double.infinity : 440,
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: Icon(Icons.check_circle_outline,
                                  size: 18, color: AppColors.gold700),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                                child: Text('$b',
                                    style: AppType.body()
                                        .copyWith(fontSize: 14.5))),
                          ]),
                    ),
                ],
              ),
            ),
          // ── The conversion form (existing procurement-wired form) ────
          Container(
            key: formKey,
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
                    ? 'Request your exact fare'
                    : s('formTitle'),
                subtitle: 'No payment now — we confirm the fare in '
                    'writing first.',
              ),
            ),
          ),
          // ── Trust strip ──────────────────────────────────────────────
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
                          size: 16, color: AppColors.gold500),
                      const SizedBox(width: 6),
                      Text('$t',
                          style: AppType.bodySmall().copyWith(
                              color:
                                  Colors.white.withValues(alpha: .9))),
                    ]),
                ],
              ),
            ),
          // ── FAQ ──────────────────────────────────────────────────────
          if (l('faqs').isNotEmpty)
            _Section(
              narrow: narrow,
              title: 'Questions pilgrims ask us',
              child: Column(children: [
                for (final f in l('faqs'))
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text((f as Map)['q'] as String? ?? '',
                        style: AppType.h3().copyWith(fontSize: 15)),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(f['a'] as String? ?? '',
                              style: AppType.body()
                                  .copyWith(fontSize: 14, height: 1.5)),
                        ),
                      ),
                    ],
                  ),
              ]),
            ),
          // ── Final CTA + micro-footer ────────────────────────────────
          _Section(
            narrow: narrow,
            title: s('finalCtaLine'),
            child: Center(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 28, vertical: 18)),
                onPressed: () => onWhatsApp(c),
                icon: const Icon(Icons.chat, size: 18),
                label: Text(s('primaryCtaLabel')),
              ),
            ),
          ),
          Container(
            width: double.infinity,
            color: AppColors.ink900,
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(children: [
              Text(
                  'MavensFly Travel & Tours - Lahore, Pakistan - '
                  '+92 325 7359610',
                  textAlign: TextAlign.center,
                  style: AppType.bodySmall()
                      .copyWith(color: Colors.white70, fontSize: 12)),
              if (s('terms').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(s('terms'),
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

  /// Campaign tag carried onto the CRM lead: campaign name plus any UTM
  /// parameters from the ad click, so attribution survives end to end.
  String _campaignTag() {
    final base = s('heading').isEmpty ? 'Campaign' : s('heading');
    if (utm.isEmpty) return base;
    final parts = [
      for (final k in ['utm_source', 'utm_medium', 'utm_campaign',
        'utm_content', 'utm_term'])
        if ((utm[k] ?? '').isNotEmpty) '$k=${utm[k]}',
    ];
    return parts.isEmpty ? base : '$base | ${parts.join('&')}';
  }
}

class _Section extends StatelessWidget {
  const _Section(
      {required this.narrow, required this.title, required this.child});
  final bool narrow;
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(
            horizontal: narrow ? 20 : 48, vertical: AppSpace.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title.isNotEmpty) ...[
                Text(title,
                    style:
                        AppType.h2().copyWith(fontSize: narrow ? 22 : 28)),
                const SizedBox(height: AppSpace.md),
              ],
              child,
            ],
          ),
        ),
      );
}
