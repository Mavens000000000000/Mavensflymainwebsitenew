/// Marketing Pages — the campaign CMS console.
///
/// Every promotional landing page is a `marketingPages/{slug}` document
/// the marketing team manages here without a developer: content, price
/// framing, dates, SEO, CTAs. The public renderer
/// (features/marketing/campaign_screen.dart) draws only what is
/// PUBLISHED and inside the campaign window; everything else here is
/// invisible to visitors and fully recoverable.
///
/// Draft-safety: edits land on `draft`; Publish is the single act that
/// copies draft over `published`. Pausing, expiring or archiving never
/// touches the content.
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import '../../data/models/cms_models.dart' show Department;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/models/marketing_page.dart';
import '../../data/models/permissions.dart';
import '../marketing/campaign_form_spec.dart';
import 'admin_providers.dart';
import 'campaign_form_panel.dart';
import 'campaign_routing_panel.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

/// Routing lives in its own staff-only collection (it must never ride
/// on the publicly readable campaign document), so the console reads it
/// as a second stream and joins by slug.
final campaignRoutingProvider =
    StreamProvider<Map<String, CampaignRouting>>((ref) {
  if (!FirebaseBootstrap.initialized) {
    return Stream.value(const {});
  }
  return FirebaseFirestore.instance
      .collection('campaignRouting')
      .snapshots()
      .map((s) => {
            for (final d in s.docs) d.id: CampaignRouting.fromMap(d.data()),
          });
});

final marketingPagesProvider =
    StreamProvider<List<MarketingPage>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('marketingPages')
      .snapshots()
      .map((s) => [
            // `_index` is the prerenderer's public slugs pointer, not a
            // campaign — it must never render as a portfolio row.
            for (final d in s.docs)
              if (d.id != '_index') MarketingPage.fromMap(d.id, d.data()),
          ]..sort((a, b) => (b.updatedAt ?? DateTime(2000))
              .compareTo(a.updatedAt ?? DateTime(2000))));
});

class AdminMarketingSection extends ConsumerStatefulWidget {
  const AdminMarketingSection({super.key});
  @override
  ConsumerState<AdminMarketingSection> createState() =>
      _AdminMarketingSectionState();
}

/// Routing joined in from the staff-only collection, by slug.
Map<String, CampaignRouting> _routingBySlug = const {};

/// Whether [campaignRoutingProvider] has emitted at least once. Until
/// it has, [_routingBySlug] is empty because nothing has arrived yet —
/// not because no campaign is routed. Badges must say "loading", never
/// "no routing", and the editor must not write routing it never loaded.
bool _routingStreamLoaded = false;

