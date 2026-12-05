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

import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/reveal.dart';
import '../../data/api_base.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/models/marketing_page.dart';
import '../flights/flight_inquiry_section.dart';
import 'campaign_form_spec.dart';
import 'marketing_lead_form.dart';
import 'seo_head_stub.dart'
    if (dart.library.js_interop) 'seo_head_web.dart';

/// SAUDIA-inspired campaign greens: the deep emerald of the airline's
/// current identity, used as ACCENTS against MavensFly's navy — a
/// visual relationship, not a green re-skin, and no carrier logo or
/// partnership wording anywhere.
const _campaignGreenDeep = Color(0xFF0B3A2E);
const _campaignGreen = Color(0xFF14543F);
const _campaignGreenSoft = Color(0xFF7FB8A4);

/// Campaign gold. NOT AppColors.gold* — those are blue in this brand's
/// palette (gold300 is #7FBFF6), which is why the hero's accents and
/// primary CTA read as blue-on-green before this existed.
const _campaignGold = Color(0xFFC9A227);
const _campaignGoldSoft = Color(0xFFE7CE86);

/// WhatsApp green, darkened for WHITE TEXT.
///
/// AppColors.whatsapp is the brand's own #25D366 — correct as a brand
/// mark, and 2.93:1 behind white type, which fails WCAG AA outright.
/// This page put white on it twice, including on the sticky mobile bar
/// that is the primary conversion control on a phone. #0E7A38 keeps the
/// colour unmistakably WhatsApp and measures 5.44:1 against white.
///
/// Deliberately page-local: AppColors.whatsapp is consumed elsewhere as
/// an icon tint on light grounds, where it is fine, and changing the
/// token would move colour on pages nobody asked me to touch.
const _campaignWhatsApp = Color(0xFF0E7A38);

/// Admin copy wins; empty falls back to the built-in default.
String _or(String v, String d) => v.trim().isEmpty ? d : v.trim();

/// Defensive readers for published campaign values, mirroring
/// `marketing_page.dart` (`_str` / `_list`). A campaign document is
/// written by more than one hand, so a stored field's TYPE is not a
/// contract: a fare saved as a number, a bool, or a Timestamp must
/// degrade to text/empty — never throw and take down the whole public
/// ad page. Well-formed values pass through unchanged.
String _strOf(Object? v) =>
    v == null ? '' : (v is String ? v : v.toString());

List<dynamic> _listOf(Object? v) => v is List ? v : const [];

/// The campaign's automatic lifecycle, derived from the two configured
/// moments (booking opens / booking closes) — never set by hand:
/// pre -> live -> endingSoon (<24h left) -> closed. `none` when no
/// date is configured at all.
enum CampaignPhase { none, pre, live, endingSoon, closed }

(CampaignPhase, DateTime?) campaignPhase(
    String startIso, String endIso, DateTime now) {
  final start = DateTime.tryParse(startIso.trim())?.toLocal();
  final end = DateTime.tryParse(endIso.trim())?.toLocal();
  if (start == null && end == null) return (CampaignPhase.none, null);
  if (start != null && now.isBefore(start)) {
    return (CampaignPhase.pre, start);
  }
  if (end != null) {
    if (now.isAfter(end)) return (CampaignPhase.closed, null);
    if (end.difference(now) < const Duration(hours: 24)) {
      return (CampaignPhase.endingSoon, end);
    }
    return (CampaignPhase.live, end);
  }
  return (CampaignPhase.live, null);
}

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
        // A PUBLISHED page whose visibility window has not opened yet is
        // an "opens soon" page, NEVER an "ended" one (live trap, 14 Aug
        // 2026: the admin set the page start to the booking-open date
        // and every ad click read "This promotion has ended." before
        // the promo began). The renderer gets the start moment so its
        // countdown machine can count down to it.
        final startAt = page.startAt;
        final preStart = page.status == 'published' &&
            startAt != null &&
            DateTime.now().isBefore(startAt);
        return CampaignPageView(
            slug: slug,
            content: content,
            serviceKey: page.serviceKey,
            campaign: page.campaign ??
                (slug == 'saudi-promo-tickets'
                    ? saudiCampaignSeed
                    : const CampaignConfig()),
            live: page.liveNow,
            pageOpensAtIso: preStart ? startAt.toIso8601String() : '',
            form: page.form,
            seo: page.seo,
            utm: utm);
      },
    );
  }
}

/// The hero, as two columns on a laptop and one on a phone.
///
/// ── WHY IT IS NOT ONE COLUMN ANY MORE ──────────────────────────────────
///
/// Everything in this hero was stacked in a single left-aligned column
/// inside a 980px shell, with the subtitle capped at 620. On a 1440
/// viewport that left the right-hand third of the hero empty — the
/// headline, the fare and both buttons all hugging the left edge with a
/// dark void beside them. Nothing was broken and nothing overflowed; it
/// simply read as a phone layout that had been allowed to grow wider,
/// which is exactly what "basic" looks like on a desktop.
///
/// The split is along the meaning, not down the middle. The NARRATIVE —
/// who is selling, what the campaign is, the promise — stays on the
/// left where reading starts. The OFFER — the fare, the booking window,
/// the countdown, the two buttons — becomes an object on the right: the
/// thing a visitor came to act on, in a container that says so.
///
/// On a phone there is no room for two of anything, so the same two
/// lists render as one column in the same order and the layout is
/// unchanged from what shipped.
class _HeroLayout extends StatelessWidget {
  const _HeroLayout({
    required this.narrow,
    required this.narrative,
    required this.offer,
  });

  final bool narrow;
  final List<Widget> narrative;
  final List<Widget> offer;

  @override
  Widget build(BuildContext context) {
    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [...narrative, ...offer],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: narrative,
          ),
        ),
        const SizedBox(width: 56),
        Expanded(
          flex: 5,
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.lg, vertical: AppSpace.lg),
            decoration: BoxDecoration(
              // Glass over the photograph rather than a solid panel: the
              // hero image is the reason this page feels like travel,
              // and a filled card here would punch a hole in it.
              color: Colors.white.withValues(alpha: .08),
              border: Border.all(color: AppColors.lineOnDark),
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: offer,
            ),
          ),
        ),
      ],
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
    this.serviceKey = '',
    this.form,
    this.live = true,
    this.pageOpensAtIso = '',
    this.seo = const {},
    this.utm = const {},
  });

  final String slug;
  final Map<String, dynamic> content;
  final CampaignConfig campaign;

  /// Which service this campaign sells — the public mirror of
  /// `CampaignRouting.serviceKey`. Decides which form is mounted; see
  /// [_CampaignPageViewState._serviceForm]. Empty means a page saved
  /// before the field existed, and keeps the historic flight form.
  final String serviceKey;

  /// This campaign's own questions, when marketing has edited them.
  /// Null keeps the built-in spec for [serviceKey] — see [campaignForm].
  final MarketingFormSpec? form;

  final bool live;

  /// Non-empty when the page is published but its visibility window has
  /// not opened yet: the ISO moment it opens. The page then renders in
  /// full with the countdown aimed at this moment — an ad clicked
  /// before launch must read "opens soon", never "ended".
  final String pageOpensAtIso;
  final Map<String, dynamic> seo;
  final Map<String, String> utm;

  @override
  State<CampaignPageView> createState() => _CampaignPageViewState();
}

class _CampaignPageViewState extends State<CampaignPageView> {
  final _formKey = GlobalKey();
  final _detailsKey = GlobalKey();

  /// Owns the page scroll so [_scrollTo] has a visible fallback
  /// (back to the top) when its target section is not mounted.
  final _pageScroll = ScrollController();
  bool _viewCounted = false;

  @override
  void dispose() {
    _pageScroll.dispose();
    super.dispose();
  }

  String s(String key) => _strOf(widget.content[key]);
  List<dynamic> l(String key) => _listOf(widget.content[key]);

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
    // The admin's SEO fields, actually written to the document head —
    // shared links and search results carry the campaign's own title,
    // description and OG image instead of the app shell's generics.
    // Disabled/out-of-window pages declare noindex so a dead promo
    // never lingers in the index.
    final seoTitle = _strOf(widget.seo['title']).trim();
    applyCampaignSeo(
      title: seoTitle.isNotEmpty
          ? seoTitle
          : '${_heroTitle()} — MavensFly Travel & Tours',
      description: _strOf(widget.seo['description']).trim(),
      canonical: widget.slug.isEmpty
          ? ''
          : 'https://mavensflytravel.com/promo/${widget.slug}',
      ogTitle: _strOf(widget.seo['ogTitle']).trim(),
      ogDescription: _strOf(widget.seo['ogDescription']).trim(),
      ogImage: _strOf(widget.seo['ogImage']).trim(),
      noindex: !widget.live || widget.seo['noindex'] == true,
    );
  }

  void _openCampaignWhatsApp() {
    _track('wa');
    final number = (s('whatsapp').isEmpty ? '923257359610' : s('whatsapp'))
        .replaceAll(RegExp(r'[^0-9]'), '');
    final text = Uri.encodeComponent(s('whatsappPrefill'));
    openExternalWithFeedback('https://wa.me/$number?text=$text',
        failureMessage: 'Could not open WhatsApp — your browser may '
            'have blocked the new tab. Allow popups for this site, '
            'or message us on the number shown on this page.');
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
      return;
    }
    // NEW-13: the target section is not mounted (closed/ended states
    // render no form) — the CTA used to do nothing at all, which to
    // a paid visitor reads as a broken page. Fall back visibly to
    // the top of the page, where the hero and its contact actions
    // are, and leave a debug trace of the missing target.
    debugPrint('campaign _scrollTo: target not mounted — '
        'falling back to top of page');
    if (_pageScroll.hasClients) {
      _pageScroll.animateTo(0,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOut);
    }
  }

  String _heroTitle() {
    final c = widget.campaign;
    if (c.heroTitle.isNotEmpty) return c.heroTitle;
    return s('heading').isEmpty ? 'MavensFly Campaign' : s('heading');
  }

  /// The campaign NAME carried onto the CRM lead — the hero title, the
  /// same string the generated forms stamp. This used to append the raw
  /// utm_* pairs ("Saudia Promo | utm_source=facebook&utm_campaign=…"),
  /// which made Leads & CRM's campaign filter — an exact match — list
  /// one entry per ad click. The UTM map already rides on the lead's
  /// `attribution`, where the report reads it.
  String _campaignTag() => _heroTitle();

  /// The form this campaign's visitor is actually asked to fill in.
  ///
  /// Every campaign page in this project used to mount the FLIGHT
  /// itinerary form, whatever the campaign sold: an Umrah landing page
  /// asked for a cabin class and a trip type, and a hotel campaign had
  /// nowhere to say how many rooms. `serviceKey` has existed on the
  /// campaign's routing since routing shipped, but it only ever reached
  /// the vendor sheet's columns — never the question the customer sees.
  ///
  /// Three outcomes, in this order and for these reasons:
  ///
  ///   flight (and every page saved before `serviceKey` existed) keeps
  ///   [FlightInquirySection] exactly as it was. It is richer than any
  ///   generated form — multi-city segments, a locked airline, optional
  ///   passport slots — and it is what the LIVE Saudia promo renders
  ///   today. Replacing it would be a downgrade dressed as a feature.
  ///
  ///   a service with a spec in `kMarketingForms` gets its own
  ///   questions, rendered by [MarketingLeadForm].
  ///
  ///   a service with no spec yet says so plainly and hands the visitor
  ///   to WhatsApp. Falling back to the flight form is precisely the
  ///   defect being fixed, and a wrong form loses the lead more quietly
  ///   than no form does.
  Widget _serviceForm() {
    final key = widget.serviceKey.trim();
    if (key.isEmpty || key == 'flight') {
      return FlightInquirySection(
        campaign: _campaignTag(),
        // The page's one action, in the page's colour. Gold
        // on the campaign's deep green is 5.23:1 — the same
        // pairing the hero CTA already uses, so the form's
        // submit stops being a third identity.
        ctaColor: _campaignGold,
        ctaOnColor: _campaignGreenDeep,
        headerGradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_campaignGreenDeep, _campaignGreen],
        ),
        // The slug IS the campaign's procurement identity:
        // the backend routes on it so this promo's requests
        // reach only the suppliers the admin picked for it.
        campaignId: widget.slug,
        // Passport slots follow the campaign's own switch
        // (Show passport section in the editor) — a future
        // campaign that does not want passports turns it off
        // there, no code change. When on: one optional slot
        // per selected traveller, each with its small gender
        // heading. Staff-only storage; suppliers never see
        // them.
        collectPassports: widget.campaign.showPassport,
        // Count the conversion. Without this the campaign's
        // lead total and conversion rate in the admin stay
        // at zero no matter how well the page performs.
        onSubmitted: (_) => _track('lead'),
        // The carrier the form locks to comes from the same
        // CMS field the hero wordmark uses — a Qatar or PIA
        // campaign types its airline once and both agree.
        lockedAirline: s('airlineName').isEmpty
            ? 'Saudia'
            : s('airlineName'),
        title: s('formTitle').isEmpty
            ? 'Plan Your Trip — We Handle the Fare'
            : s('formTitle'),
        subtitle: _or(
            widget.campaign.formSubtitle,
            'Tell us your route, dates and travellers. Our '
            'team reviews your requirement and comes back '
            'with the available fare — no payment before '
            'written confirmation.'),
      );
    }
    final spec = campaignForm(widget.form, key);
    if (spec == null) return _NoFormYet(onWhatsApp: _openCampaignWhatsApp);
    return MarketingLeadForm(
      spec: spec,
      // The slug IS the campaign's procurement identity: the backend
      // forks vendor routing on it.
      campaignSlug: widget.slug,
      // The hero title, not the slug: this string can reach a vendor
      // sheet, and "saudi-promo-tickets" in a Service column is how a
      // supplier came to be told the service was a URL.
      campaignName: _heroTitle(),
      accent: _campaignGold,
      title: s('formTitle').isEmpty
          ? 'Get your ${spec.serviceLabel.toLowerCase()} quote'
          : s('formTitle'),
      subtitle: _or(
          widget.campaign.formSubtitle,
          'Tell us what you need. Our team reviews it and comes back '
          'with the price — no payment before written confirmation.'),
      // Count the conversion. Without this the campaign's lead total
      // and conversion rate in the admin stay at zero however well the
      // page performs — the same wiring the flight form already has.
      onSubmitted: (_) => _track('lead'),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Not live AND not merely early → genuinely over (or paused): the
    // ended screen. Merely early → fall through and render the full
    // page in its "opens soon" state; an ad-landing page that says
    // "ended" before launch actively kills the campaign it advertises.
    //
    // The second clause used to be the ONLY protection, and it depends
    // on an optional field: "Page visible from" is blank on the live
    // Saudi campaign, so an unpublish before launch would have shown
    // "This promotion has ended" on a page advertising a window that
    // had not opened yet. The booking-opens date is independent
    // evidence of the same fact — a campaign whose booking window is
    // still in the future has self-evidently not ended — so it counts
    // too, and the state no longer hangs on one field being filled in.
    final opensLater = () {
      final opens = DateTime.tryParse(widget.campaign.countdownAtIso.trim());
      return opens != null && DateTime.now().toUtc().isBefore(opens.toUtc());
    }();
    if (!widget.live && widget.pageOpensAtIso.isEmpty && !opensLater) {
      return _CampaignClosed(
        title: _or(widget.campaign.endedTitle,
            'This promotion has ended.'),
        body: _or(
            widget.campaign.endedBody,
            'New promotional fares are announced regularly — '
            'see what is running now.'),
      );
    }
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final cfg = widget.campaign;
    // The provider line in the hero now says MAVENSFLY TRAVEL & TOURS,
    // so a badge that opens "MavensFly Campaign ·" says the same name
    // twice in two stacked eyebrows. Strip the prefix for display only
    // — the admin's saved text is untouched, and a badge that does not
    // start that way is rendered exactly as written.
    final rawBadge = cfg.badgeLine.isNotEmpty ? cfg.badgeLine : s('badge');
    final badge = RegExp(r'^\s*mavensfly\s+campaign\s*[·\-–—:]\s*',
                caseSensitive: false)
            .hasMatch(rawBadge)
        ? rawBadge.replaceFirst(
            RegExp(r'^\s*mavensfly\s+campaign\s*[·\-–—:]\s*',
                caseSensitive: false),
            '')
        : rawBadge;
    final ctaPrimary =
        cfg.ctaPrimary.isNotEmpty ? cfg.ctaPrimary : 'Reserve My Seats';
    final ctaSecondary = cfg.ctaSecondary.isNotEmpty
        ? cfg.ctaSecondary
        : 'See Campaign Details';
    // ── ONE price, one source ────────────────────────────────────────
    //
    // The fare lived in three fields: the structured `fareFrom`/`fareTo`
    // that the big showcase renders, and a free-text `fareNote` that the
    // summary card rendered. They drifted, and the page advertised
    // 135,000–145,000 in one place while the campaign's own numbers said
    // something else — on a live promotional page, to real customers.
    //
    // A price with two homes will always eventually disagree with
    // itself. So when the structured numbers exist they WIN and the line
    // is composed from them; the free-text note survives only for
    // campaigns that never filled the numbers in.
    // One method, in the model, so the page and the admin's warning
    // agree by construction rather than by two copies of the same
    // precedence rule drifting apart — which is the bug being fixed.
    final fareNote = () {
      final line = cfg.indicativeFareLine();
      return line.isNotEmpty ? line : s('fareNote');
    }();
    // The BOOKING WINDOW card. Derived from the ISO pair whenever they
    // are set, and it renders NOTHING rather than a placeholder — the
    // card hides itself instead of announcing that dates nobody has are
    // unknown. See CampaignConfig.bookingWindowLine.
    final bookingWindow = cfg.bookingWindowLine();
    final faq = cfg.faq.isNotEmpty
        ? cfg.faq
        : [
            for (final f in l('faqs'))
              if (f is Map) CampaignFaqItem.fromMap(f),
          ];
    final termsLines = cfg.termsLines.isNotEmpty
        ? cfg.termsLines
        : [if (s('terms').isNotEmpty) s('terms')];
    // What the countdown machinery aims at: the admin's booking-open
    // moment when set, else the page's own not-yet-open visibility
    // start — so an early ad click always sees a real countdown.
    final countdownStartIso = cfg.countdownAtIso.trim().isNotEmpty
        ? cfg.countdownAtIso
        : widget.pageOpensAtIso;

    return Scaffold(
      backgroundColor: AppColors.paper,
      // ── Sticky mobile action bar ────────────────────────────────────
      //
      // Paid mobile traffic converts on the thumb bar or not at all, and
      // it wants two different things: some people fill the form, some
      // people want to talk to a human first. One button forced everyone
      // down one of those roads — and the label it carried ("Get This
      // Week's Fare on WhatsApp") was long enough to be truncated on a
      // real phone, which is how a call-to-action ends up reading as
      // "Get This Week's Fare on What".
      //
      // So: two, side by side, each with a short label that fits.
      // Submit is the primary (solid gold — it is the campaign's own
      // colour and the action the page exists for); WhatsApp is the
      // green everyone recognises. Equal width, because neither is a
      // second-class choice.
      //
      // The form button only appears when there IS a form (admin toggle
      // showTicketForm); with the form off, WhatsApp takes the full
      // width rather than leaving a dead half-bar.
      bottomNavigationBar: narrow && (cfg.showWhatsApp || cfg.showTicketForm)
          ? Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Color(0x1F000000),
                    blurRadius: 16, offset: Offset(0, -2))],
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Row(children: [
                    if (cfg.showTicketForm)
                      Expanded(
                        child: _BarButton(
                          // Short enough to survive a 360px phone with
                          // the icon beside it. The full sentence lives
                          // on the semantics label, and on the form
                          // heading this scrolls to.
                          label: 'Send query',
                          semantics: 'Submit your Saudi promotional '
                              'ticket query',
                          icon: Icons.flight_takeoff,
                          background: _campaignGold,
                          foreground: const Color(0xFF06281F),
                          weight: FontWeight.w800,
                          onPressed: () => _scrollTo(_formKey),
                        ),
                      ),
                    if (cfg.showTicketForm && cfg.showWhatsApp)
                      const SizedBox(width: 10),
                    if (cfg.showWhatsApp)
                      Expanded(
                        child: _BarButton(
                          label: 'WhatsApp',
                          semantics: 'Chat with MavensFly on WhatsApp',
                          icon: Icons.chat,
                          background: _campaignWhatsApp,
                          foreground: Colors.white,
                          weight: FontWeight.w700,
                          onPressed: _openCampaignWhatsApp,
                        ),
                      ),
                  ]),
                ),
              ),
            )
          : null,
      body: SingleChildScrollView(
        controller: _pageScroll,
        child: Column(children: [
          // ── Header: light band, real logo, one way home ────────────
          // Light rather than the old navy: against the deep emerald
          // hero it reads as a proper masthead instead of a second dark
          // stripe, and the company mark gets full contrast. The logo is
          // a link home — a paid visitor who wants to check the company
          // is real should not have to type the domain.
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: EdgeInsets.symmetric(
                horizontal: narrow ? 16 : 48, vertical: 12),
            child: Row(children: [
              Semantics(
                link: true,
                label: 'MavensFly Travel & Tours — home',
                child: InkWell(
                  onTap: () => context.go('/'),
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    // The asset is 1200x443. Rendered at 36px high with
                    // Flutter's default (low) filter that is a ~12x
                    // downscale through a bilinear tap — which is
                    // exactly why the mark looked soft. cacheHeight
                    // decodes it near its display size and medium
                    // filtering does the rest.
                    child: Image.asset('assets/images/logo.png',
                        height: 40,
                        cacheHeight: 120,
                        filterQuality: FilterQuality.medium,
                        isAntiAlias: true,
                        errorBuilder: (_, _, _) => Text('MavensFly',
                            style: AppType.h3().copyWith(
                                color: AppColors.ink900, fontSize: 18))),
                  ),
                ),
              ),
              const Spacer(),
              // A real phone number in the masthead: campaign traffic
              // that wants to talk to a human converts on the call, not
              // on a form.
              if (!narrow)
                TextButton.icon(
                  onPressed: _openCampaignWhatsApp,
                  icon: const Icon(Icons.chat_outlined, size: 18),
                  style: TextButton.styleFrom(
                      foregroundColor: AppColors.ink800),
                  // A short action label, NOT the footer's contact
                  // line: a masthead button is a verb, and repeating
                  // the same phone-number string twice on one page
                  // reads as a mistake.
                  label: Text('WhatsApp us',
                      style: AppType.bodySmall(color: AppColors.ink800)
                          .copyWith(fontWeight: FontWeight.w600)),
                ),
            ]),
          ),
          // ── (a) HERO ────────────────────────────────────────────────
          _CampaignHero(
            narrow: narrow,
            badge: badge,
            airlineName:
                s('airlineName').isEmpty ? 'SAUDIA' : s('airlineName'),
            heroImageUrl: s('heroImageUrl'),
            title: _heroTitle(),
            subtitle: cfg.heroSubtitle.isNotEmpty
                ? cfg.heroSubtitle
                : s('subheading'),
            bookingWindowText: cfg.bookingWindowText,
            // The offer, in the hero. It used to land ~765px down the
            // page — below the fold on every phone — on a paid-ads
            // landing page whose entire job is that number. Same source
            // as the showcase below, so there is still one price.
            // The ENTRY price only. The showcase below states the full
            // range; a hero that repeats the range — and its label —
            // says the same thing twice in one screen. "Starting from"
            // is the number a visitor is deciding on.
            fareRange: cfg.fareFrom.trim().isEmpty
                ? ''
                : '${cfg.fareCurrency.trim().isEmpty
                    ? 'PKR'
                    : cfg.fareCurrency.trim()} ${cfg.fareFrom.trim()}',
            fareLabel: 'Starting from',
            countdownAtIso: countdownStartIso,
            bookingEndsAtIso: cfg.bookingEndsAtIso,
            countdownLabel: cfg.countdownLabel,
            countdownOpenLabel: cfg.countdownOpenLabel,
            ctaPrimary: ctaPrimary,
            ctaSecondary: ctaSecondary,
            // With the form hidden by the admin, the primary CTA falls
            // back to WhatsApp — a hero button must never scroll to a
            // section that does not exist.
            onPrimary: cfg.showTicketForm
                ? () => _scrollTo(_formKey)
                : _openCampaignWhatsApp,
            onSecondary: () => _scrollTo(_detailsKey),
          ),
          // ── 02 · PLAN YOUR TRIP — the SECOND section of the page ────
          //
          // The owner's instruction, verbatim: "ticket performa should
          // be in second section". An ad-clicker's next act after the
          // hero is the request itself; the fares and the countdown are
          // reassurance, and reassurance reads fine BELOW the thing it
          // reassures about.
          if (cfg.showTicketForm)
            Container(
              key: _formKey,
              width: double.infinity,
              color: AppColors.ink50,
              padding: EdgeInsets.symmetric(
                  horizontal: narrow ? 12 : 48, vertical: AppSpace.xl),
              // Center, NOT a bare ConstrainedBox: the Container above is
              // width:infinity, which hands its child a TIGHT width, and
              // a tight constraint cannot be narrowed — so the form
              // ignored its 900 cap and ran the full width of the page
              // while every other section sat inside 980. That mismatch
              // is what made the page look misaligned.
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 980),
                  child: _serviceForm(),
                ),
              ),
            ),
          // ── 03 · The promotional fare, loud and premium ─────────────
          if (cfg.fareFrom.trim().isNotEmpty)
            Reveal(child: _FareShowcase(
              narrow: narrow,
              label: _or(cfg.fareLabel, 'Promotional fares'),
              from: cfg.fareFrom.trim(),
              to: cfg.fareTo.trim(),
              currency: cfg.fareCurrency.trim(),
              disclaimer: cfg.fareDisclaimer,
            )),
          // ── 03 · The countdown experience (state-driven) ────────────
          // ── The second countdown section is GONE ───────────────────
          //
          // It rendered a full dark band containing a live clock
          // counting to the same moment as the hero's clock, roughly
          // 230px below it: two instruments, same time, same page. It
          // also carried a duplicate primary CTA and its own
          // per-second timer.
          //
          // The hero clock stays and now takes the live-CTA the section
          // used to own, so when the window opens on 18 August the hero
          // pill gains its button in place rather than the page relying
          // on a band that no longer exists.
          // ── Booking window / campaign facts strip ───────────────────
          Reveal(child: _AnnouncementStrip(
            key: _detailsKey,
            narrow: narrow,
            badgeLine: badge,
            bookingWindowText: bookingWindow,
            fareNote: fareNote,
          )),
          // ── 05 · Get ready before booking opens (passport) ──────────
          if (cfg.showPassport)
            Reveal(child: _PassportSection(
              narrow: narrow,
              title: _or(cfg.passportTitle,
                  'Submit Your Passport in Advance'),
              note: cfg.passportNote,
              bullets: cfg.passportBullets,
              cta: _or(cfg.passportCta,
                  'Send Passport Details on WhatsApp'),
              onWhatsApp: _openPassportWhatsApp,
            )),
          // ── (d) B2B volume incentives ───────────────────────────────
          if (cfg.b2bTiers.isNotEmpty)
            Reveal(child: _B2bSection(
              narrow: narrow,
              tiers: cfg.b2bTiers,
              title: _or(cfg.b2bTitle, 'Group Booking Rewards'),
              intro: _or(
                  cfg.b2bIntro,
                  'Booking for your family or travel group? The more '
                  'seats you confirm on this campaign, the more your '
                  'group saves.'),
              footnote: _or(
                  cfg.b2bFootnote,
                  'Rewards are confirmed on your written quotation.'),
            )),
          // ── (e) Indicative fare panel ───────────────────────────────
          if (fareNote.isNotEmpty)
            _FarePanel(
              narrow: narrow,
              title: _or(cfg.fareTitle, 'What your fare means'),
            ),
          // ── (f) Advance-payment policy (verbatim, admin-only) ───────
          if (cfg.advancePaymentTerms.trim().isNotEmpty)
            Reveal(child: _AdvancePaymentSection(
                narrow: narrow,
                title: _or(cfg.advanceTitle, 'Advance payment policy'),
                terms: cfg.advancePaymentTerms)),
          // ── (g) How it works ────────────────────────────────────────
          Reveal(child: _HowItWorks(
              narrow: narrow,
              title: _or(cfg.howTitle, 'How it works'),
              steps: cfg.howSteps)),
          // ── Trust strip (legacy content, admin-editable) ────────────
          if (l('trust').isNotEmpty)
            Container(
              width: double.infinity,
              // Was AppColors.ink900 navy — a fifth ground colour in a
              // green campaign, and the only band that looked borrowed
              // from another site. White at .9 measures 11.4:1 on this
              // deep green, comfortably AA.
              color: _campaignGreenDeep,
              padding: EdgeInsets.symmetric(
                  horizontal: narrow ? 20 : 48, vertical: AppSpace.lg),
              child: Wrap(
                spacing: AppSpace.xl,
                runSpacing: AppSpace.sm,
                children: [
                  for (final t in l('trust'))
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.verified_outlined,
                          size: 16, color: _campaignGold),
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
              title: _or(cfg.faqTitle, 'Questions travelers ask us'),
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
          // ── 09 · Final CTA — one last push back to the form ─────────
          Container(
            width: double.infinity,
            color: _campaignGreenDeep,
            padding: EdgeInsets.symmetric(
                horizontal: narrow ? 20 : 48, vertical: AppSpace.xl),
            child: Center(
              child: Column(children: [
                // The closing band used to repeat the H1 verbatim —
                // the same sentence the visitor read at the top, as
                // the last thing before the footer. Someone who has
                // scrolled the whole page does not need the title
                // again; they need the number and the button.
                if (cfg.fareRangeText.isNotEmpty)
                  Text(cfg.fareRangeText,
                      textAlign: TextAlign.center,
                      style: AppType.h1(color: Colors.white).copyWith(
                          fontSize: narrow ? 26 : 34,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [
                            FontFeature.tabularFigures()
                          ])),
                Text(
                    cfg.fareRangeText.isEmpty
                        ? _heroTitle()
                        : 'Promotional fares — confirmed in writing '
                            'before you pay.',
                    textAlign: TextAlign.center,
                    style: AppType.h2(color: Colors.white)
                        .copyWith(fontSize: narrow ? 20 : 26)),
                const SizedBox(height: AppSpace.md),
                FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _campaignGold,
                      foregroundColor: _campaignGreenDeep,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 26, vertical: 20),
                      textStyle: AppType.button(),
                      shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppRadius.sm)),
                    ),
                    icon: const Icon(Icons.airplane_ticket_outlined,
                        size: 18),
                    label: Text(ctaPrimary),
                    onPressed: cfg.showTicketForm
                        ? () => _scrollTo(_formKey)
                        : _openCampaignWhatsApp),
              ]),
            ),
          ),
          // ── Micro-footer + terms ────────────────────────────────────
          Container(
            width: double.infinity,
            color: AppColors.ink950,
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(children: [
              // Split on the separator rather than letting a 60-char
              // line wrap wherever it likes — on a phone it broke
              // through the middle of the phone number, which is the
              // one string on this page a reader might need to copy.
              for (final part in _or(
                      cfg.footerContactLine,
                      'MavensFly Travel & Tours - Lahore, Pakistan - '
                      '+92 325 7359610')
                  .split(' - '))
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(part.trim(),
                      textAlign: TextAlign.center,
                      style: AppType.bodySmall().copyWith(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                ),
              for (final line in termsLines)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  // Was white38 at 10.5px — 3.59:1, below the WCAG AA
                  // floor, on the smallest type on the page. white60 at
                  // 12px measures 7.18:1 and is still visibly small
                  // print.
                  child: Text(line,
                      textAlign: TextAlign.center,
                      style: AppType.bodySmall()
                          .copyWith(color: Colors.white60, fontSize: 12)),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _CampaignClosed extends StatelessWidget {
  const _CampaignClosed({required this.title, required this.body});
  final String title;
  final String body;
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
              Text(title,
                  textAlign: TextAlign.center, style: AppType.h2()),
              const SizedBox(height: AppSpace.sm),
              Text(body,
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
class _CampaignHero extends StatefulWidget {
  const _CampaignHero({
    required this.narrow,
    required this.badge,
    this.airlineName = '',
    this.heroImageUrl = '',
    required this.title,
    required this.subtitle,
    required this.bookingWindowText,
    this.fareRange = '',
    this.fareLabel = '',
    this.countdownAtIso = '',
    this.bookingEndsAtIso = '',
    this.countdownLabel = '',
    this.countdownOpenLabel = '',
    required this.ctaPrimary,
    required this.ctaSecondary,
    required this.onPrimary,
    required this.onSecondary,
  });

  final bool narrow;
  final String badge;
  final String airlineName;
  final String heroImageUrl;
  final String title;
  final String subtitle;
  final String bookingWindowText;
  final String fareRange;
  final String fareLabel;
  final String countdownAtIso;
  final String bookingEndsAtIso;
  final String countdownLabel;
  final String countdownOpenLabel;
  final String ctaPrimary;
  final String ctaSecondary;
  final VoidCallback onPrimary;
  final VoidCallback onSecondary;

  @override
  State<_CampaignHero> createState() => _CampaignHeroState();
}

class _CampaignHeroState extends State<_CampaignHero>
    with TickerProviderStateMixin {
  late final AnimationController _entrance = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900));

  /// The aircraft's slow cruise. Deliberately a SEPARATE controller from
  /// the entrance, and deliberately driving only the small plane layer:
  /// the full-width sky canvas stays static, so a continuously moving
  /// hero costs one tiny repaint per frame instead of repainting the
  /// whole band. 22 seconds end to end reads as drift, not animation.
  late final AnimationController _cruise = AnimationController(
      vsync: this, duration: const Duration(seconds: 14));
  bool _motion = true;

  bool get narrow => widget.narrow;
  String get badge => widget.badge;
  String get title => widget.title;
  String get subtitle => widget.subtitle;
  String get bookingWindowText => widget.bookingWindowText;
  String get ctaPrimary => widget.ctaPrimary;
  String get ctaSecondary => widget.ctaSecondary;
  VoidCallback get onPrimary => widget.onPrimary;
  VoidCallback get onSecondary => widget.onSecondary;

  @override
  void initState() {
    super.initState();
    // One entrance pass, once, on load. Reduced-motion users get the
    // finished frame immediately.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // AppMotion.reduced, NOT a raw MediaQuery read: it also honours
      // the site-wide `ambient` switch, the single constant that turns
      // every looping animation on the site off at once. Reading
      // MediaQuery directly quietly opted this hero out of that switch
      // — the aircraft would have kept cruising with all motion
      // disabled. tool/build/check_motion.mjs exists to catch exactly
      // that, and it did.
      _motion = !AppMotion.reduced(context);
      if (!_motion) {
        // Settled frame, mid-arc: the composition still reads as a
        // route with an aircraft on it, it simply does not move.
        _entrance.value = 1;
        // Ambient motion is off in production, so this value is not a
        // resting state — it IS the composition everyone sees. .79 puts
        // the aircraft at roughly 0.73 of the arc: clear of the
        // headline, in the upper-right quadrant where the sky is
        // brightest and the layout is empty.
        _cruise.value = .79;
        setState(() {});
      } else {
        _entrance.forward();
        _cruise.repeat(reverse: true);
      }
    });
  }

  @override
  void dispose() {
    _entrance.dispose();
    _cruise.dispose();
    super.dispose();
  }

  /// Fade + 14px rise, staggered per element — the premium-airline
  /// reveal: content settles into place, nothing bounces.
  Widget _reveal(double from, Widget child) {
    // `drive` rather than CurvedAnimation.
    //
    // A CurvedAnimation registers a status listener on its parent and
    // must be disposed. This one was constructed inside build(), seven
    // times per build, and never disposed — so every hero rebuild
    // leaked seven listeners onto `_entrance`, which then had to notify
    // all of them. `drive` returns the identical curve as a plain
    // Animation that registers nothing.
    final curved = _entrance.drive(CurveTween(
        curve: Interval(from, (from + .55).clamp(0, 1),
            curve: Curves.easeOutCubic)));
    return AnimatedBuilder(
      animation: curved,
      builder: (context, c) {
        // Once settled, hand back the child unwrapped. Opacity and
        // Transform are not free — Opacity in particular can force a
        // saveLayer — and leaving them permanently wrapped around all
        // seven hero elements paid that cost forever for an entrance
        // that finished in under a second. (With AppMotion.ambient off
        // in production this is the ONLY path taken, so the hero paints
        // with no wrappers at all.)
        if (curved.value >= 1) return c!;
        return Opacity(
          opacity: curved.value,
          child: Transform.translate(
              offset: Offset(0, 14 * (1 - curved.value)), child: c),
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Static vector sky behind live text: its own layer, so scrolling
    // never re-rasterizes the paint (same pattern as the landing page).
    return RepaintBoundary(
      child: Container(
        width: double.infinity,
        // MavensFly navy falling into the campaign's deep SAUDIA-style
        // emerald — the two identities meet inside one gradient
        // instead of fighting over sections.
        // The airline's own visual world: a deep-emerald sky, sand-
        // gold accents, white type — the palette of SAUDIA's official
        // presentation, drawn as our own gradient (no copied assets).
        // Opaque base under the photograph, so the band is never
        // transparent for the frame before the asset decodes.
        color: const Color(0xFF041F17),
        child: Stack(children: [
          // ── The atmosphere ───────────────────────────────────────────
          //
          // This band used to be a three-stop linear gradient across two
          // degrees of hue — flat, with no light source, which is what
          // made an otherwise well-built hero read as a coloured
          // rectangle. A real photographic sky gives it depth that a
          // gradient cannot fake.
          //
          // 14 KB. It is a smooth cloud field, which is exactly the kind
          // of image WebP reduces to almost nothing, so this costs less
          // than one icon on a page that fights for first paint. Bundled
          // rather than fetched: no third-party request on the critical
          // path, and it cannot 404 in production.
          //
          // It carries NO aircraft, livery, logo or lettering — it is
          // weather. Nothing here could be mistaken for a carrier's own
          // creative.
          Positioned.fill(
            child: IgnorePointer(
              child: Image.asset(
                'assets/campaign/hero-sky.webp',
                fit: BoxFit.cover,
                alignment: Alignment.centerRight,
                // The band is ~620px tall at 2x; decoding at 1360 is
                // plenty and stops a 1600px source being held at full
                // size in the image cache.
                cacheHeight: 1360,
                filterQuality: FilterQuality.medium,
                // A missing asset must never take the hero down — the
                // opaque base above is a perfectly good ground.
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
          // ── The scrim ────────────────────────────────────────────────
          //
          // Text contrast cannot depend on what a photograph happens to
          // contain. The image's light pools on the RIGHT; the headline,
          // fare and CTAs all live on the LEFT, so the scrim is opaque
          // there and clears toward the light. That makes the type's
          // contrast ratio a property of this gradient rather than of
          // the picture — white on #041F17 is 17.4:1, and it holds even
          // if the artwork is ever swapped.
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      const Color(0xFF041F17).withValues(alpha: .97),
                      const Color(0xFF06281E)
                          .withValues(alpha: narrow ? .93 : .82),
                      const Color(0xFF0A3A2C)
                          .withValues(alpha: narrow ? .80 : .34),
                    ],
                    stops: const [0, .52, 1],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _entrance,
                  builder: (_, _) => CustomPaint(
                    // The route draws itself in once, with the
                    // entrance. After that this canvas never repaints.
                    painter: _HeroSkyPainter(
                        narrow: narrow,
                        routeProgress: Curves.easeOutCubic
                            .transform(_entrance.value.clamp(0, 1))),
                  ),
                ),
              ),
            ),
          ),
          // The aircraft, in its own repaint layer so its cruise cannot
          // drag the rest of the hero into a per-frame repaint.
          //
          // DESKTOP ONLY. At 390px the band is narrow enough that the
          // silhouette lands on top of the headline whatever the arc
          // does, and a plane behind the words is not atmosphere, it is
          // an artifact. Dropping it also takes a full-size CustomPaint
          // off the mobile first-paint path, which is exactly where the
          // frame budget is tightest.
          if (!narrow)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: Listenable.merge([_cruise, _entrance]),
                  builder: (_, _) => CustomPaint(
                    painter: _HeroPlanePainter(
                      cruise: Curves.easeInOut.transform(_cruise.value),
                      opacity: _entrance.value,
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Admin-set airline artwork/logo (content key heroImageUrl):
          // right-aligned on desktop, hidden on load failure, never on
          // the mobile critical path.
          if (!narrow && widget.heroImageUrl.trim().isNotEmpty)
            Positioned(
              right: 48,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: Center(
                  child: Opacity(
                    opacity: .92,
                    child: Image.network(widget.heroImageUrl.trim(),
                        height: 150,
                        errorBuilder: (_, _, _) =>
                            const SizedBox.shrink()),
                  ),
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.symmetric(
                horizontal: narrow ? 20 : 48,
                vertical: narrow ? 44 : 88),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: _HeroLayout(
                  narrow: narrow,
                  narrative: [
                    // ── Who is selling, then what is being sold ──────
                    //
                    // The largest brand element in this hero used to be
                    // "SAUDIA", set at 32px/w800 with 10 units of
                    // tracking — bigger and louder than anything
                    // identifying MavensFly, on a page MavensFly
                    // operates. That is the wrong hierarchy twice over:
                    // it reads as an airline's own site, and a
                    // third-party agency leading with a carrier's name
                    // at that scale edges towards implying an official
                    // relationship that does not exist.
                    //
                    // So the provider line comes first and the carrier
                    // is named as the SUBJECT of the campaign, in the
                    // eyebrow, where naming an airline is plain
                    // description. Nothing here reproduces a SAUDIA
                    // logo, wordmark treatment or livery.
                    _reveal(
                      0,
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                            width: 2,
                            height: 16,
                            color: _campaignGoldSoft),
                        const SizedBox(width: 10),
                        Text('MAVENSFLY TRAVEL & TOURS',
                            style: AppType.eyebrow(
                                    color: _campaignGoldSoft)
                                .copyWith(
                                    fontSize: 11,
                                    letterSpacing: 2.6,
                                    fontWeight: FontWeight.w700)),
                      ]),
                    ),
                    SizedBox(height: narrow ? 14 : 18),
                    if (badge.isNotEmpty)
                      // A rule-and-label lockup, not a pill.
                      //
                      // The bordered capsule read as a disabled form
                      // field, and at 390px a 52-character line wrapped
                      // to two rows inside a 999px radius, which puts
                      // curved ends on a two-line block. A label needs
                      // no container.
                      _reveal(
                        0,
                        Text(badge.toUpperCase(),
                            style: AppType.eyebrow(
                                    color: _campaignGoldSoft)
                                .copyWith(
                                    fontSize: narrow ? 10.5 : 12,
                                    height: 1.5,
                                    letterSpacing: 2.4)),
                      ),
                    SizedBox(height: narrow ? 16 : 22),
                    _reveal(
                      .1,
                      Semantics(
                        headingLevel: 1,
                        child: Text(title,
                            style: narrow
                                ? AppType.displayMobile(
                                    color: Colors.white)
                                : AppType.display(color: Colors.white)),
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.md),
                      _reveal(
                        .2,
                        ConstrainedBox(
                          constraints:
                              const BoxConstraints(maxWidth: 620),
                          child: Text(subtitle,
                              style: AppType.body(
                                      color: AppColors.textOnDarkMuted)
                                  .copyWith(
                                      fontSize: narrow ? 15 : 17,
                                      height: 1.6)),
                        ),
                      ),
                    ],
                  ],
                  offer: [
                    // ── The offer, above the fold ────────────────────
                    if (widget.fareRange.isNotEmpty) ...[
                      SizedBox(height: narrow ? 22 : 28),
                      _reveal(
                        .25,
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(widget.fareLabel.toUpperCase(),
                                style: AppType.eyebrow(
                                        color: _campaignGoldSoft)
                                    .copyWith(
                                        fontSize: 10.5,
                                        letterSpacing: 2.2)),
                            const SizedBox(height: 6),
                            Text(widget.fareRange,
                                style: AppType.h1(color: Colors.white)
                                    .copyWith(
                                        fontSize: narrow ? 30 : 44,
                                        height: 1.05,
                                        letterSpacing: narrow ? -.6 : -1,
                                        fontWeight: FontWeight.w800,
                                        // The showcase below uses
                                        // tabular figures; the two
                                        // renderings of one number
                                        // should not disagree about
                                        // digit widths.
                                        fontFeatures: const [
                                          FontFeature.tabularFigures()
                                        ])),
                          ],
                        ),
                      ),
                    ],
                    if (bookingWindowText.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.lg),
                      _reveal(
                        .3,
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
                                    size: 16, color: _campaignGoldSoft),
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
                      ),
                    ],
                    if (widget.countdownAtIso.trim().isNotEmpty ||
                        widget.bookingEndsAtIso.trim()
                            .isNotEmpty) ...[
                      const SizedBox(height: AppSpace.md),
                      _reveal(
                          .35,
                          _CountdownChip(
                              targetIso: widget.countdownAtIso,
                              endIso: widget.bookingEndsAtIso,
                              label: widget.countdownLabel,
                              openLabel: widget.countdownOpenLabel,
                              // On 18 August the clock is replaced by
                              // the OPEN state, and the button that
                              // used to live in the deleted countdown
                              // band now appears here instead — so the
                              // hero gains its call to action in place
                              // on launch day, with no deploy.
                              onLiveCta: widget.onPrimary,
                              liveCtaLabel: widget.ctaPrimary,
                              narrow: narrow)),
                    ],
                    SizedBox(height: narrow ? 20 : 34),
                    // ── Hero CTAs ────────────────────────────────────
                    //
                    // On a phone these are a COLUMN of full-width
                    // buttons, not a wrapped row. A Wrap sizes each
                    // button to its own label, so the two stacked at
                    // different widths — a gold bar ending at 65% above
                    // an outlined one ending at 60%, both hugging the
                    // left. That ragged edge is the thing that made the
                    // hero look unfinished on a real phone; on a wide
                    // screen, where they sit side by side, intrinsic
                    // widths are correct and the Wrap stays.
                    _reveal(
                      .45,
                      () {
                        final primary = FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: _campaignGold,
                              foregroundColor: _campaignGreenDeep,
                              padding: EdgeInsets.symmetric(
                                  horizontal: narrow ? 16 : 26,
                                  vertical: narrow ? 0 : 20),
                              textStyle: AppType.button(),
                              shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.sm)),
                            ),
                            icon: const Icon(
                                Icons.airplane_ticket_outlined, size: 18),
                            label: Text(ctaPrimary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                            onPressed: onPrimary);
                        final secondary = OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white54),
                            padding: EdgeInsets.symmetric(
                                horizontal: narrow ? 16 : 24,
                                vertical: narrow ? 0 : 18),
                            shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.sm)),
                          ),
                          onPressed: onSecondary,
                          child: Text(ctaSecondary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.button()
                                  .copyWith(color: Colors.white)),
                        );
                        // ── ALWAYS STACKED, ALWAYS EQUAL ──────────
                        //
                        // These used to be a Wrap on a wide screen,
                        // where they sat side by side across the full
                        // 980, and a Column of full-width bars on a
                        // phone. The offer card changed the question:
                        // on a laptop they are now inside a ~380px
                        // panel, and a Wrap in that space put them on
                        // two rows at their INTRINSIC widths — a gold
                        // bar ending at 65% above an outlined one
                        // ending at 60%.
                        //
                        // Which is precisely the ragged edge the phone
                        // branch was written to remove, arriving on
                        // desktop by another route. Same answer, so the
                        // same code: two equal full-width bars with
                        // flush edges, in a column that is a column all
                        // the way down.
                        return Column(children: [
                          SizedBox(
                              width: double.infinity,
                              height: 56,
                              child: primary),
                          const SizedBox(height: AppSpace.sm + 2),
                          SizedBox(
                              width: double.infinity,
                              height: 56,
                              child: secondary),
                        ]);
                      }(),
                    ),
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