class _AdminMarketingSectionState
    extends ConsumerState<AdminMarketingSection> {
  String _filter = 'all';

  /// Whether this operator may CHANGE a campaign, as opposed to watch
  /// one. The section itself is gated on `marketing.view`, and every
  /// button on it wrote — so a read-only marketing hire saw Publish,
  /// Duplicate and Archive and got a permission error from each. A
  /// button that cannot work is worse than no button.
  bool _canManage = false;
  bool _isOwner = false;

  /// Whether the routing stream is readable at all. `campaignRouting`
  /// needs `marketing.manage` or `procurement.view`; without either the
  /// stream errors and every campaign rendered "NO ROUTING" — a
  /// statement about the campaign, made from a fact about the viewer.
  bool _routingReadable = true;

  @override
  Widget build(BuildContext context) {
    // Loading must not wear the empty state's clothes: while the CMS
    // stream connects, this screen used to show "No campaigns yet"
    // with a seed button — on the screen that controls LIVE ad pages.
    final pagesAsync = ref.watch(marketingPagesProvider);
    if (!pagesAsync.hasValue) {
      return AsyncSection<List<MarketingPage>>(
          value: pagesAsync,
          what: 'the campaign list',
          onRetry: () => ref.invalidate(marketingPagesProvider),
          builder: (_) => const SizedBox.shrink());
    }
    final pages = pagesAsync.value!;
    _canManage = staffCan(ref.watch(staffSelfProvider).value,
        'marketing.manage');
    _isOwner = ref.watch(staffSelfProvider).value?.department ==
        Department.superAdmin;
    final routingAsync = ref.watch(campaignRoutingProvider);
    _routingReadable = !routingAsync.hasError;
    _routingStreamLoaded = routingAsync.hasValue;
    _routingBySlug = routingAsync.value ?? const {};
    final visible = [
      for (final p in pages)
        if (_filter == 'all' ||
            (_filter == 'live' && p.liveNow) ||
            p.status == _filter)
          p
    ];
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: TablePageColumn(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionToolbar(
          title: 'Marketing Pages',
          subtitle: 'Campaign landing pages, managed without a deploy. '
              'Ads land on /promo/<slug>; leads carry the campaign and '
              'UTM into CRM.',
          count: pages.length,
          actions: [
            if (_canManage)
              FilledButton.icon(
                icon: const Icon(Icons.add, size: 17),
                label: const Text('New campaign'),
                onPressed: () => _edit(context, null),
              )
            else
              Text('View only — campaign changes need the '
                  '"marketing.manage" permission.',
                  style: AppType.bodySmall(
                      color: cc.textSecondary)),
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        // Status filter as the spec's segmented pill group (B2), with
        // live counts — the same grammar as the Quotations list.
        SegmentedFilter(
          options: [
            for (final (value, label) in const [
              ('all', 'All'),
              ('live', 'Live'),
              ('draft', 'Draft'),
              ('published', 'Published'),
              ('paused', 'Paused'),
              ('archived', 'Archived'),
            ])
              SegmentedOption(label,
                  count: value == 'all'
                      ? pages.length
                      : value == 'live'
                          ? pages.where((p) => p.liveNow).length
                          : pages.where((p) => p.status == value).length),
          ],
          selectedIndex: const [
            'all', 'live', 'draft', 'published', 'paused', 'archived'
          ].indexOf(_filter),
          onChanged: (i) => setState(() => _filter = const [
                'all', 'live', 'draft', 'published', 'paused', 'archived'
              ][i]),
        ),
        const SizedBox(height: AppSpace.md),
        Expanded(
          child: visible.isEmpty
              // Two different empties (spec §3): no campaigns exist at
              // all (offer the seed), or campaigns exist and the status
              // filter is hiding them (no create action — it would
              // invite a duplicate of a campaign that already exists).
              ? (pages.isEmpty
                  ? EmptyState.noneExist(
                      icon: Icons.campaign_outlined,
                      title: 'No campaigns yet',
                      message: 'The Saudi Promo Tickets page runs on its '
                          'built-in defaults until you create its campaign '
                          'here and take over the content.',
                      action: _canManage
                          ? FilledButton.icon(
                              icon: const Icon(Icons.add, size: 17),
                              label:
                                  const Text('Create Saudi Promo campaign'),
                              onPressed: () => _createSaudiSeed(context),
                            )
                          : null,
                    )
                  : EmptyState.noMatch(
                      title: 'No campaigns in this view',
                      message: 'Campaigns exist, but none match the '
                          '"$_filter" filter. Pick another filter above.',
                    ))
              : ListView.separated(
                  itemCount: visible.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpace.sm),
                  itemBuilder: (context, i) => _pageCard(visible[i]),
                ),
        ),
      ]),
    );
  }

  /// Whether this campaign can actually reach a supplier. A live promo
  /// routed to nobody looks identical to a healthy one on every other
  /// column, so it gets its own badge rather than a line of small text.
  Widget _routingPill(MarketingPage p) {
    if (!_routingReadable) {
      return Tooltip(
        message: 'Vendor routing needs the "marketing.manage" or '
            '"procurement.view" permission. This is about your access, '
            'not about the campaign.',
        child: Text('routing hidden',
            style: AppType.bodySmall(color: cc.textTertiary)
                .copyWith(fontSize: 10)),
      );
    }
    if (!_routingStreamLoaded) {
      return Tooltip(
        message: 'Loading vendor routing…',
        child: StatusChip.custom('Routing…',
            foreground: cc.textTertiary,
            background: cc.textTertiary.withValues(alpha: .10)),
      );
    }
    final r = _routingBySlug[p.slug];
    final ok = r != null && r.isConfigured;
    return ok
        ? const StatusChip.confirmed('Routed')
        : const StatusChip.cancelled('No routing');
  }

  /// WHICH FORM THE PUBLIC PAGE WILL ACTUALLY DRAW — and a warning when
  /// that is not the form the campaign's service implies.
  ///
  /// The service key lives twice on purpose: authoritatively in the
  /// staff-only `campaignRouting/{slug}` (which the fan-out reads and
  /// the public page may never read), and mirrored onto the page
  /// document so the landing page can pick its form. The editor writes
  /// both in one batch, so they cannot drift going forward — but every
  /// campaign saved BEFORE the mirror existed has no key on its page
  /// document at all, and those pages keep drawing the flight form
  /// until someone opens and re-saves them. Silently. This says so.
  Widget? _formPill(MarketingPage p) {
    if (!_routingReadable || !_routingStreamLoaded) return null;
    final r = _routingBySlug[p.slug];
    if (r == null) return null;
    final mirrored = p.serviceKey.trim();
    final effective = mirrored.isEmpty ? 'flight' : mirrored;
    final stale = mirrored != r.serviceKey;
    final spec = marketingFormFor(effective);
    final name = effective == 'flight'
        ? 'air ticket'
        : (spec?.serviceLabel.toLowerCase() ?? 'no form');
    final color = stale
        ? cc.error
        : (spec == null && effective != 'flight'
            ? cc.gold700
            : cc.textSecondary);
    final label = stale
        ? 'SHOWS $name FORM — RE-SAVE'
        : (spec == null && effective != 'flight'
            ? 'NO FORM — WHATSAPP ONLY'
            : '${name.toUpperCase()} FORM');
    return Tooltip(
      message: stale
          ? 'This page still shows the $name form, but the campaign is '
              'set up as "${r.serviceKey}". Open it and press Save — '
              'nothing else needs changing.'
          : 'The form a visitor to /promo/${p.slug} is asked to fill in.',
      child: StatusChip.custom(label,
          foreground: color, background: color.withValues(alpha: .10)),
    );
  }

  String _routingSummary(MarketingPage p) {
    if (!_routingReadable) return '';
    if (!_routingStreamLoaded) return ' · loading routing…';
    final r = _routingBySlug[p.slug];
    if (r == null) return ' · routing not set up';
    final bits = <String>[
      r.mode.label.toLowerCase(),
      if (r.mode.usesExplicitVendors) '${r.vendorIds.length} vendor(s)',
      if (r.sheetId.isNotEmpty) 'campaign sheet',
    ];
    return ' · ${bits.join(', ')}';
  }

  Widget _statusPill(MarketingPage p) {
    if (p.liveNow) return const StatusChip.confirmed('Live');
    return switch (p.status) {
      'draft' => const StatusChip.draft('Draft'),
      'published' => const StatusChip.followUp('Scheduled / window'),
      'paused' => const StatusChip.cancelled('Paused'),
      'archived' => const StatusChip.draft('Archived'),
      _ => StatusChip.draft(p.status),
    };
  }

  Widget _pageCard(MarketingPage p) {
    final conv = (p.conversionRate * 100).toStringAsFixed(1);
    final formPill = _formPill(p);
    // Card hierarchy (layout restructure §2.13): title + live pill
    // on the top row; slug/UTM meta second; routing/form pills on
    // their own line so they stop competing with the title;
    // actions trailing (unchanged).
    return AdminPanel(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md, vertical: 6),
        title: Row(children: [
          Flexible(
              child: Text(p.internalName.isEmpty ? p.slug : p.internalName,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.h3().copyWith(fontSize: 15))),
          const SizedBox(width: 8),
          _statusPill(p),
        ]),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  '/promo/${p.slug} · ${p.views} views · ${p.waClicks} '
                  'WhatsApp · ${p.leads} leads · $conv% conv'
                  '${p.startAt != null ? ' · from ${p.startAt!.toLocal().toString().substring(0, 10)}' : ''}'
                  '${p.endAt != null ? ' · until ${p.endAt!.toLocal().toString().substring(0, 10)}' : ''}'
                  '${_routingSummary(p)}',
                  style: AppType.bodySmall().copyWith(fontSize: 11.5)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _routingPill(p),
                  ?formPill,
                ],
              ),
            ],
          ),
        ),
        trailing: Wrap(spacing: 0, children: [
          IconButton(
            tooltip: 'Preview / open live page',
            icon: const Icon(Icons.open_in_new, size: 18),
            onPressed: () => openExternalWithFeedback(
                'https://mavensflytravel.com/promo/${p.slug}'),
          ),
          // Preview is the only action a read-only viewer keeps: it
          // opens the public page, which they could visit anyway.
          if (_canManage)
            IconButton(
              tooltip: 'Edit content & settings',
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: () => _edit(context, p),
            ),
          if (_canManage && p.status != 'published')
            IconButton(
              tooltip: 'Publish (copies draft to the live page)',
              icon: Icon(Icons.publish_outlined,
                  size: 18, color: cc.success),
              // Publishing puts a fare on a PAID-ADS landing page —
              // one unconfirmed click was too little ceremony for the
              // highest-stakes action on this screen. The confirm
              // names what goes live so a wrong fare is caught here.
              onPressed: () async {
                final go = await confirmDialog(
                  context,
                  title: 'Publish /promo/${p.slug}?',
                  message: 'The draft goes live for everyone the '
                      'moment you confirm. Campaign: '
                      '${p.internalName.isEmpty ? p.slug : p.internalName}'
                      '${p.startAt != null ? ' · from ${p.startAt!.toLocal().toString().substring(0, 10)}' : ''}'
                      '${p.endAt != null ? ' · until ${p.endAt!.toLocal().toString().substring(0, 10)}' : ''}.',
                  confirmLabel: 'Publish',
                  destructive: false,
                );
                if (go) await _setStatus(p, 'published', publish: true);
              },
            ),
          if (_canManage && p.status == 'published')
            IconButton(
              tooltip: 'Pause (page shows "promotion ended")',
              icon: const Icon(Icons.pause_circle_outline, size: 18),
              onPressed: () => _setStatus(p, 'paused'),
            ),
          if (_canManage)
            IconButton(
              tooltip: 'Duplicate as a new campaign',
              icon: const Icon(Icons.copy_all_outlined, size: 18),
              onPressed: () => _duplicate(p),
            ),
          if (_canManage)
            IconButton(
              tooltip: p.status == 'archived' ? 'Restore' : 'Archive',
              icon: Icon(
                  p.status == 'archived'
                      ? Icons.unarchive_outlined
                      : Icons.archive_outlined,
                  size: 18),
              onPressed: () => _setStatus(
                  p, p.status == 'archived' ? 'draft' : 'archived'),
            ),
          // Deleting is the owner's alone (the rules say so), and only
          // for a page that is no longer live.
          if (_isOwner && p.status != 'published')
            IconButton(
              key: ValueKey('marketing-delete-${p.id}'),
              tooltip: 'Delete this page for good',
              icon: Icon(Icons.delete_outline, size: 18, color: cc.error),
              onPressed: () => _delete(p),
            ),
        ]),
      ),
    );
  }

  Future<void> _delete(MarketingPage p) async {
    final ok = await confirmDialog(context,
        title: 'Delete this page?',
        message: 'The page /${p.slug} will be removed for good. Its leads stay. This '
            'cannot be undone; Archive keeps it instead.',
        confirmLabel: 'Delete page',
        destructive: true);
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await FirebaseFirestore.instance
          .collection('marketingPages')
          .doc(p.id)
          .delete()
          .timeout(const Duration(seconds: 20));
      messenger.showSnackBar(
          SnackBar(content: Text('Deleted /${p.slug}.')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not delete the page. Check your '
              'connection and try again.')));
    }
  }

  Future<void> _setStatus(MarketingPage p, String status,
      {bool publish = false}) async {
    // Same server-ack hardening _save got after the 14 Aug incident: a
    // status flip is the HIGHEST-stakes write on this screen (Publish
    // puts a fare on a paid-ads landing page; Pause takes it off), and
    // it was a bare set() whose success snackbar fired whether or not
    // the write survived.
    final ref = FirebaseFirestore.instance
        .collection('marketingPages')
        .doc(p.id);
    try {
      await ref.set({
        'status': status,
        if (publish)
          'published': p.draft.isEmpty && p.slug == 'saudi-promo-tickets'
              ? saudiPromoSeed
              : p.draft,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      }, SetOptions(merge: true)).timeout(const Duration(seconds: 10));
      final echo = await ref
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 10));
      if ((echo.data()?['status'] ?? '') != status) {
        throw StateError('the server still shows '
            '"${echo.data()?['status']}" — the write did not land');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content:
                Text('${p.slug} › $status FAILED — the live page is '
                    'unchanged. $e')));
      }
      return;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(publish
              ? '${p.slug} published — the live page now shows the '
                  'draft content.'
              : '${p.slug} › $status.')));
    }
  }

  Future<void> _duplicate(MarketingPage p) async {
    // Ask for the new slug UP FRONT. The old flow minted
    // '<slug>-copy-NNNN' and told the operator to "rename its slug in
    // Edit" — where the slug field is deliberately locked for existing
    // documents. A dead-end instruction, and campaigns went live on
    // junk urls.
    final controller = TextEditingController(text: '${p.slug}-2');
    final slug = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Duplicate campaign'),
        content: SingleChildScrollView(child: SizedBox(
          width: dialogWidth(context, 380),
          child: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'New page URL (slug)',
              helperText: 'Lowercase letters, numbers and dashes — '
                  'this becomes /promo/<slug> in the ad link.',
            ),
          ),
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(
                  context, controller.text.trim().toLowerCase()),
              child: const Text('Duplicate')),
        ],
      ),
    );
    if (slug == null || slug.isEmpty || !mounted) return;
    if (!RegExp(r'^[a-z0-9-]{3,60}$').hasMatch(slug)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: cc.error,
          content: Text('Slug must be 3-60 lowercase letters, numbers '
              'or dashes.')));
      return;
    }
    final db = FirebaseFirestore.instance;
    // Declared before the try: the success message after the
    // commit reports it, and a try-scoped local would not
    // survive to there.
    var routingReadFailed = false;
    try {
    final target = db.collection('marketingPages').doc(slug);
    if ((await target.get()).exists) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: Text('"$slug" already exists — pick another slug '
                'so the live campaign is not overwritten.')));
      }
      return;
    }
    // Routing is read from the source campaign, not assumed.
    //
    // It was simply not copied: a duplicated campaign landed with NO
    // ROUTING AT ALL, which by design routes its requests to nobody.
    // The copy looked complete on every column of the list except the
    // one that decides whether a supplier is ever asked to quote.
    //
    // Read fresh rather than trusting the list's joined stream: the
    // vendor panel is the commercially sensitive half, and copying a
    // stale one to a new campaign is worse than copying none.
    // A failed read and a genuinely absent routing doc used to
    // land in the same null (catchError), so the copy silently
    // lost its routing with a success message that never
    // mentioned it (az-audit 2026-12-07). They are different
    // facts and the operator is told which one happened.
    CampaignRouting? srcRouting;
    try {
      final d = await db.collection('campaignRouting').doc(p.slug).get();
      srcRouting =
          d.exists ? CampaignRouting.fromMap(d.data() ?? const {}) : null;
    } catch (_) {
      routingReadFailed = true;
    }
    // No routing on the source (a campaign that predates routing, or
    // one nobody configured): the copy still gets a routing document,
    // UNCONFIGURED, carrying the source page's service. That keeps the
    // pair complete — an unconfigured campaign routes to nobody, which
    // is the designed safe failure, and it is honest about what the
    // copy sells.
    final copyRouting =
        srcRouting ?? CampaignRouting(serviceKey: p.serviceKey);
    final docs = campaignDocuments(
      routing: copyRouting,
      page: MarketingPage(
        slug: slug,
        internalName: '${p.internalName} (copy)',
        status: 'draft',
        draft: p.draft.isEmpty ? p.published : p.draft,
        campaign: p.campaign,
        // The SEO IDENTITY is deliberately not copied.
        //
        // Two published pages sharing a title or a description is
        // what the build's meta check hard-fails on, and the
        // prerenderer now appends the slug to keep the deploy
        // alive — which is a rescue, not a result: two pages with
        // one identity compete with each other in search. The
        // operator writes the copy's own title.
        //
        // noindex IS carried over: it is a visibility decision
        // about this kind of page, not an identity.
        seo: {
          if (p.seo['ogImage'] != null) 'ogImage': p.seo['ogImage'],
          'noindex': p.seo['noindex'] == true,
        },
      ),
    );
    final batch = db.batch()
      ..set(target, docs.page)
      ..set(db.collection('campaignRouting').doc(slug), docs.routing)
      ..set(db.collection('marketingPages').doc('_index'), {
        'slugs': FieldValue.arrayUnion([slug]),
      }, SetOptions(merge: true));
    await batch.commit();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: Text('Duplicate failed — nothing was copied. $e')));
      }
      return;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(routingReadFailed
              ? 'Duplicated as $slug (draft) — but the original '
                  'routing could not be read, so the copy routes to '
                  'nobody. Set its routing in Edit before publishing.'
              : 'Duplicated as $slug (draft) — edit and publish '
                  'when ready.')));
    }
  }

  Future<void> _createSaudiSeed(BuildContext context) async {
    // `_index` in the same batch as the page.
    //
    // The seed wrote only the campaign document, so the slug never
    // reached the prerenderer's public slugs pointer — the one thing
    // that gives an ad click an instant first paint instead of a blank
    // screen while 2.5 MB of engine downloads. The page worked and was
    // simply slow, which is the failure nobody reports.
    final db = FirebaseFirestore.instance;
    try {
    await (db.batch()
          ..set(
              db.collection('marketingPages').doc('saudi-promo-tickets'),
              MarketingPage(
                slug: 'saudi-promo-tickets',
                internalName: 'Saudi Promo Tickets',
                status: 'published',
                draft: saudiPromoSeed,
                published: saudiPromoSeed,
                campaign: saudiCampaignSeed,
                // The public mirror of the routing key: this campaign
                // sells air tickets, and the landing page picks its
                // form from it.
                serviceKey: 'flight',
                // An ad landing page is reached by the ad. Nothing on
                // the site links to /promo/*, so an indexable one is
                // an orphan and fails the build's SEO check.
                seo: const {'noindex': true},
              ).toMap(),
              SetOptions(merge: true))
          // ── AND ITS ROUTING DOCUMENT, UNCONFIGURED ────────────────
          //
          // The seed wrote only the page, and `loadCampaignRouting`
          // returns null when `campaignRouting/{slug}` does not exist —
          // not "unconfigured", null. `campaignLeadNotifications` then
          // returns an empty op list, so a lead from the one live
          // campaign raised NO notification at all until somebody
          // happened to open the routing panel and press save. A paid
          // click waiting until the next morning is the exact failure
          // `notifyOnLead` defaults to true to prevent, and that
          // default lives in Dart where the server cannot see it.
          //
          // Unconfigured, deliberately: `mode: none` means requests are
          // stored and shown on the desk but sent to no supplier, which
          // is the designed safe failure. What it is NOT allowed to be
          // is silent. merge:true so re-running the seed never
          // overwrites routing somebody has since configured.
          ..set(
              db.collection('campaignRouting').doc('saudi-promo-tickets'),
              const CampaignRouting(
                serviceKey: 'flight',
                name: 'Saudi Promo Tickets',
              ).toMap(),
              SetOptions(merge: true))
          ..set(db.collection('marketingPages').doc('_index'), {
            'slugs': FieldValue.arrayUnion(['saudi-promo-tickets']),
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
          }, SetOptions(merge: true)))
        .commit();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: Text('Could not create the Saudi Promo campaign — '
                'nothing was saved. $e')));
      }
      return;
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Saudi Promo campaign created — it runs on its '
              'built-in defaults until you edit it.')));
    }
  }

  void _edit(BuildContext context, MarketingPage? existing) {
    // NOT barrier-dismissible: this is a ~60-field editor, and one
    // click on the dim background used to discard everything typed
    // since open — while the save path went to elaborate lengths to
    // never lose a keystroke. Escape/Cancel now ask first when the
    // editor is dirty (T-M4, see _CampaignEditorState._isDirty).
    showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _CampaignEditor(existing: existing));
  }
}