/// Live countdown to the admin-configured booking moment
/// (campaign.countdownAtIso). Days / hours / minutes / seconds in
/// premium tiles; the instant the moment passes it flips itself to a
/// "BOOKING IS OPEN" chip — launch needs no deploy and no admin edit.
/// An unparseable date renders nothing (never a broken clock).
class _CountdownChip extends StatefulWidget {
  const _CountdownChip(
      {required this.targetIso,
      this.endIso = '',
      this.label = '',
      this.openLabel = '',
      this.onLiveCta,
      this.liveCtaLabel = '',
      required this.narrow});
  final String targetIso;
  final String endIso;
  final String label;
  final String openLabel;

  /// Section-scale tiles (the dedicated countdown band) vs the compact
  /// hero teaser.

  /// Shown beside the OPEN state — the "submit your requirement" CTA
  /// the brief wants the moment the window goes live.
  final VoidCallback? onLiveCta;
  final String liveCtaLabel;
  final bool narrow;

  @override
  State<_CountdownChip> createState() => _CountdownChipState();
}

class _CountdownChipState extends State<_CountdownChip> {
  Timer? _timer;

  /// The clock's tick, published instead of `setState`.
  ///
  /// This chip used to call `setState` once a second, forever. That
  /// rebuilds and repaints the hero band — the gradient, the aircraft
  /// canvas, the headline, the CTAs — and, because the page is one
  /// Column, everything below it too. A landing page that re-rasters
  /// itself every second on a mid-range Android is a page that scrolls
  /// badly and drains battery, and it was doing it to move four digits.
  ///
  /// A ValueNotifier moves the rebuild to the four `Text` widgets that
  /// actually change, each inside its own RepaintBoundary.
  final ValueNotifier<DateTime> _now = ValueNotifier(DateTime.now());

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void didUpdateWidget(covariant _CountdownChip old) {
    super.didUpdateWidget(old);
    // The admin can change the target while the page is open — the
    // state must follow the widget, not its first build.
    if (old.targetIso != widget.targetIso ||
        old.endIso != widget.endIso) {
      _arm();
    }
  }

  void _arm() {
    _timer?.cancel();
    _timer = null;
    final now = DateTime.now();
    final (phase, target) =
        campaignPhase(widget.targetIso, widget.endIso, now);
    // A per-second tick only where digits actually count down.
    if (phase == CampaignPhase.pre || phase == CampaignPhase.endingSoon) {
      _timer = Timer.periodic(
          const Duration(seconds: 1), (_) => _now.value = DateTime.now());
      return;
    }
    // LIVE renders a static pill with no digits in it, so a periodic
    // timer there rebuilt the page every second to produce byte-
    // identical output. One shot at the boundary instead: the page
    // still flips itself into the ending-soon clock with no deploy,
    // which is the property `_arm` exists to protect.
    if (phase == CampaignPhase.live && target != null) {
      final until = target.difference(now);
      if (until > Duration.zero && until < const Duration(days: 24)) {
        _timer = Timer(until + const Duration(seconds: 1), () {
          if (mounted) setState(_arm);
        });
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _now.dispose();
    super.dispose();
  }

  Widget _cell(String value, String unit) {
    // Wide enough for the longest label at its OWN tracking, and a
    // fixed height so every tile matches. The label used to inherit
    // eyebrow's 3.0 letter-spacing, which pushed "SECONDS" past the
    // tile's width; it wrapped to two lines and that one tile grew
    // taller than the other three. A clock with one tile out of line
    // is the first thing the eye lands on.
    return Container(
      height: 62,
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: _campaignGreen.withValues(alpha: .55),
        border: Border.all(
            color: _campaignGreenSoft.withValues(alpha: .35)),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Column(children: [
        // Only the digits repaint. The tile — its ground, border,
        // radius and the unit label under it — is identical from one
        // second to the next, so it is raster-cached and left alone.
        RepaintBoundary(
          child: Builder(builder: (context) {
            final digits = Text(value,
                key: ValueKey(value),
                style: AppType.h2().copyWith(
                  color: Colors.white,
                  fontSize: 22,
                  // Tabular figures: every digit occupies the same
                  // width, so the clock does not twitch sideways each
                  // second — on BOTH paths below.
                  fontFeatures: const [FontFeature.tabularFigures()],
                ));
            // A 350ms fade-and-slide firing on the SECONDS tile once a
            // second is continuous motion by any honest reading, and
            // this page has a visitor who asked their system for less
            // of it. Swap instantly for them.
            if (AppMotion.reduced(context)) return digits;
            // Otherwise the digits GLIDE — a premium campaign clock,
            // not a flickering counter.
            return AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                    position: Tween(
                            begin: const Offset(0, .35), end: Offset.zero)
                        .animate(anim),
                    child: child),
              ),
              child: digits,
            );
          }),
        ),
        const SizedBox(height: 2),
        Text(unit,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.visible,
            style: AppType.eyebrow(color: _campaignGreenSoft).copyWith(
                fontSize: 8,
                letterSpacing: 1.0)),
      ]),
    );
  }

  Widget _pill(String text, {Color color = _campaignGreen,
      IconData icon = Icons.flight_takeoff}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: Colors.white),
        const SizedBox(width: 8),
        Text(text,
            style: AppType.eyebrow(color: Colors.white)
                .copyWith(fontSize: 11, fontWeight: FontWeight.w800)),
      ]),
    );
  }

  Widget _tiles(DateTime to, String heading, {Color? headingColor}) {
    String two(int n) => n.toString().padLeft(2, '0');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(heading,
            style: AppType.eyebrow(
                    color: headingColor ?? _campaignGreenSoft)
                .copyWith(fontSize: 9.5,
                    letterSpacing: 2)),
        const SizedBox(height: 6),
        // A Row of Expanded cells, not a fixed-width Wrap.
        //
        // The Wrap sized each tile in absolute pixels, so at 390px it
        // left 70px of dead margin on the right, and below 360px the
        // fourth tile dropped to its own line — a clock with SECONDS
        // orphaned under the other three. Four equal shares of the
        // measure fit every phone and read as one instrument.
        ValueListenableBuilder<DateTime>(
          valueListenable: _now,
          builder: (context, now, _) {
            final left = to.difference(now);
            final cells = [
              ('${left.inDays < 0 ? 0 : left.inDays}', 'DAYS'),
              (two(left.inHours % 24), 'HOURS'),
              (two(left.inMinutes % 60), 'MINUTES'),
              (two(left.inSeconds % 60), 'SECONDS'),
            ];
            return Row(children: [
              for (final (i, c) in cells.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _cell(c.$1, c.$2)),
              ],
            ]);
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final (phase, target) =
        campaignPhase(widget.targetIso, widget.endIso, DateTime.now());
    switch (phase) {
      case CampaignPhase.none:
        return const SizedBox.shrink();
      case CampaignPhase.pre:
        return _tiles(target!,
            _or(widget.label, 'BOOKING OPENS IN'));
      case CampaignPhase.live:
        return Wrap(
            spacing: AppSpace.md,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _pill(_or(widget.openLabel, 'BOOKING IS OPEN')),
              if (widget.onLiveCta != null)
                GoldButton(
                    label: _or(widget.liveCtaLabel,
                        'Submit Your Requirement'),
                    icon: Icons.airplane_ticket_outlined,
                    onPressed: widget.onLiveCta!),
            ]);
      case CampaignPhase.endingSoon:
        // The urgency state the brief demands: same clock, hotter
        // emphasis, counting down to CLOSE.
        return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _tiles(target!, 'CAMPAIGN ENDING SOON',
                  headingColor: _campaignGoldSoft),
              if (widget.onLiveCta != null) ...[
                const SizedBox(height: AppSpace.sm + 4),
                GoldButton(
                    label: _or(widget.liveCtaLabel,
                        'Submit Your Requirement'),
                    icon: Icons.airplane_ticket_outlined,
                    onPressed: widget.onLiveCta!),
              ],
            ]);
      case CampaignPhase.closed:
        return _pill('CAMPAIGN CLOSED',
            color: const Color(0xFF5B6B63),
            icon: Icons.flight_land);
    }
  }
}