class _CampaignEditor extends ConsumerStatefulWidget {
  const _CampaignEditor({this.existing});
  final MarketingPage? existing;
  @override
  ConsumerState<_CampaignEditor> createState() => _CampaignEditorState();
}

class _CampaignEditorState extends ConsumerState<_CampaignEditor> {
  bool _saving = false;

  /// T-H3: save refusals render here, pinned inside the dialog.
  /// They used to go to a snackbar, which renders BEHIND this modal
  /// — Save simply looked dead (the voucher/invoice banner pattern).
  String? _error;

  /// T-M4: set once a save has landed (or a discard was confirmed)
  /// so the PopScope below lets that one pop through.
  bool _allowPop = false;

  /// T-M4 baseline: every controller text + key state as the editor
  /// opened. Captured after the first frame because the page-content
  /// controllers in [_c] are created lazily during that build.
  String? _baseline;

  /// Set when the form panel reports a change (the panel replaces
  /// [_form] wholesale, so a text snapshot cannot see it).
  bool _formEdited = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _baseline = _snapshot();
    });
  }

  /// Everything Save would write, as one comparable string. Covers
  /// all named controllers, the lazy page-content controllers, the
  /// tier/FAQ row controllers, the visibility switches and the
  /// routing. [_formEdited] rides along because the form panel's
  /// state is an object swap, not text.
  String _snapshot() {
    final parts = <String>[
      for (final c in [
        _slug, _name, _start, _end, _seoTitle, _seoDesc, _seoOg,
        _trust, _faqs,
        _campHeroTitle, _campHeroSubtitle, _campBadgeLine,
        _campBookingWindow, _campCountdownAt, _campBookingEndsAt,
        _campFareFrom, _campFareTo, _campFareCurrency, _campFareLabel,
        _campFareNote, _campFareDisclaimer, _campAdvanceTerms,
        _campPassportNote, _campCtaPrimary, _campCtaSecondary,
        _campTermsLines, _campPassportTitle, _campPassportBullets,
        _campPassportCta, _campB2bTitle, _campB2bIntro,
        _campB2bFootnote, _campFareTitle, _campAdvanceTitle,
        _campHowTitle, _campHowSteps, _campFaqTitle, _campFormSubtitle,
        _campCountdownLabel, _campCountdownOpenLabel, _campFooterContact,
        _campEndedTitle, _campEndedBody,
      ])
        c.text,
      for (final key in _c.keys.toList()..sort()) _c[key]!.text,
      for (final (a, b) in _tierRows) '${a.text}\u0001${b.text}',
      for (final (a, b) in _faqRows) '${a.text}\u0001${b.text}',
      '$_noindex|$_campShowForm|$_campShowPassport|$_campShowWhatsApp',
      _routing.toMap().toString(),
      '$_routingEdited|$_formEdited',
    ];
    return parts.join('\u0001');
  }

  bool get _isDirty => _baseline != null && _snapshot() != _baseline;
  /// Edited in the routing panel, written by _save in the SAME document
  /// write as the content — two writes would let one land and one die.
  /// The campaign's own questions, or null while it still tracks the
  /// service's built-in form. Written by _save in the SAME document
  /// write as the copy and the routing.
  late MarketingFormSpec? _form = widget.existing?.form;
  late CampaignRouting _routing = widget.existing?.routing ??
      _routingBySlug[widget.existing?.slug ?? ''] ??
      const CampaignRouting();

  /// Whether the routing stream had emitted when this editor opened.
  /// `MarketingPage.fromMap` never sets `routing`, so before the first
  /// emit [_routing] above is the empty default — and saving it would
  /// overwrite `campaignRouting/{slug}` with mode `none`, silently
  /// un-routing a live campaign. When this is false (existing campaign
  /// only) and the operator never touched the routing panel, _save
  /// skips the routing write entirely. New campaigns always write:
  /// there is no live routing to wipe.
  late final bool _routingLoadedAtOpen =
      widget.existing == null || _routingStreamLoaded;

  /// Set the moment the routing panel reports a change, so an
  /// intentional routing edit is still saved even when the stream had
  /// not emitted at open.
  bool _routingEdited = false;
  late final Map<String, TextEditingController> _c = {};
  late final _slug = TextEditingController(
      text: widget.existing?.slug ?? '');
  late final _name = TextEditingController(
      text: widget.existing?.internalName ?? '');
  late final _start = TextEditingController(
      text: widget.existing?.startAt
              ?.toLocal()
              .toString()
              .substring(0, 16) ??
          '');
  late final _end = TextEditingController(
      text: widget.existing?.endAt?.toLocal().toString().substring(0, 16) ??
          '');
  late final _seoTitle = TextEditingController(
      text: '${widget.existing?.seo['title'] ?? ''}');
  late final _seoDesc = TextEditingController(
      text: '${widget.existing?.seo['description'] ?? ''}');
  late final _seoOg = TextEditingController(
      text: '${widget.existing?.seo['ogImage'] ?? ''}');
  /// NEW campaigns start hidden from search. An ad landing page is
  /// reached by the ad, not by a crawl, and nothing on this site links
  /// to /promo/* — so an indexable campaign page is an ORPHAN by the
  /// build's own SEO rule and fails the deploy outright. Defaulting the
  /// other way made "create a campaign" a trap.
  ///
  /// An EXISTING page keeps whatever it was saved with.
  late bool _noindex = widget.existing == null
      ? true
      : widget.existing!.seo['noindex'] == true;
  late final _trust = TextEditingController(
      text: (_draft['trust'] is List ? _draft['trust'] as List : const [])
          .join('\n'));
  late final _faqs = TextEditingController(
      text: [
    for (final f in (_draft['faqs'] is List ? _draft['faqs'] as List : const []))
      if (f is Map) '${f['q'] ?? ''} || ${f['a'] ?? ''}'
  ].join('\n'));

  Map<String, dynamic> get _draft {
    final d = widget.existing?.draft ?? const {};
    if (d.isNotEmpty) return d;
    return widget.existing?.slug == 'saudi-promo-tickets' ||
            widget.existing == null
        ? saudiPromoSeed
        : d;
  }

  /// Campaign block the editor opens on: the saved one, else the Saudi
  /// seed for new pages / the Saudi slug (mirrors [_draft]'s contract).
  CampaignConfig get _campaignInitial =>
      widget.existing?.campaign ??
      (widget.existing == null ||
              widget.existing!.slug == 'saudi-promo-tickets'
          ? saudiCampaignSeed
          : const CampaignConfig());

  // ── Campaign content controllers ────────────────────────────────────
  late final _cfg = _campaignInitial;
  late final _campHeroTitle = TextEditingController(text: _cfg.heroTitle);
  late final _campHeroSubtitle =
      TextEditingController(text: _cfg.heroSubtitle);
  late final _campBadgeLine = TextEditingController(text: _cfg.badgeLine);
  late final _campBookingWindow =
      TextEditingController(text: _cfg.bookingWindowText);
  late final _campCountdownAt =
      TextEditingController(text: _cfg.countdownAtIso);
  late final _campBookingEndsAt =
      TextEditingController(text: _cfg.bookingEndsAtIso);
  late final _campFareFrom = TextEditingController(text: _cfg.fareFrom);
  late final _campFareTo = TextEditingController(text: _cfg.fareTo);
  late final _campFareCurrency =
      TextEditingController(text: _cfg.fareCurrency);
  late final _campFareLabel =
      TextEditingController(text: _cfg.fareLabel);
  late bool _campShowForm = _cfg.showTicketForm;
  late bool _campShowPassport = _cfg.showPassport;
  late bool _campShowWhatsApp = _cfg.showWhatsApp;
  late final _campFareNote = TextEditingController(text: _cfg.fareNote);
  late final _campFareDisclaimer =
      TextEditingController(text: _cfg.fareDisclaimer);

  /// Free-text fields that may quote a fare, and so may contradict the
  /// structured FROM/TO pair. Anywhere a price is stored twice, the
  /// second copy needs a way to say it disagrees.
  late final Set<TextEditingController> _fareTextFields = {
    _campFareNote,
    _campFareDisclaimer,
  };

  /// The amber line under a fare text field whose numbers do not match
  /// the structured pair — or null when there is nothing to warn about.
  ///
  /// Deliberately a HINT, not a validator: the save is never blocked.
  /// The public page already refuses to render a contradicting note
  /// (see CampaignConfig.indicativeFareLine), so the risk is contained;
  /// this exists so the admin understands why their text is not
  /// appearing rather than assuming the field is broken.
  String? _fareMismatchHint(TextEditingController ctl) {
    if (!_fareTextFields.contains(ctl)) return null;
    final probe = CampaignConfig(
      fareFrom: _campFareFrom.text,
      fareTo: _campFareTo.text,
      fareCurrency: _campFareCurrency.text,
    );
    if (!probe.textContradictsFare(ctl.text)) return null;
    final range = probe.fareRangeText;
    return 'This does not match the promotional fare above '
        '($range). Leave empty to generate it automatically.';
  }
  late final _campAdvanceTerms =
      TextEditingController(text: _cfg.advancePaymentTerms);
  late final _campPassportNote =
      TextEditingController(text: _cfg.passportNote);
  late final _campCtaPrimary = TextEditingController(text: _cfg.ctaPrimary);
  late final _campCtaSecondary =
      TextEditingController(text: _cfg.ctaSecondary);
  late final _campTermsLines =
      TextEditingController(text: _cfg.termsLines.join('\n'));
  // Per-section copy overrides — empty keeps the built-in default.
  late final _campPassportTitle =
      TextEditingController(text: _cfg.passportTitle);
  late final _campPassportBullets =
      TextEditingController(text: _cfg.passportBullets.join('\n'));
  late final _campPassportCta =
      TextEditingController(text: _cfg.passportCta);
  late final _campB2bTitle = TextEditingController(text: _cfg.b2bTitle);
  late final _campB2bIntro = TextEditingController(text: _cfg.b2bIntro);
  late final _campB2bFootnote =
      TextEditingController(text: _cfg.b2bFootnote);
  late final _campFareTitle =
      TextEditingController(text: _cfg.fareTitle);
  late final _campAdvanceTitle =
      TextEditingController(text: _cfg.advanceTitle);
  late final _campHowTitle = TextEditingController(text: _cfg.howTitle);
  late final _campHowSteps =
      TextEditingController(text: _cfg.howSteps.join('\n'));
  late final _campFaqTitle = TextEditingController(text: _cfg.faqTitle);
  late final _campFormSubtitle =
      TextEditingController(text: _cfg.formSubtitle);
  late final _campCountdownLabel =
      TextEditingController(text: _cfg.countdownLabel);
  late final _campCountdownOpenLabel =
      TextEditingController(text: _cfg.countdownOpenLabel);
  late final _campFooterContact =
      TextEditingController(text: _cfg.footerContactLine);
  late final _campEndedTitle =
      TextEditingController(text: _cfg.endedTitle);
  late final _campEndedBody =
      TextEditingController(text: _cfg.endedBody);
  late final List<(TextEditingController, TextEditingController)>
      _tierRows = [
    for (final t in _cfg.b2bTiers)
      (
        TextEditingController(text: '${t.tickets}'),
        TextEditingController(text: t.benefit)
      ),
  ];
  late final List<(TextEditingController, TextEditingController)>
      _faqRows = [
    for (final f in _cfg.faq)
      (
        TextEditingController(text: f.q),
        TextEditingController(text: f.a)
      ),
  ];

  TextEditingController _ctl(String key) => _c.putIfAbsent(
      key,
      () =>
          TextEditingController(text: '${_draft[key] ?? ''}'));

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    for (final c in [
      _campHeroTitle, _campHeroSubtitle, _campBadgeLine,
      _campBookingWindow, _campCountdownAt, _campFareNote,
      _campFareDisclaimer,
      _campAdvanceTerms, _campPassportNote, _campCtaPrimary,
      _campCtaSecondary, _campTermsLines,
      _campPassportTitle, _campPassportBullets, _campPassportCta,
      _campB2bTitle, _campB2bIntro, _campB2bFootnote, _campFareTitle,
      _campAdvanceTitle, _campHowTitle, _campHowSteps, _campFaqTitle,
      _campFormSubtitle, _campCountdownLabel, _campCountdownOpenLabel,
      _campFooterContact, _campEndedTitle, _campEndedBody,
      _campBookingEndsAt, _campFareFrom, _campFareTo,
      _campFareCurrency, _campFareLabel,
    ]) {
      c.dispose();
    }
    for (final (a, b) in [..._tierRows, ..._faqRows]) {
      a.dispose();
      b.dispose();
    }
    super.dispose();
  }

  CampaignConfig _collectCampaign() => CampaignConfig(
        heroTitle: _campHeroTitle.text.trim(),
        heroSubtitle: _campHeroSubtitle.text.trim(),
        badgeLine: _campBadgeLine.text.trim(),
        bookingWindowText: _campBookingWindow.text.trim(),
        countdownAtIso: _campCountdownAt.text.trim(),
        bookingEndsAtIso: _campBookingEndsAt.text.trim(),
        fareFrom: _campFareFrom.text.trim(),
        fareTo: _campFareTo.text.trim(),
        fareCurrency: _campFareCurrency.text.trim(),
        fareLabel: _campFareLabel.text.trim(),
        fareNote: _campFareNote.text.trim(),
        fareDisclaimer: _campFareDisclaimer.text.trim(),
        b2bTiers: [
          for (final (t, b) in _tierRows)
            if (b.text.trim().isNotEmpty)
              CampaignTier(
                  tickets: int.tryParse(t.text.trim()) ?? 0,
                  benefit: b.text.trim()),
        ],
        advancePaymentTerms: _campAdvanceTerms.text.trimRight(),
        passportNote: _campPassportNote.text.trim(),
        faq: [
          for (final (q, a) in _faqRows)
            if (q.text.trim().isNotEmpty)
              CampaignFaqItem(q: q.text.trim(), a: a.text.trim()),
        ],
        ctaPrimary: _campCtaPrimary.text.trim(),
        ctaSecondary: _campCtaSecondary.text.trim(),
        termsLines: [
          for (final l in _campTermsLines.text.split('\n'))
            if (l.trim().isNotEmpty) l.trim()
        ],
        showTicketForm: _campShowForm,
        showPassport: _campShowPassport,
        showWhatsApp: _campShowWhatsApp,
        passportTitle: _campPassportTitle.text.trim(),
        passportBullets: [
          for (final l in _campPassportBullets.text.split('\n'))
            if (l.trim().isNotEmpty) l.trim()
        ],
        passportCta: _campPassportCta.text.trim(),
        b2bTitle: _campB2bTitle.text.trim(),
        b2bIntro: _campB2bIntro.text.trim(),
        b2bFootnote: _campB2bFootnote.text.trim(),
        fareTitle: _campFareTitle.text.trim(),
        advanceTitle: _campAdvanceTitle.text.trim(),
        howTitle: _campHowTitle.text.trim(),
        howSteps: [
          for (final l in _campHowSteps.text.split('\n'))
            if (l.trim().isNotEmpty) l.trim()
        ],
        faqTitle: _campFaqTitle.text.trim(),
        formSubtitle: _campFormSubtitle.text.trim(),
        countdownLabel: _campCountdownLabel.text.trim(),
        countdownOpenLabel: _campCountdownOpenLabel.text.trim(),
        // The dedicated countdown SECTION was removed from the page:
        // it rendered a second live clock counting to the same moment
        // as the hero's, ~230px below it. Its two copy fields drove
        // nothing, so the inputs are gone — but the saved text is
        // carried forward rather than blanked.
        countdownTitle: _cfg.countdownTitle,
        countdownBody: _cfg.countdownBody,
        footerContactLine: _campFooterContact.text.trim(),
        endedTitle: _campEndedTitle.text.trim(),
        endedBody: _campEndedBody.text.trim(),
      );

  Future<void> _save() async {
    final slug = _slug.text.trim().toLowerCase().replaceAll(
        RegExp(r'[^a-z0-9-]'), '-');
    if (slug.isEmpty) {
      setState(() => _error =
          'A slug is required — it is the ad URL: /promo/<slug>');
      return;
    }
    final draft = <String, dynamic>{
      // The EXISTING draft first, then this editor's fields on top.
      //
      // The map used to be rebuilt from scratch out of `contentKeys`,
      // so the moment a key left that list its stored value was wiped
      // on the next save. Nothing in this system deletes what someone
      // typed — a key we no longer offer is a key we no longer show,
      // not a key we erase.
      ...(widget.existing?.draft ?? const {}),
      for (final (key, _) in contentKeys) key: _ctl(key).text.trim(),
      'trust': [
        for (final l in _trust.text.split('\n'))
          if (l.trim().isNotEmpty) l.trim()
      ],
      'faqs': [
        for (final l in _faqs.text.split('\n'))
          if (l.contains('||'))
            {
              'q': l.split('||')[0].trim(),
              'a': l.split('||').sublist(1).join('||').trim(),
            }
      ],
    };
    // The schedule fields fail LOUDLY on a typo: tryParse turned
    // "2026-13-40" into null, which silently meant "no start date" —
    // a campaign that was supposed to wait went live immediately.
    final startText = _start.text.trim();
    final endText = _end.text.trim();
    final startAt = DateTime.tryParse(startText);
    final endAt = DateTime.tryParse(endText);
    String? scheduleProblem;
    if (startText.isNotEmpty && startAt == null) {
      scheduleProblem = 'The start date "$startText" is not a date — '
          'use YYYY-MM-DD HH:MM.';
    } else if (endText.isNotEmpty && endAt == null) {
      scheduleProblem = 'The end date "$endText" is not a date — '
          'use YYYY-MM-DD HH:MM.';
    } else if (startAt != null &&
        endAt != null &&
        !endAt.isAfter(startAt)) {
      scheduleProblem =
          'The end date is not after the start date — the page would '
          'never be live.';
    }
    if (scheduleProblem != null) {
      setState(() => _error = scheduleProblem);
      return;
    }
    final page = MarketingPage(
      slug: slug,
      internalName: _name.text.trim(),
      // Null until the form builder is actually used, so a campaign
      // keeps tracking the service's built-in questions and a later
      // improvement to them still reaches it. `toMap` omits the key
      // when null, and the write is a merge, so an untouched campaign
      // never gains an empty `form`.
      form: _form,
      status: widget.existing?.status ?? 'draft',
      startAt: startAt,
      endAt: endAt,
      draft: draft,
      published: widget.existing?.published ?? const {},
      campaign: _collectCampaign(),
      seo: {
        'title': _seoTitle.text.trim(),
        'description': _seoDesc.text.trim(),
        'ogImage': _seoOg.text.trim(),
        'noindex': _noindex,
      },
      views: widget.existing?.views ?? 0,
      waClicks: widget.existing?.waClicks ?? 0,
      leads: widget.existing?.leads ?? 0,
    );
    // Server-acknowledged save (the tracking-settings pattern; live
    // incident, 14 Aug 2026): the write is bounded, then the document
    // is read back FROM THE SERVER and compared before any success
    // message. A snackbar that fires while the write dies locally is
    // exactly how a campaign's fare and booking window silently
    // reverted to the built-in defaults. On failure the dialog stays
    // open — the operator's typed content is never thrown away on an
    // unconfirmed save.
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final db = FirebaseFirestore.instance;
      final ref = db.collection('marketingPages').doc(slug);
      // Creating: refuse a slug that already exists. merge:true would
      // silently splice a "new" draft over the LIVE campaign at that
      // url — forcing its status back to draft and unpublishing it.
      if (widget.existing == null && (await ref.get()).exists) {
        throw StateError('a campaign with the url "$slug" already '
            'exists — open it from the list to edit it, or choose a '
            'different slug');
      }
      // ONE atomic commit for the public page and its private routing.
      // Routing cannot live on the page document — that document is
      // world-readable by slug — but the two must still land or fail
      // together, or a campaign could go live pointing at suppliers it
      // never saved (or vice versa).
      // The /campaign/track endpoint increments views/waClicks/leads on
      // the server. A save must never write back the STALE values this
      // dialog opened with — with merge:true, absent keys keep the live
      // counters. Only a brand-new page writes its zeros.
      // ONE function, TWO documents: the public page and its private
      // routing, with the service key taken from the routing so the
      // page's form and the fan-out's columns cannot disagree.
      final docs = campaignDocuments(page: page, routing: _routing);
      final pageMap = docs.page;
      if (widget.existing != null) {
        pageMap.remove('views');
        pageMap.remove('waClicks');
        pageMap.remove('leads');
      }
      // Routing-wipe guard: if the routing stream had not emitted when
      // this editor opened and the panel was never touched, _routing
      // is the empty default. Writing it would un-route the live
      // campaign, so skip the routing document — and leave the page's
      // stored serviceKey mirror alone instead of writing the
      // default's key.
      final skipRoutingWrite = widget.existing != null &&
          !_routingLoadedAtOpen &&
          !_routingEdited;
      if (skipRoutingWrite) {
        // Left out, not written back: the Save is a merge, so a key
        // that is not in the map keeps whatever is stored now. The key
        // this editor opened with may be stale — a colleague who
        // changed the service since wrote page and routing together,
        // and putting the old key back on the page alone would make
        // the two disagree.
        pageMap.remove('serviceKey');
      }
      final batch = db.batch()
        ..set(ref, pageMap, SetOptions(merge: true));
      if (!skipRoutingWrite) {
        batch.set(db.collection('campaignRouting').doc(slug),
            docs.routing, SetOptions(merge: true));
      }
      // The public slugs-only pointer the build-time prerenderer
      // reads (anonymous `list` is closed on this collection, and
      // slugs are already public — they are the ad URLs). Saving a
      // campaign is what gives its page an instant first paint; no
      // code change per campaign, ever.
      batch.set(db.collection('marketingPages').doc('_index'), {
        'slugs': FieldValue.arrayUnion([slug]),
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      }, SetOptions(merge: true));
      await batch.commit().timeout(const Duration(seconds: 10));
      final echo = await ref
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 10));
      final saved = (echo.data() ?? const {})['campaign'];
      final savedCampaign =
          saved is Map ? Map<String, dynamic>.from(saved) : const {};
      final wrote = page.campaign!.toMap();
      final mismatch = [
        'bookingWindowText', 'countdownAtIso', 'bookingEndsAtIso',
        'fareFrom', 'fareTo',
      ].where((k) =>
          (savedCampaign[k] ?? '').toString() !=
          (wrote[k] ?? '').toString());
      if (mismatch.isNotEmpty) {
        throw TimeoutException('server copy differs: ${mismatch.first}');
      }
      if (mounted) {
        // The save landed: clear dirty so the guard below does not
        // ask about changes that are already on the server.
        _baseline = _snapshot();
        _allowPop = true;
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Saved as draft — verified on the server. '
                'Publish from the card when ready — /promo/$slug')));
      }
    } on TimeoutException {
      if (mounted) {
        setState(() => _error =
            'Save NOT confirmed by the server — nothing was lost '
            'from this form. Check your connection, close every '
            'other tab of this site, and press Save draft again.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Save failed: $e');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// One paired-fields row (tier / FAQ) with its remove button.
  ///
  /// The premium pass left these rows alone because [AdaptiveRow]
  /// stacks EVERY child on narrow screens — the close button would
  /// land full-width under the fields at 390px, detached from the
  /// row it removes. This layout wraps only the FIELDS: wide keeps
  /// the side-by-side row, narrow stacks the fields into a column,
  /// and the close button stays inline trailing at every width.
  /// Same fields, same handlers — layout only.
  Widget _pairedRow({
    required List<Widget> fields,
    bool stacked = false,
    required String removeTooltip,
    required VoidCallback onRemove,
  }) {
    final remove = IconButton(
      tooltip: removeTooltip,
      icon: const Icon(Icons.close, size: 16),
      onPressed: onRemove,
    );
    if (stacked) {
      return Row(crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(children: [
                fields[0],
                const SizedBox(height: 2),
                fields[1],
              ]),
            ),
            remove,
          ]);
    }
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth < 480) {
        return Row(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _unflex(fields[0]),
                    const SizedBox(height: 4),
                    _unflex(fields[1]),
                  ],
                ),
              ),
              remove,
            ]);
      }
      return Row(children: [
        fields[0],
        const SizedBox(width: AppSpace.sm),
        fields[1],
        remove,
      ]);
    });
  }

  /// Flex only makes sense on the Row axis; in the stacked Column
  /// an [Expanded] would throw on unbounded height (AdaptiveRow's
  /// rule) — unwrap to the inner field.
  static Widget _unflex(Widget w) {
    if (w is Expanded) return _unflex(w.child);
    if (w is Flexible) return _unflex(w.child);
    return w;
  }

  @override
  Widget build(BuildContext context) {
    // T-M4: leaving with unsaved edits asks first. Dirty is judged
    // at pop time against the open-time snapshot, because typing
    // in these fields does not rebuild the dialog — a build-time
    // canPop would be stale the moment a key is pressed. A landed
    // save sets _allowPop, so it never asks about saved work.
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _saving) return;
        if (!_isDirty) {
          setState(() => _allowPop = true);
          Navigator.of(context).pop();
          return;
        }
        final ok = await confirmDialog(context,
            title: 'Discard unsaved changes?',
            message: 'This campaign has changes that have not been '
                'saved. Close without saving them?',
            confirmLabel: 'Discard changes');
        if (ok && context.mounted) {
          setState(() => _allowPop = true);
          Navigator.of(context).pop();
        }
      },
      child: AlertDialog(
      title: Text(widget.existing == null
          ? 'New campaign'
          : 'Edit — ${widget.existing!.slug}'),
      content: SizedBox(
        width: dialogWidth(context, 640),
        // Capped to the viewport: a fixed 560 + title + actions
        // overflowed short windows instead of scrolling the form.
        height: (MediaQuery.sizeOf(context).height * .86)
            .clamp(320.0, 560.0),
        child: Column(children: [
          // T-H3: the refusal, pinned above the scroll where it
          // cannot hide behind this modal (voucher pattern).
          if (_error != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                  horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: cc.error.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(
                    color: cc.error.withValues(alpha: .4)),
              ),
              child: Text(_error!,
                  style: AppType.bodySmall(color: cc.error)),
            ),
            const SizedBox(height: AppSpace.sm),
          ],
          Expanded(
            child: ListView(children: [
          AdaptiveRow(spacing: AppSpace.md, children: [
            Expanded(
                child: TextField(
                    controller: _name,
                    decoration: const InputDecoration(
                        labelText: 'Internal campaign name',
                        isDense: true))),
            Expanded(
                child: TextField(
                    controller: _slug,
                    enabled: widget.existing == null,
                    decoration: const InputDecoration(
                        labelText: 'Slug (/promo/...)',
                        helperText: 'Fixed after creation — ads link to it',
                        isDense: true))),
          ]),
          const SizedBox(height: AppSpace.sm),
          AdaptiveRow(spacing: AppSpace.md, children: [
            Expanded(
                child: TextField(
                    controller: _start,
                    decoration: const InputDecoration(
                        labelText:
                            'Page visible from (YYYY-MM-DD HH:MM, blank '
                            '= now)',
                        helperText: 'NOT the booking-open moment — that '
                            'is "Booking OPENS" under Campaign content. '
                            'Before this the page shows "opens soon", '
                            'never "ended".',
                        helperMaxLines: 3,
                        isDense: true))),
            Expanded(
                child: TextField(
                    controller: _end,
                    decoration: const InputDecoration(
                        labelText: 'Page visible until (blank = no end)',
                        helperText: 'After this the page shows the '
                            'campaign-ended message.',
                        helperMaxLines: 2,
                        isDense: true))),
          ]),
          const Divider(height: 24),
          // Procurement identity FIRST: an operator setting up a promo
          // needs to see "this reaches nobody yet" before spending ten
          // minutes on copy.
          if (widget.existing != null && !_routingLoadedAtOpen)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                  'Vendor routing had not loaded when this editor '
                  'opened, so the panel below may not show the live '
                  'routing. Saving now keeps the current routing '
                  'unchanged — close and reopen to edit routing.',
                  style: AppType.bodySmall(color: cc.warning)
                      .copyWith(fontSize: 11.5)),
            ),
          CampaignRoutingPanel(
            slug: widget.existing?.slug ?? _slug.text.trim(),
            initial: _routing,
            onChanged: (r) => setState(() {
              _routing = r;
              _routingEdited = true;
            }),
          ),
          const Divider(height: 24),
          // Right below routing, because the service chosen there is
          // what decides which questions these are — and changing it
          // resets them.
          CampaignFormPanel(
            serviceKey: _routing.serviceKey,
            initial: _form,
            onChanged: (f) {
              _form = f;
              _formEdited = true;
            },
          ),
          const Divider(height: 24),
          Align(
              alignment: Alignment.centerLeft,
              child: Text('Page content',
                  style: AppType.eyebrow(color: cc.textTertiary))),
          const SizedBox(height: 6),
          for (final (key, label) in contentKeys)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: TextField(
                controller: _ctl(key),
                maxLines: key == 'subheading' || key == 'terms' ? 3 : 1,
                decoration:
                    InputDecoration(labelText: label, isDense: true),
              ),
            ),
          TextField(
              controller: _trust,
              maxLines: 4,
              decoration: const InputDecoration(
                  labelText: 'Trust strip lines (one per line)',
                  isDense: true)),
          const SizedBox(height: 4),
          TextField(
              controller: _faqs,
              maxLines: 6,
              decoration: const InputDecoration(
                  labelText: 'FAQs (one per line: Question || Answer)',
                  isDense: true)),
          const Divider(height: 24),
          Align(
              alignment: Alignment.centerLeft,
              child: Text('Campaign content',
                  style: AppType.eyebrow(color: cc.textTertiary))),
          const SizedBox(height: 2),
          Text(
              'Drives the premium sections of /promo/${_slug.text.isEmpty ? '<slug>' : _slug.text}: '
              'hero, booking window, passport-in-advance, B2B tiers, '
              'indicative fares, payment policy and campaign FAQ. Empty '
              'fields hide their section.',
              style: AppType.bodySmall().copyWith(fontSize: 11.5)),
          const SizedBox(height: 6),
          for (final (ctl, label, lines, helper) in [
            (_campHeroTitle, 'Hero title (huge headline)', 1, null),
            (_campHeroSubtitle, 'Hero subtitle', 3, null),
            (_campBadgeLine, 'Campaign badge line', 1, null),
            (
              _campBookingWindow,
              'Booking window text (optional — overrides the dates below)',
              1,
              'Leave empty and this is generated from Booking OPENS / '
                  'CLOSES, in PKT, and follows the campaign through '
                  'opens › open › closing soon › closed on its own. '
                  'Fill it in only to say something the dates cannot.'
            ),
            (
              _campCountdownAt,
              'Booking OPENS at (ISO date-time)',
              1,
              'e.g. 2026-08-18T12:00:00+05:00 — countdown ticks to '
                  'this moment, then flips to BOOKING IS OPEN on its '
                  'own. Empty = no countdown.'
            ),
            (
              _campBookingEndsAt,
              'Booking CLOSES at (ISO date-time)',
              1,
              'e.g. 2026-08-31T23:59:00+05:00 — drives the automatic '
                  'states: live, ENDING SOON (last 24h counts down to '
                  'close), CLOSED. Empty = never auto-closes.'
            ),
            (
              _campFareFrom,
              'Promotional fare FROM (number as text, e.g. 115,000)',
              1,
              'Shown huge in the fare showcase. Empty hides the '
                  'showcase section.'
            ),
            (_campFareTo, 'Promotional fare TO (e.g. 140,000)', 1, null),
            (
              _campFareCurrency,
              'Fare currency (default PKR)',
              1,
              null
            ),
            (
              _campFareLabel,
              'Fare showcase label (default "Promotional fares")',
              1,
              null
            ),
            (
              _campFareNote,
              'Indicative fare note',
              1,
              'e.g. "Promotional fares from PKR 115,000–140,000*" — '
                  'always shown as indicative.'
            ),
            (_campFareDisclaimer, 'Fare disclaimer (small print)', 3, null),
            (_campPassportNote, 'Passport-in-advance note', 3, null),
            (
              _campAdvanceTerms,
              'Advance payment terms (shown VERBATIM; empty hides '
                  'the section)',
              4,
              null
            ),
            (_campCtaPrimary, 'Primary CTA (scrolls to the form)', 1, null),
            (
              _campCtaSecondary,
              'Secondary CTA (scrolls to details)',
              1,
              null
            ),
            (
              _campTermsLines,
              'Campaign terms & conditions (one per line)',
              3,
              null
            ),
            (
              _campPassportTitle,
              'Passport section title (empty = default)',
              1,
              null
            ),
            (
              _campPassportBullets,
              'Passport section bullet lines (one per line; empty = '
                  'built-in privacy lines)',
              3,
              null
            ),
            (_campPassportCta, 'Passport CTA button label', 1, null),
            (
              _campB2bTitle,
              'Group rewards section title (empty = "Group Booking '
                  'Rewards")',
              1,
              null
            ),
            (_campB2bIntro, 'Group rewards intro line', 2, null),
            (_campB2bFootnote, 'Group rewards footnote', 1, null),
            (_campFareTitle, 'Fare section title', 1, null),
            (_campAdvanceTitle, 'Advance-payment section title', 1, null),
            (_campHowTitle, 'How-it-works section title', 1, null),
            (
              _campHowSteps,
              'How-it-works steps (one per line: Title || Description; '
                  'empty = built-in 4 steps)',
              4,
              null
            ),
            (_campFaqTitle, 'FAQ section title', 1, null),
            (
              _campFormSubtitle,
              'Ticket form subtitle line',
              1,
              null
            ),
            (
              _campCountdownLabel,
              'Countdown label (default "BOOKING OPENS IN")',
              1,
              null
            ),
            (
              _campCountdownOpenLabel,
              'Countdown finished label (default "BOOKING IS OPEN")',
              1,
              null
            ),
            (
              _campFooterContact,
              'Footer contact line',
              1,
              null
            ),
            (
              _campEndedTitle,
              'Campaign-ended title (shown when the page is off)',
              1,
              null
            ),
            (_campEndedBody, 'Campaign-ended message', 2, null),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: TextField(
                controller: ctl,
                maxLines: lines,
                // A fare quoted in prose is a second price on the page.
                // This field held 135,000–145,000 while the structured
                // pair said 115,000–140,000 — the page happened to
                // render the pair, so the contradiction sat there
                // unnoticed on a paid-ads landing page. Warn, never
                // block: the admin may be mid-edit, and a save they
                // cannot complete is worse than a mismatch they can see.
                onChanged: _fareTextFields.contains(ctl)
                    ? (_) => setState(() {})
                    : null,
                decoration: InputDecoration(
                    labelText: label,
                    helperText: _fareMismatchHint(ctl) ?? helper,
                    helperMaxLines: 3,
                    helperStyle: _fareMismatchHint(ctl) == null
                        ? null
                        : TextStyle(color: cc.warning),
                    isDense: true),
              ),
            ),
          // Section visibility — turn a block off without losing its
          // content (the page hides it; the text stays saved here).
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: _campShowForm,
            onChanged: (v) => setState(() => _campShowForm = v),
            title: const Text('Show the ticket requirement form'),
            subtitle: const Text('Off: the hero CTA opens WhatsApp '
                'instead of scrolling to a form that is not there.'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: _campShowPassport,
            onChanged: (v) => setState(() => _campShowPassport = v),
            title: const Text('Show the passport-in-advance section'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: _campShowWhatsApp,
            onChanged: (v) => setState(() => _campShowWhatsApp = v),
            title: const Text('Show the sticky WhatsApp bar (mobile)'),
          ),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
                child: Text('Group booking reward tiers',
                    style: AppType.bodySmall()
                        .copyWith(fontWeight: FontWeight.w700))),
            TextButton.icon(
              icon: const Icon(Icons.add, size: 15),
              label: const Text('Add tier'),
              onPressed: () => setState(() => _tierRows.add((
                    TextEditingController(),
                    TextEditingController(),
                  ))),
            ),
          ]),
          for (final (i, row) in _tierRows.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _pairedRow(
                fields: [
                  SizedBox(
                    width: 90,
                    child: TextField(
                      controller: row.$1,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Tickets', isDense: true),
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: row.$2,
                      decoration: const InputDecoration(
                          labelText: 'Benefit (e.g. 1 Umrah visa free)',
                          isDense: true),
                    ),
                  ),
                ],
                removeTooltip: 'Remove tier',
                onRemove: () => setState(() {
                  final (a, b) = _tierRows.removeAt(i);
                  a.dispose();
                  b.dispose();
                }),
              ),
            ),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
                child: Text('Campaign FAQ',
                    style: AppType.bodySmall()
                        .copyWith(fontWeight: FontWeight.w700))),
            TextButton.icon(
              icon: const Icon(Icons.add, size: 15),
              label: const Text('Add FAQ'),
              onPressed: () => setState(() => _faqRows.add((
                    TextEditingController(),
                    TextEditingController(),
                  ))),
            ),
          ]),
          for (final (i, row) in _faqRows.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _pairedRow(
                fields: [
                  TextField(
                    controller: row.$1,
                    decoration: const InputDecoration(
                        labelText: 'Question', isDense: true),
                  ),
                  TextField(
                    controller: row.$2,
                    maxLines: 2,
                    decoration: const InputDecoration(
                        labelText: 'Answer', isDense: true),
                  ),
                ],
                stacked: true,
                removeTooltip: 'Remove FAQ',
                onRemove: () => setState(() {
                  final (a, b) = _faqRows.removeAt(i);
                  a.dispose();
                  b.dispose();
                }),
              ),
            ),
          const Divider(height: 24),
          Align(
              alignment: Alignment.centerLeft,
              child: Text('SEO',
                  style: AppType.eyebrow(color: cc.textTertiary))),
          TextField(
              controller: _seoTitle,
              decoration: const InputDecoration(
                  labelText: 'SEO title', isDense: true)),
          TextField(
              controller: _seoDesc,
              maxLines: 2,
              decoration: const InputDecoration(
                  labelText: 'Meta description', isDense: true)),
          TextField(
              controller: _seoOg,
              decoration: const InputDecoration(
                  labelText: 'Social share image URL', isDense: true)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _noindex,
            onChanged: (v) => setState(() => _noindex = v),
            title: const Text('No-index (hide from search engines)'),
            subtitle: Text(
                'The page stays live and reachable by its link — it '
                'only asks search engines not to list it. This is the '
                'right setting for an ad landing page: the visitor '
                'arrives from the ad, not from a search.'
                '${_noindex ? '' : '\n\nWARNING: nothing on the '
                    'website links to campaign pages, so a searchable '
                    'campaign is a page Google can find but no visitor '
                    'can navigate to — and the deploy\'s SEO check '
                    'refuses it. Turn this back on unless the campaign '
                    'has been linked from the site.'}',
                style: TextStyle(
                    fontSize: 11.5,
                    color: _noindex ? null : cc.error)),
          ),
            ]),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: _saving
                ? null
                : () => Navigator.maybePop(context),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save draft')),
      ],
      ),
    );
  }
}