/// One half of the sticky mobile action bar.
///
/// Extracted because the two halves must stay identical in everything
/// except colour and words — equal height, equal radius, equal type.
/// Two inline copies drift, and a thumb bar whose halves are a pixel
/// apart is exactly the "disbalance" this bar was rebuilt to fix.
class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.label,
    required this.semantics,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.weight,
    required this.onPressed,
  });

  final String label;
  final String semantics;
  final IconData icon;
  final Color background;
  final Color foreground;
  final FontWeight weight;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semantics,
      child: SizedBox(
        height: 50,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: background,
            foregroundColor: foreground,
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: onPressed,
          icon: Icon(icon, size: 19),
          label: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14.5, fontWeight: weight)),
        ),
      ),
    );
  }
}

/// Section 02 — the promotional fare, loud and premium: the campaign's
/// one number the visitor came for. Structured admin fields (fareFrom /
/// fareTo / fareCurrency), hidden entirely until the admin sets them.
class _FareShowcase extends StatelessWidget {
  const _FareShowcase({
    required this.narrow,
    required this.label,
    required this.from,
    required this.to,
    required this.currency,
    required this.disclaimer,
  });
  final bool narrow;
  final String label;
  final String from;
  final String to;
  final String currency;
  final String disclaimer;

  @override
  Widget build(BuildContext context) {
    final cur = currency.isEmpty ? 'PKR' : currency;
    Widget fare(String prefix, String amount) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(prefix,
                style: AppType.eyebrow(color: _campaignGreenSoft)
                    .copyWith(fontSize: 11, letterSpacing: 2.5)),
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: '$cur ',
                    style: AppType.h2(color: Colors.white)
                        .copyWith(fontSize: narrow ? 18 : 24)),
                TextSpan(
                    text: amount,
                    style: AppType.price(color: Colors.white).copyWith(
                        fontSize: narrow ? 40 : 58,
                        fontWeight: FontWeight.w800)),
              ]),
            ),
          ],
        );
    return Container(
      width: double.infinity,
      color: _campaignGreenDeep,
      padding: EdgeInsets.symmetric(
          horizontal: narrow ? 20 : 48,
          vertical: narrow ? AppSpace.xl : AppSpace.xl + 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                    width: 3, height: 22, color: _campaignGold),
                const SizedBox(width: 10),
                Text(label.toUpperCase(),
                    style: AppType.eyebrow(color: _campaignGoldSoft)
                        .copyWith(fontSize: 12, letterSpacing: 3)),
              ]),
              SizedBox(height: narrow ? 18 : 26),
              // ── A RANGE, NOT TWO NUMBERS THAT HAPPEN TO BE ADJACENT ──
              //
              // FROM and TO sat in a Wrap, which sizes each to its own
              // content and leaves whatever is over — on a laptop the
              // pair ended a little past halfway and the right of the
              // band was empty, so the loudest figures on the page were
              // huddled in one corner of a full-width dark section.
              //
              // Given equal thirds they read as the two ends of one
              // range, which is what they are, and the band is used.
              // Still a Wrap underneath on a phone, where two 40px
              // figures cannot share a row.
              if (narrow || to.isEmpty)
                Wrap(
                  spacing: 32,
                  runSpacing: AppSpace.md,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    fare('FROM', from),
                    if (to.isNotEmpty) fare('TO', to),
                  ],
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: fare('FROM', from)),
                    // The gap between the ends of a range, drawn. It
                    // reads as "to" without spending a third figure's
                    // worth of attention saying so.
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Container(
                          width: 46,
                          height: 1,
                          color: _campaignGoldSoft.withValues(alpha: .5)),
                    ),
                    const SizedBox(width: 28),
                    Expanded(child: fare('TO', to)),
                  ],
                ),
              if (disclaimer.isNotEmpty) ...[
                SizedBox(height: narrow ? 14 : 20),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Text(disclaimer,
                      style: AppType.bodySmall(
                              color: _campaignGreenSoft)
                          .copyWith(fontSize: 11.5, height: 1.5)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Section 03 — the dedicated countdown experience: heading, one
/// supporting line, and the state-driven clock at section scale.
// _CountdownSection was deleted: it was a second live clock counting to
// the same moment as the hero's, in its own dark band, with a duplicate
// primary CTA and its own per-second timer. See the call site above.

/// Vector night-flight sky: a dashed great-circle arc with waypoint
/// dots and a stylized airliner silhouette, all at whisper alpha so the
/// headline stays the loudest thing on the band. Pure static paint —
/// painted once behind a RepaintBoundary, never animated.
class _HeroSkyPainter extends CustomPainter {
  const _HeroSkyPainter({this.routeProgress = 1, this.narrow = false});

  /// On a phone the arc crosses the headline and the body copy, because
  /// there is no width for it to be anywhere else. It stays — it is the
  /// aviation texture the band would otherwise lack — but quietly, at
  /// an alpha that reads as paper texture rather than as a line drawn
  /// through a sentence.
  final bool narrow;

  /// 0 → 1: how much of the route has been drawn. Runs once with the
  /// hero's entrance; at 1 this canvas is finished and static.
  final double routeProgress;

  /// The great-circle the route line and the aircraft SHARE, so the
  /// plane always flies its own drawn path rather than crossing it.
  static Path routePath(double w, double h) => Path()
    ..moveTo(-w * .05, h * .92)
    ..quadraticBezierTo(w * .45, h * .05, w * 1.02, h * .38);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;

    // Dashed flight arc from lower-left to upper-right, revealed.
    final arc = routePath(w, h);
    final dashPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = Colors.white.withValues(alpha: narrow ? .13 : .26);
    for (final metric in arc.computeMetrics()) {
      final drawn = metric.length * routeProgress.clamp(0.0, 1.0);
      const dash = 10.0, gap = 9.0;
      var d = 0.0;
      while (d < drawn) {
        canvas.drawPath(
            metric.extractPath(d, (d + dash).clamp(0, drawn)), dashPaint);
        d += dash + gap;
      }
      // Waypoint dots, each appearing as the line reaches it.
      final dot = Paint()
        ..color =
            _campaignGoldSoft.withValues(alpha: narrow ? .45 : .9);
      for (final f in const [0.16, 0.52, 0.88]) {
        if (routeProgress < f) continue;
        final t = metric.getTangentForOffset(metric.length * f);
        if (t != null) canvas.drawCircle(t.position, 3, dot);
      }
    }

  }

  @override
  bool shouldRepaint(_HeroSkyPainter old) =>
      old.routeProgress != routeProgress || old.narrow != narrow;
}

/// The aircraft alone, on its own repaint layer.
///
/// Split out from [_HeroSkyPainter] deliberately: a continuously moving
/// element inside the full-width sky canvas would repaint the entire
/// hero band every frame. Here the moving part is its own tiny layer,
/// so the cruise costs almost nothing and the sky is painted once.
class _HeroPlanePainter extends CustomPainter {
  const _HeroPlanePainter({required this.cruise, required this.opacity});

  /// 0 → 1 → 0, ~22s: position along the shared route.
  final double cruise;

  /// Fades in with the hero entrance so nothing pops.
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (opacity <= 0.01) return;

    // Fly the same arc the route line draws, between 24% and 86% of
    // it, so the aircraft never clips the band's edges.
    //
    // It used to fly 72%-98%, which is off the right edge and into the
    // slot the CMS hero artwork occupies — the comment above described
    // the intended range and the code did something else. On a phone
    // the tail end of that arc put the silhouette directly behind the
    // headline.
    final metrics =
        _HeroSkyPainter.routePath(w, h).computeMetrics().toList();
    if (metrics.isEmpty) return;
    final m = metrics.first;
    final t = m.getTangentForOffset(
        m.length * (0.24 + 0.62 * cruise.clamp(0.0, 1.0)));
    if (t == null) return;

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
      ..translate(t.position.dx, t.position.dy)
      // The silhouette is drawn nose-up, so turn it to face along the
      // path's own direction of travel rather than a fixed angle.
      //
      // `t.angle * -1` MIRRORED that direction: the aircraft banked
      // against its own flight path, nose out of the arc, which is the
      // single detail that made a hand-drawn silhouette read as
      // clip-art rather than as a plane on a route.
      ..rotate(t.angle + math.pi / 2)
      ..scale((w / 900).clamp(.8, 1.6))
      ..drawPath(
          plane,
          Paint()
            // Dark against the light, not light against the dark.
            //
            // A white shape at 17% over a bright golden sky is a smudge;
            // a real aircraft between a camera and the sun is a
            // SILHOUETTE. Painting it dark is both more honest to the
            // photograph and far more legible — it now reads as a plane
            // rather than as a watermark.
            ..color = const Color(0xFF04241B)
                .withValues(alpha: .40 * opacity))
      ..restore();
  }

  @override
  bool shouldRepaint(_HeroPlanePainter old) =>
      old.cruise != cruise || old.opacity != opacity;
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
    // Every cell is CONDITIONAL. This strip used to carry two hardcoded
    // fallbacks, and the booking-window one — "To be announced — submit
    // your request early" — was on the live page while the campaign's
    // own ISO fields held 18 and 31 August. A landing page that invents
    // copy is worse than one with an empty slot: the invented line was
    // not merely unhelpful, it contradicted the hero directly above it.
    //
    // So the rule is now uniform: a cell whose content the campaign did
    // not supply does not appear, and the row simply gets shorter.
    final cells = <(IconData, String, String)>[
      if (badgeLine.trim().isNotEmpty)
        (Icons.campaign_outlined, 'CAMPAIGN', badgeLine.trim()),
      if (bookingWindowText.trim().isNotEmpty)
        (Icons.schedule, 'BOOKING WINDOW', bookingWindowText.trim()),
      if (fareNote.trim().isNotEmpty)
        (Icons.airplane_ticket_outlined, 'INDICATIVE FARES', fareNote.trim()),
    ];
    if (cells.isEmpty) return const SizedBox.shrink();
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
                    foregroundDecoration: BoxDecoration(
                      border: const Border(
                          top: BorderSide(
                              color: _campaignGreen, width: 3)),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Icon(c.$1,
                              size: 16, color: _campaignGreen),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(c.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.eyebrow(
                                        color: _campaignGreen)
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
    required this.title,
    required this.note,
    this.bullets = const [],
    required this.cta,
    required this.onWhatsApp,
  });

  final bool narrow;
  final String title;
  final String note;
  final List<String> bullets;
  final String cta;
  final VoidCallback onWhatsApp;

  @override
  Widget build(BuildContext context) {
    return _CampaignSection(
      narrow: narrow,
      title: title,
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
            for (final line in bullets.isNotEmpty
                ? bullets
                : const [
                    'Documents are collected privately on WhatsApp or '
                        'at our Lahore office — never through public '
                        'form fields on this page.',
                    'Quote your request number so your documents '
                        'attach to the right booking file.',
                    'Your details stay with our ticketing desk and '
                        'are used only to prepare this booking.',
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
                  backgroundColor: _campaignWhatsApp,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 22, vertical: 16)),
              onPressed: onWhatsApp,
              icon: const Icon(Icons.chat, size: 18),
              label: Text(cta),
            ),
          ],
        ),
      ),
    );
  }
}

// ── (d) B2B volume incentives ─────────────────────────────────────────

class _B2bSection extends StatelessWidget {
  const _B2bSection({
    required this.narrow,
    required this.tiers,
    required this.title,
    required this.intro,
    required this.footnote,
  });

  final bool narrow;
  final List<CampaignTier> tiers;
  final String title;
  final String intro;
  final String footnote;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: _campaignGreenDeep,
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
                child: Text(title,
                    style: AppType.h2(color: Colors.white)
                        .copyWith(fontSize: narrow ? 22 : 28)),
              ),
              const SizedBox(height: AppSpace.sm),
              Text(intro,
                  style: AppType.bodySmall(
                      color: AppColors.textOnDarkMuted)),
              const SizedBox(height: AppSpace.lg),
              Wrap(
                spacing: AppSpace.md,
                runSpacing: AppSpace.md,
                children: [
                  for (final t in tiers)
                    _TierCard(narrow: narrow, tier: t),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              Text(footnote,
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

/// One volume-incentive tier card: the ticket count COUNTS UP as the
/// card appears (a one-shot 700ms tween — no continuous animation), a
/// green-tinted panel with a soft hover lift on pointer devices.
/// Reduced-motion users get the final number immediately.
class _TierCard extends StatefulWidget {
  const _TierCard({required this.narrow, required this.tier});
  final bool narrow;
  final CampaignTier tier;

  @override
  State<_TierCard> createState() => _TierCardState();
}

class _TierCardState extends State<_TierCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    // AppMotion.reduced, not a raw MediaQuery read — it also honours
    // the project's own motion switch, which is the distinction the
    // hero's comment already documents and this card had missed.
    final reduced = AppMotion.reduced(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        width: widget.narrow ? double.infinity : 296,
        padding: const EdgeInsets.all(AppSpace.lg),
        transform: Matrix4.translationValues(0, _hover ? -4 : 0, 0),
        decoration: BoxDecoration(
          color: _hover
              ? _campaignGreen.withValues(alpha: .30)
              : Colors.white.withValues(alpha: .05),
          border: Border.all(
              color: _hover
                  ? _campaignGreenSoft.withValues(alpha: .6)
                  : AppColors.lineOnDark),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              TweenAnimationBuilder<double>(
                tween: Tween(
                    begin: reduced ? widget.tier.tickets.toDouble() : 0,
                    end: widget.tier.tickets.toDouble()),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => Text('${v.round()}',
                    style: AppType.price(color: Colors.white)
                        .copyWith(fontSize: 40)),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Text('TICKETS',
                    style: AppType.eyebrow(color: _campaignGoldSoft)
                        .copyWith(fontSize: 10)),
              ),
            ]),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(
                padding: EdgeInsets.only(top: 3),
                child: Icon(Icons.card_giftcard_outlined,
                    size: 16, color: _campaignGold),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(widget.tier.benefit,
                    style: AppType.body(color: Colors.white)
                        .copyWith(fontSize: 15, height: 1.4)),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

// ── (e) Indicative fare panel ─────────────────────────────────────────

class _FarePanel extends StatelessWidget {
  const _FarePanel({required this.narrow, required this.title});

  final bool narrow;
  final String title;

  @override
  Widget build(BuildContext context) {
    return _CampaignSection(
      narrow: narrow,
      title: title,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(narrow ? AppSpace.md + 4 : AppSpace.lg),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.line),
          boxShadow: AppShadows.rest,
        ),
        // The price is NOT restated here.
        //
        // This section used to open by printing the fare a third time
        // (hero showcase, facts strip, and again here) with an
        // INDICATIVE pill beside it, and then repeat the disclaimer
        // that the showcase had already carried. Three statements of
        // one number is not emphasis, it is noise — and each one is
        // another place the figure can drift.
        //
        // What survives is the one genuinely new idea in the section,
        // and the legally load-bearing one: the difference between an
        // indicative range and the fare we confirm in writing.
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
      {required this.narrow, required this.title, required this.terms});

  final bool narrow;
  final String title;
  final String terms;

  @override
  Widget build(BuildContext context) {
    return _CampaignSection(
      narrow: narrow,
      title: title,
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
  const _HowItWorks(
      {required this.narrow, required this.title, this.steps = const []});
  final bool narrow;
  final String title;

  /// Admin entries, 'Title || Description' — empty list keeps the
  /// built-in four steps.
  final List<String> steps;

  List<(String, String)> get _effectiveSteps => steps.isEmpty
      ? _defaultSteps
      : [
          for (final raw in steps)
            () {
              final parts = raw.split('||');
              return (
                parts.first.trim(),
                parts.length > 1 ? parts.sublist(1).join('||').trim() : ''
              );
            }(),
        ];

  static const _defaultSteps = <(String, String)>[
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
      title: title,
      child: Flex(
        direction: narrow ? Axis.vertical : Axis.horizontal,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, step) in _effectiveSteps.indexed) ...[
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

/// What a campaign shows when its service has no form built yet.
///
/// The alternative — falling back to the flight itinerary form — is the
/// defect this whole slice exists to remove: an Umrah visitor asked for
/// a cabin class either abandons or sends an unquotable request, and
/// both outcomes cost the click. A short, honest panel with the one
/// channel this business actually quotes on keeps the lead.
class _NoFormYet extends StatelessWidget {
  const _NoFormYet({required this.onWhatsApp});

  final VoidCallback onWhatsApp;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.ink100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Tell us what you need', style: AppType.h3()),
          const SizedBox(height: AppSpace.sm),
          Text(
            'Send us your requirement on WhatsApp and our team replies '
            'with the price — usually within the hour on a working day. '
            'No payment before written confirmation.',
            style: AppType.body(),
          ),
          const SizedBox(height: AppSpace.md),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton.icon(
              onPressed: onWhatsApp,
              style: FilledButton.styleFrom(
                backgroundColor: _campaignWhatsApp,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.chat_bubble_outline, size: 18),
              label: const Text('Message us on WhatsApp'),
            ),
          ),
        ],
      ),
    );
  }
}
