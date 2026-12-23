import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/currency/app_currency.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/brand_logo.dart';
import '../../data/models/notification_templates.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../data/notifications.dart'
    show notificationSettingsProvider;
import '../../data/models/rate_table.dart';
import '../../data/rate_table_repo.dart' show rateTableProvider;
import '../../data/repositories.dart' show paymentSettingsProvider;
import 'admin_notify_matrix.dart';
import 'admin_providers.dart';
import 'currency_rates_screen.dart';
import 'backup_card.dart';
import 'lead_ownership_widgets.dart';
import 'department_records_card.dart';
import 'erase_data_card.dart';
import 'hotel_stays_repair_card.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

/// Currency conversion rates (PKR per 1 unit) used for indicative display
/// prices on the website (settings/currency).
class _CurrencyRatesCard extends ConsumerStatefulWidget {
  const _CurrencyRatesCard();

  @override
  ConsumerState<_CurrencyRatesCard> createState() =>
      _CurrencyRatesCardState();
}

class _CurrencyRatesCardState extends ConsumerState<_CurrencyRatesCard> {
  final _usd = TextEditingController();
  final _sar = TextEditingController();
  final _gbp = TextEditingController();
  final _aed = TextEditingController();
  bool _loaded = false;
  bool _saving = false;
  String? _usdError;
  String? _sarError;
  String? _gbpError;
  String? _aedError;

  @override
  void dispose() {
    _usd.dispose();
    _sar.dispose();
    _gbp.dispose();
    _aed.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    // A typo used to parse to null and be dropped from the payload,
    // so the card said "saved" while the site kept the old rate
    // (audit M-7). Non-empty garbage now refuses with the reason on
    // the field; an empty field still means "keep the saved rate"
    // (the key is simply not sent, and the write merges). Rates
    // divide display prices, so 0 is refused too.
    final parsed = {
      'usd': parseDecimalInput(_usd.text),
      'sar': parseDecimalInput(_sar.text),
      'gbp': parseDecimalInput(_gbp.text),
      'aed': parseDecimalInput(_aed.text),
    };
    String? rateError(DecimalParseResult r) {
      if (r.isEmpty) return null;
      if (!r.isValid) return r.error;
      if (r.value! <= 0) return 'Rate must be above 0.';
      return null;
    }

    final errors = {
      for (final e in parsed.entries) e.key: rateError(e.value)
    };
    if (errors.values.any((e) => e != null)) {
      setState(() {
        _usdError = errors['usd'];
        _sarError = errors['sar'];
        _gbpError = errors['gbp'];
        _aedError = errors['aed'];
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Nothing was saved — fix the highlighted rate.')));
      return;
    }
    final payload = {
      for (final e in parsed.entries)
        if (!e.value.isEmpty) e.key: e.value.value!,
    };
    if (payload.isEmpty) {
      // All four blank merges nothing — saying "saved, live on the
      // site" for a no-op write teaches the operator that blank
      // fields were stored (az-audit 2026-12-07).
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Nothing to save — blank rates keep the '
              'saved values. Type a rate to change it.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(adminRepoProvider).saveCurrency(payload);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Website display rates saved — live on the site.')));
      }
    } catch (e) {
      // A denied/failed write used to throw into the zone with no
      // message — "Saving…" flipped back and failure looked exactly
      // like success (tiny-things NEW-01).
      if (mounted) {
        final denied = e.toString().contains('permission-denied');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: Text(denied
                ? 'Nothing was saved — your account does not have '
                    'permission to change website display rates.'
                : 'Nothing was saved. Check your connection and '
                    'try again.')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rates = ref.watch(currencyRatesProvider).value;
    if (!_loaded && rates != null) {
      _usd.text = '${rates['usd'] ?? ''}';
      _sar.text = '${rates['sar'] ?? ''}';
      _gbp.text = '${rates['gbp'] ?? ''}';
      _aed.text = '${rates['aed'] ?? ''}';
      _loaded = true;
    }
    Widget rateField(TextEditingController c, String label,
            String? error, VoidCallback clearError) =>
        Expanded(
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            onChanged: (_) => clearError(),
            decoration:
                InputDecoration(labelText: label, errorText: error),
          ),
        );
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Save pinned in the header row (layout restructure
            // §2.14) — same per-card save, always in reach.
            _CardHeader(
              'Website display rates',
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.currency_exchange),
                label: Text(_saving ? 'Saving…' : 'Save rates'),
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
                'PKR per 1 unit — used only for the "≈" display prices when '
                'visitors switch currency. Prices remain PKR for booking. '
                'Not used for quotations, supplier quotes or the books: '
                'those use Settings › Currencies and rates. Leave a rate '
                'blank to keep the saved rate.',
                style: AppType.bodySmall()),
            const SizedBox(height: AppSpace.lg),
            // Paired on desktop, stacked on a phone: bare Rows kept
            // two "1 USD = ? PKR" fields side by side at 390px,
            // where each label squeezed to a sliver.
            AdaptiveRow(spacing: AppSpace.md, children: [
              rateField(_usd, '1 USD = ? PKR', _usdError,
                  () => setState(() => _usdError = null)),
              rateField(_sar, '1 SAR = ? PKR', _sarError,
                  () => setState(() => _sarError = null)),
            ]),
            const SizedBox(height: AppSpace.md),
            AdaptiveRow(spacing: AppSpace.md, children: [
              rateField(_gbp, '1 GBP = ? PKR', _gbpError,
                  () => setState(() => _gbpError = null)),
              rateField(_aed, '1 AED = ? PKR', _aedError,
                  () => setState(() => _aedError = null)),
            ]),
          ],
        ),
    );
  }
}

/// Bank account details shown to customers at checkout (settings/payment).
class _PaymentDetailsCard extends ConsumerStatefulWidget {
  const _PaymentDetailsCard();

  @override
  ConsumerState<_PaymentDetailsCard> createState() =>
      _PaymentDetailsCardState();
}

class _PaymentDetailsCardState extends ConsumerState<_PaymentDetailsCard> {
  final _bank = TextEditingController();
  final _title = TextEditingController();
  final _iban = TextEditingController();
  bool _loaded = false;
  bool _saving = false;

  @override
  void dispose() {
    _bank.dispose();
    _title.dispose();
    _iban.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(adminRepoProvider).savePayment({
        'bankName': _bank.text.trim(),
        'accountTitle': _title.text.trim(),
        'iban': _iban.text.trim(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('Payment details saved — live at checkout now.')));
      }
    } catch (e) {
      // Denied-aware wording like every sibling card — the raw
      // exception told a non-super admin nothing actionable
      // (az-audit 2026-12-07).
      if (mounted) {
        final denied = e.toString().contains('permission-denied');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: Text(denied
                ? 'Nothing was saved — your account does not have '
                    'permission to change payment details.'
                : 'Nothing was saved. Check your connection and '
                    'try again.')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // The answer is there with a value and also when nothing was ever
    // saved; until then a save would write blanks over the live details.
    final saved = ref.watch(paymentSettingsProvider);
    final settings = saved.value;
    if (!_loaded && settings != null) {
      _bank.text = settings['bankName'] as String? ?? '';
      _title.text = settings['accountTitle'] as String? ?? '';
      _iban.text = settings['iban'] as String? ?? '';
      _loaded = true;
    }
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CardHeader(
              'Bank Transfer Details',
              FilledButton.icon(
                onPressed: _saving || !saved.hasValue ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(_saving
                    ? 'Saving…'
                    : saved.hasValue
                        ? 'Save payment details'
                        : saved.hasError
                            ? 'The saved details could not be loaded'
                            : 'Loading the saved details…'),
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
                'Shown to customers on the booking page. Leave empty to '
                'share details on WhatsApp instead.',
                style: AppType.bodySmall()),
            const SizedBox(height: AppSpace.lg),
            TextField(
                controller: _bank,
                decoration: const InputDecoration(
                    labelText: 'Bank name (e.g. Meezan Bank)')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: _title,
                decoration: const InputDecoration(
                    labelText:
                        'Account title (MavensFly Travel And Tours Pvt Ltd)')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: _iban,
                decoration:
                    const InputDecoration(labelText: 'IBAN / Account no.')),
            const SizedBox(height: AppSpace.md),
            Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Card payments',
                        style: AppType.h3().copyWith(fontSize: 15)),
                    Text(
                        'Turn on once your PayFast merchant account is '
                        'live. Off = shown as "Coming soon" at checkout.',
                        style: AppType.bodySmall()),
                  ],
                ),
              ),
              Switch(
                value: (settings?['cardEnabled'] as bool?) ?? false,
                activeThumbColor: cc.gold600,
                // Immediate-save switch: a failed write used to be
                // invisible and the switch silently snapped back
                // (tiny-things NEW-09).
                onChanged: (v) => runGuarded(
                    context,
                    () => ref
                        .read(adminRepoProvider)
                        .savePayment({'cardEnabled': v}),
                    success: v
                        ? 'Card payments on — live at checkout.'
                        : 'Card payments off — shown as "Coming soon".'),
              ),
            ]),
          ],
        ),
    );
  }
}

/// Settings' first card: the rate table in one line, and the way into
/// Settings › Currencies and rates (multi-currency step 1, design 4.3).
class CurrencyRatesSettingsCard extends ConsumerWidget {
  const CurrencyRatesSettingsCard(
      {super.key, required this.onOpen, this.clock});

  final VoidCallback onOpen;

  /// Now, for the 7-day state. Defaults to the device clock.
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final table = ref.watch(rateTableProvider);
    final now = (clock ?? DateTime.now)();
    final quiet = AppType.bodySmall(color: cc.textSecondary);
    final Widget status;
    if (table.hasError) {
      status = Text(
          'The rates could not be loaded: ${rateReadReason(table.error!)}. '
          'Check the connection and open this page again.',
          style: AppType.bodySmall(color: cc.error));
    } else if (!table.hasValue) {
      status = Text('Loading rates…', style: quiet);
    } else if (!table.requireValue.isLive) {
      status = Text(
          'No rates yet. New quotations start at ROE 77 and the desk uses '
          'its old table until the first rates are saved.',
          style: quiet);
    } else {
      final t = table.requireValue;
      final due = kRateCurrencies
          .any((c) => isRateStale(t.rows[c]?.reviewed.when, now));
      final inForce = [
        for (final c in kRateCurrencies)
          '$c ${t.rows[c] == null ? '—' : formatRate(t.rows[c]!.agency)}',
      ].join(' · ');
      status = Text.rich(TextSpan(
        style: AppType.bodySmall(color: cc.textPrimary)
            .copyWith(fontWeight: FontWeight.w600),
        children: [
          TextSpan(text: 'Agency ROE in force: $inForce'),
          if (due)
            TextSpan(
                text: ' · Review due', style: TextStyle(color: cc.warning)),
        ],
      ));
    }
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.smd,
            runSpacing: AppSpace.sm,
            children: [
              Text('Currencies and rates',
                  style: AppType.h3().copyWith(fontSize: 18)),
              FilledButton.icon(
                onPressed: onOpen,
                icon: const Icon(Icons.currency_exchange, size: 16),
                label: const Text('Open'),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Text(
              'One rate table for the whole system: the market rate and the '
              'agency ROE for SAR, USD and AED, with every change kept.',
              style: quiet),
          const SizedBox(height: AppSpace.sm),
          status,
        ],
      ),
    );
  }
}

/// A settings card's title with its Save pinned beside it (layout
/// restructure §2.14), or under it where the two do not fit on one line:
/// at 390 px "WhatsApp & Push Notifications" beside its button broke as
/// "Not ifications".
class _CardHeader extends StatelessWidget {
  const _CardHeader(this.title, this.action);

  final String title;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final text = Text(title, style: AppType.h3().copyWith(fontSize: 18));
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth >= 520) {
        return Row(children: [
          Expanded(child: text),
          const SizedBox(width: AppSpace.sm),
          action,
        ]);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          text,
          const SizedBox(height: AppSpace.sm),
          action,
        ],
      );
    });
  }
}

class AdminSettingsSection extends ConsumerStatefulWidget {
  const AdminSettingsSection({super.key});

  @override
  ConsumerState<AdminSettingsSection> createState() =>
      _AdminSettingsSectionState();
}

class _AdminSettingsSectionState
    extends ConsumerState<AdminSettingsSection> {
  bool _busy = false;
  String? _message;

  // Section chips + scroll-to-section (layout restructure §2.14):
  // display only — the chips scroll the one column and highlight
  // where the operator is; every card keeps its own save.
  final _scroll = ScrollController();
  final _sectionKeys = [for (var i = 0; i < 7; i++) GlobalKey()];
  int _activeSection = 0;
  static const _sectionLabels = [
    'Currencies and rates',
    'Brand Logo',
    'Payment',
    'Website rates',
    'Notifications',
    'Tracking',
    'Coming next',
  ];

  /// The website display rates card, in [_sectionKeys].
  static const _websiteRatesSection = 3;

  /// Settings › Currencies and rates is a sub-page: while it is open it
  /// stands in place of this body, and its back button returns here
  /// (multi-currency step 1, design 4.1). The shell, the rail and the
  /// "Settings" highlight stay as they are.
  bool _ratesOpen = false;

  void _openRates() => setState(() => _ratesOpen = true);

  /// Back from the rates page, to the top of Settings.
  void _closeRates() => setState(() {
        _ratesOpen = false;
        _activeSection = 0;
      });

  /// "Open Website display rates" on the rates page: back to Settings,
  /// scrolled to that card once it is laid out again.
  void _openWebsiteRates() {
    _closeRates();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _jumpTo(_websiteRatesSection);
    });
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!mounted) return;
    var active = 0;
    for (var i = 0; i < _sectionKeys.length; i++) {
      final ctx = _sectionKeys[i].currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      // The last section whose top has passed near the viewport
      // top is the one being read.
      if (box.localToGlobal(Offset.zero).dy < 220) active = i;
    }
    if (active != _activeSection) {
      setState(() => _activeSection = active);
    }
  }

  void _jumpTo(int i) {
    setState(() => _activeSection = i);
    final ctx = _sectionKeys[i].currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          alignment: 0);
    }
  }

  Future<void> _pickLogo() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      const typeGroup = XTypeGroup(
        label: 'Images',
        extensions: ['png', 'jpg', 'jpeg', 'webp'],
      );
      final file = await openFile(acceptedTypeGroups: [typeGroup]);
      if (file == null) {
        setState(() => _busy = false);
        return;
      }
      final bytes = await file.readAsBytes();
      // Firestore documents cap at ~1 MB; keep a healthy margin.
      if (bytes.length > 600 * 1024) {
        setState(() {
          _busy = false;
          _message =
              'Image is too large (max 600 KB). Please use a smaller '
              'PNG — ideally a transparent logo around 1000px wide.';
        });
        return;
      }
      final mime = file.name.toLowerCase().endsWith('.png')
          ? 'image/png'
          : file.name.toLowerCase().endsWith('.webp')
              ? 'image/webp'
              : 'image/jpeg';
      final dataUri = 'data:$mime;base64,${base64Encode(bytes)}';
      await ref
          .read(adminRepoProvider)
          .saveBranding({'logoData': dataUri, 'updatedAt': DateTime.now().toUtc().toIso8601String()});
      setState(() => _message = 'Logo updated — live everywhere.');
    } catch (e) {
      setState(() => _message = 'Upload failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetLogo() async {
    setState(() => _busy = true);
    try {
      await ref.read(adminRepoProvider).saveBranding({'logoData': null});
      setState(() => _message = 'Reverted to the default logo.');
    } catch (e) {
      // No catch before: a failed reset looked identical to a good
      // one (tiny-things NEW-01).
      if (mounted) {
        setState(() => _message = e
                .toString()
                .contains('permission-denied')
            ? 'Nothing was saved — your account does not have '
                'permission to change the logo.'
            : 'Reset failed. Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: _ratesOpen
          ? CurrencyRatesScreen(
              onBack: _closeRates,
              onOpenWebsiteRates: _openWebsiteRates,
            )
          : Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionToolbar(
            title: 'Settings',
            subtitle: 'Currencies and rates, brand logo, payment details, '
                'website display rates, notifications and tracking. '
                'Website settings go live on the site as soon as they are '
                'saved.',
          ),
          const SizedBox(height: AppSpace.smd),
          SegmentedFilter(
            options: [
              for (final label in _sectionLabels) SegmentedOption(label),
            ],
            selectedIndex: _activeSection,
            onChanged: _jumpTo,
          ),
          const SizedBox(height: AppSpace.smd),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KeyedSubtree(
                      key: _sectionKeys[0],
                      child: CurrencyRatesSettingsCard(onOpen: _openRates),
                    ),
                    const SizedBox(height: AppSpace.xl),
                    KeyedSubtree(
                      key: _sectionKeys[1],
                      child: AdminPanel(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Brand Logo',
                      style: AppType.h3().copyWith(fontSize: 18)),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                      'Shown in the website header, footer, mobile menu '
                      'and loading screen. Use a transparent PNG, up to '
                      '600 KB.',
                      style: AppType.bodySmall()),
                  const SizedBox(height: AppSpace.lg),
                  // Wrap, not Row: two logo previews side by side
                  // need ~400px and overflowed a 390px phone instead
                  // of stacking.
                  Wrap(
                    spacing: AppSpace.md,
                    runSpacing: AppSpace.sm,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(AppSpace.md),
                        decoration: BoxDecoration(
                          border: Border.all(color: cc.line),
                          borderRadius:
                              BorderRadius.circular(AppRadius.sm),
                        ),
                        child: const BrandLogo(height: 56),
                      ),
                      Container(
                        padding: const EdgeInsets.all(AppSpace.md),
                        decoration: BoxDecoration(
                          gradient: AppColors.inkGradient,
                          borderRadius:
                              BorderRadius.circular(AppRadius.sm),
                        ),
                        child:
                            const BrandLogo(height: 56, onDark: true),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.lg),
                  Wrap(spacing: AppSpace.md, runSpacing: AppSpace.sm,
                      children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : _pickLogo,
                      icon: const Icon(Icons.upload_file),
                      label: Text(
                          _busy ? 'Working…' : 'Upload new logo'),
                    ),
                    OutlinedButton(
                      onPressed: _busy ? null : _resetLogo,
                      child: const Text('Reset to default'),
                    ),
                  ]),
                  if (_message != null) ...[
                    const SizedBox(height: AppSpace.md),
                    Text(_message!,
                        style: AppType.bodySmall(
                            color: cc.ink600)),
                  ],
                ],
              ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.xl),
                    KeyedSubtree(
                        key: _sectionKeys[2],
                        child: const _PaymentDetailsCard()),
                    const SizedBox(height: AppSpace.xl),
                    KeyedSubtree(
                        key: _sectionKeys[_websiteRatesSection],
                        child: const _CurrencyRatesCard()),
                    const SizedBox(height: AppSpace.xl),
                    KeyedSubtree(
                        key: _sectionKeys[4],
                        child: const _NotificationsCard()),
                    const SizedBox(height: AppSpace.xl),
                    KeyedSubtree(
                        key: _sectionKeys[5],
                        child: const _MarketingTrackingCard()),
                    const SizedBox(height: AppSpace.xl),
                    const BackupCard(),
                    const SizedBox(height: AppSpace.xl),
                    const LeadLockCard(),
                    const SizedBox(height: AppSpace.xl),
                    const DepartmentRecordsCard(),
                    const SizedBox(height: AppSpace.xl),
                    const HotelStaysRepairCard(),
                    const SizedBox(height: AppSpace.xl),
                    const EraseDataCard(),
                    const SizedBox(height: AppSpace.xl),
                    KeyedSubtree(
                      key: _sectionKeys[6],
                      child: AdminPanel(
                        padding: const EdgeInsets.all(AppSpace.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Coming next',
                                style: AppType.h3().copyWith(fontSize: 18)),
                            const SizedBox(height: AppSpace.sm),
                            Text(
                                '• Multi-language content\n'
                                'Website display rates and PayFast card payments '
                                'are live above — this panel listed them as '
                                'upcoming long after they shipped.',
                                style: AppType.bodySmall()),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// WhatsApp (Twilio) + push delivery controls (settings/notifications).
/// Twilio SECRETS are never stored here — they live in Cloud Function
/// secrets; this card only holds routing preferences.
class _NotificationsCard extends ConsumerStatefulWidget {
  const _NotificationsCard();

  @override
  ConsumerState<_NotificationsCard> createState() =>
      _NotificationsCardState();
}

class _NotificationsCardState extends ConsumerState<_NotificationsCard> {
  final _ceoWhatsApp = TextEditingController();
  bool _whatsappEnabled = true;
  bool _pushEnabled = true;
  bool _emailEnabled = true;
  Set<String> _mutedTypes = {};
  bool _loaded = false;
  bool _saving = false;

  @override
  void dispose() {
    _ceoWhatsApp.dispose();
    super.dispose();
  }

  Future<void> _saveNotifications() async {
    setState(() => _saving = true);
    try {
      await ref.read(adminRepoProvider).saveSettings('notifications', {
        'whatsappEnabled': _whatsappEnabled,
        'pushEnabled': _pushEnabled,
        'emailEnabled': _emailEnabled,
        'ceoWhatsApp': _ceoWhatsApp.text.trim(),
        'mutedTypes': _mutedTypes.toList()..sort(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Notification settings saved.')));
      }
    } catch (e) {
      // No catch before: a denied save (incl. the CEO
      // WhatsApp number) looked exactly like success
      // (tiny-things NEW-01).
      if (mounted) {
        final denied = e.toString().contains('permission-denied');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: Text(denied
                ? 'Nothing was saved — your '
                    'account does not have '
                    'permission to change '
                    'notification settings.'
                : 'Nothing was saved. Check '
                    'your connection and try '
                    'again.')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Says out loud when the mute list is swallowing deliveries.
  ///
  /// Three states, because they are three different problems:
  ///
  ///   everything muted  the system is silent. This is the one that ran
  ///                     on production for days behind two switches that
  ///                     both said ON.
  ///   some muted        useful information, not an alarm.
  ///   none muted        nothing to say.
  Widget _muteBanner() {
    final muted = _mutedTypes.length;
    if (muted == 0) return const SizedBox.shrink();
    final all = muted >= kNotificationEvents.length;
    final channelsOn = _whatsappEnabled || _pushEnabled;
    final colour = all ? cc.error : cc.warning;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      padding: const EdgeInsets.all(AppSpace.smd),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: .08),
        border: Border.all(color: colour.withValues(alpha: .45)),
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(all ? Icons.notifications_off : Icons.warning_amber_rounded,
            size: 18, color: colour),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    all
                        ? 'Every event type is muted. Nothing goes out on '
                            'WhatsApp, push or email. The in-app centre '
                            'still records every event.'
                        : '$muted of ${kNotificationEvents.length} event '
                            'types are muted: no WhatsApp, push or email '
                            'for them. The in-app centre still records '
                            'them.',
                    style: AppType.bodySmall(color: colour)
                        .copyWith(fontWeight: FontWeight.w700)),
                if (channelsOn) ...[
                  const SizedBox(height: 2),
                  Text(
                      'The switches above say '
                      '${[
                        if (_whatsappEnabled) 'WhatsApp',
                        if (_pushEnabled) 'push',
                      ].join(' and ')} '
                      '${_whatsappEnabled && _pushEnabled ? "are" : "is"} '
                      'on. A channel switch cannot override a mute — the '
                      'mute wins, silently, and that is what this banner '
                      'exists to stop.',
                      style: AppType.bodySmall(color: cc.textSecondary)
                          .copyWith(fontSize: 12)),
                ],
              ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(notificationSettingsProvider).value;
    if (!_loaded && settings != null) {
      _loaded = true;
      _ceoWhatsApp.text = settings['ceoWhatsApp'] as String? ?? '';
      _whatsappEnabled = settings['whatsappEnabled'] as bool? ?? true;
      _pushEnabled = settings['pushEnabled'] as bool? ?? true;
      _emailEnabled = settings['emailEnabled'] as bool? ?? true;
      _mutedTypes = {
        for (final t in (settings['mutedTypes'] as List? ?? const []))
          t.toString()
      };
    }
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CardHeader(
              'WhatsApp & Push Notifications',
              FilledButton.icon(
                onPressed: _saving ? null : _saveNotifications,
                icon: const Icon(Icons.save_outlined, size: 16),
                label: Text(
                    _saving ? 'Saving…' : 'Save notification settings'),
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
                'Delivery runs on the API server (the outbox listener '
                'and its three-minute sweep). WhatsApp messages go to '
                'the CEO number below and to staff whose mobile number '
                'is verified. Twilio credentials are entered on Admin › '
                'Twilio / WhatsApp Setup — never here.',
                style: AppType.bodySmall()),
            const SizedBox(height: AppSpace.md),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              activeThumbColor: cc.gold600,
              title: Text('WhatsApp notifications (Twilio)',
                  style: AppType.body()),
              value: _whatsappEnabled,
              onChanged: (v) => setState(() => _whatsappEnabled = v),
            ),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              activeThumbColor: cc.gold600,
              title:
                  Text('Mobile push notifications', style: AppType.body()),
              // Honest about what exists: push sends to a token the
              // mobile app would register, and there is no mobile app.
              subtitle: Text('Needs the mobile app — not live yet.',
                  style: AppType.bodySmall(color: cc.textTertiary)),
              value: _pushEnabled,
              onChanged: (v) => setState(() => _pushEnabled = v),
            ),
            // The third kill switch both resolvers already honour; no
            // screen could set it, so once email was on for a few
            // events there was no one-switch way to stop it.
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              activeThumbColor: cc.gold600,
              title: Text('Email notifications', style: AppType.body()),
              value: _emailEnabled,
              onChanged: (v) => setState(() => _emailEnabled = v),
            ),
            const SizedBox(height: AppSpace.sm),
            TextField(
              controller: _ceoWhatsApp,
              decoration: const InputDecoration(
                  labelText: 'CEO WhatsApp number (always notified)',
                  hintText: '+92 300 1234567'),
            ),
            const SizedBox(height: AppSpace.md),
            // The event × channel matrix: which events exist, who they
            // reach and how loudly. The owner's word is final there —
            // a member of staff may turn a channel down for themselves
            // and can never turn one back on.
            OutlinedButton.icon(
              icon: const Icon(Icons.tune, size: 16),
              label: const Text('Event & channel matrix'),
              onPressed: () => showNotifyMatrix(context),
            ),
            const SizedBox(height: AppSpace.md),
            // The server-side mute list: a muted event type is dropped
            // ENTIRELY (WhatsApp, push and outbox) — stronger than the
            // per-template WhatsApp switch, which only silences that
            // one channel.
            //
            // ── WHY THIS SECTION SHOUTS ─────────────────────────────
            //
            // On 23 August 2026 every one of these twenty chips was
            // selected on production, while the WhatsApp switch above
            // said ON and the push switch said ON. The switches
            // promised delivery; the mute list swallowed all of it, and
            // nothing on the screen said so.
            //
            // `mutedTypes` is seeded NOWHERE in this codebase — it
            // reads as `[]` when absent, so no migration and no default
            // wrote that state. It was typed, on this screen, by
            // somebody who reasonably read a row of selected chips as
            // "these are the ones I want".
            //
            // The list is not changed here. WHICH events go loud is the
            // owner's decision. What is fixed is that the screen can no
            // longer let anybody believe notifications are on while
            // everything is muted.
            _muteBanner(),
            Text('Muted event types', style: AppType.body()),
            const SizedBox(height: 4),
            Text(
                'A muted event is not delivered on WhatsApp, push or '
                'email. The in-app centre still records it — the record '
                'of what happened is not something a mute removes. The '
                'switches above cannot override this.',
                style:
                    AppType.bodySmall(color: cc.textTertiary)),
            const SizedBox(height: AppSpace.sm),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final ev in kNotificationEvents)
                  () {
                    final muted = _mutedTypes.contains(ev.id);
                    // The chip says what it IS, not what selecting it
                    // would do. A bare label plus a highlight is the
                    // ambiguity that caused this.
                    return FilterChip(
                      avatar: Icon(
                          muted
                              ? Icons.notifications_off
                              : Icons.notifications_active_outlined,
                          size: 15,
                          color: muted
                              ? cc.error
                              : cc.success),
                      label: Text('${ev.label} — ${muted ? "MUTED" : "on"}',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: muted
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: muted
                                  ? cc.error
                                  : cc.textSecondary)),
                      selected: muted,
                      selectedColor: cc.error.withValues(alpha: .10),
                      checkmarkColor: cc.error,
                      showCheckmark: false,
                      tooltip: muted
                          ? 'Nothing is delivered for "${ev.label}". '
                              'Click to deliver it again.'
                          : 'Delivered normally. Click to mute it.',
                      onSelected: (v) => setState(() {
                        if (v) {
                          _mutedTypes.add(ev.id);
                        } else {
                          _mutedTypes.remove(ev.id);
                        }
                      }),
                    );
                  }(),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            // "Everything else" is a LITERAL type, not a catch-all.
            //
            // `general` is the default `type` on `pushNotification`, so
            // muting it silences notifications that carry that word and
            // nothing else. It is ALSO the fallback `notificationEventById`
            // returns for an unknown id, which is how it came to read as
            // "and all the rest" — two jobs, one label, and the label
            // describes the wrong one.
            Text(
                '"Everything else" is one type, not a catch-all: it '
                'covers notifications stamped "general" and no others. '
                'Muting it does not mute the nineteen above — but the '
                'booking alerts (confirmed, cancelled, deadline about to '
                'pass, task overdue, approaching travel) carry that word, '
                'so muting it silences them. Switch those off one by one '
                'in the notification matrix instead.',
                style: AppType.bodySmall(color: cc.textTertiary)),
          ],
        ),
    );
  }
}


/// Marketing & Tracking (settings/marketing): the Meta Pixel ID that
/// arms conversion tracking for paid campaigns.
///
/// The pixel is loaded ONLY when an ID is saved here — the storefront
/// ships no Meta script otherwise. GA4 needs no field: it runs through
/// Firebase Analytics automatically. WhatsApp taps report as `Contact`,
/// form submissions as `Lead`, and each in-app navigation as `PageView`.
class _MarketingTrackingCard extends ConsumerStatefulWidget {
  const _MarketingTrackingCard();

  @override
  ConsumerState<_MarketingTrackingCard> createState() =>
      _MarketingTrackingCardState();
}

class _MarketingTrackingCardState
    extends ConsumerState<_MarketingTrackingCard> {
  final _pixelId = TextEditingController();
  final _gtmId = TextEditingController();
  bool _loaded = false;
  bool _loadFailed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    FirebaseFirestore.instance.doc('settings/marketing').get().then((d) {
      if (!mounted || _loaded) return;
      _pixelId.text = (d.data()?['metaPixelId'] as String?) ?? '';
      _gtmId.text = (d.data()?['gtmId'] as String?) ?? '';
      setState(() => _loaded = true);
    }).catchError((_) {
      // Was silent: a failed load left both fields blank, and Save
      // then wrote those blanks over the live Pixel/GTM IDs — with
      // the server read-back happily confirming the wipe
      // (az-audit 2026-12-07). Saving stays blocked until a load
      // has actually landed.
      if (mounted) setState(() => _loadFailed = true);
    });
  }

  @override
  void dispose() {
    _pixelId.dispose();
    _gtmId.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final id = _pixelId.text.trim();
    final gtm = _gtmId.text.trim().toUpperCase();
    // (Was r'...\$' — a raw string, so the backslash-dollar matched a
    // LITERAL dollar sign and no real container ID could ever pass.)
    if (gtm.isNotEmpty && !RegExp(r'^GTM-[A-Z0-9]{4,10}$').hasMatch(gtm)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: cc.error,
          content: Text('A GTM container ID looks like GTM-XXXXXXX — copy '
              'it from Tag Manager.')));
      return;
    }
    if (id.isNotEmpty && !RegExp(r'^[0-9]{5,20}$').hasMatch(id)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: cc.error,
          content: Text('A Meta Pixel ID is numbers only — copy it from '
              'Meta Events Manager.')));
      return;
    }
    setState(() => _saving = true);
    try {
      // SERVER-ACKNOWLEDGED save (live incident, 14 Aug 2026): a tab in
      // the wedged-persistence state queues writes that never reach the
      // network while its reads look perfectly healthy — four saves
      // vanished with no error. So this save is only reported as saved
      // after the value is READ BACK FROM THE SERVER; a write that
      // hangs in a dead local queue times out into a loud, actionable
      // error instead of a silent loss.
      await ref
          .read(adminRepoProvider)
          .saveSettings('marketing', {'metaPixelId': id, 'gtmId': gtm})
          .timeout(const Duration(seconds: 10));
      final back = await FirebaseFirestore.instance
          .doc('settings/marketing')
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 10));
      final savedPixel = (back.data()?['metaPixelId'] as String?) ?? '';
      final savedGtm = (back.data()?['gtmId'] as String?) ?? '';
      if (savedPixel != id || savedGtm != gtm) {
        throw StateError('server returned different values — '
            'pixel "$savedPixel", GTM "$savedGtm"');
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Saved — verified on the server. '
                '${id.isEmpty ? 'No Meta Pixel' : 'Pixel $id'} · '
                '${gtm.isEmpty ? 'no GTM' : gtm} — tracking arms on '
                'the next page load.')));
      }
    } on TimeoutException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            duration: Duration(seconds: 10),
            // Persistence is disabled app-wide, so the multi-tab lock
            // wedge this used to describe cannot occur — telling the
            // operator to close other tabs sends them chasing a
            // condition that no longer exists. An unconfirmed save is
            // now simply an unconfirmed save.
            content: Text('Save NOT confirmed by the server — it may '
                'not have been stored. Check your connection and save '
                'again.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            duration: const Duration(seconds: 10),
            content: Text('Save FAILED: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text('Marketing & Tracking',
                    style: AppType.h3().copyWith(fontSize: 18)),
              ),
              FilledButton.icon(
                // Blocked until the saved IDs have loaded — saving
                // over fields that never loaded would blank the
                // live tracking (az-audit 2026-12-07).
                onPressed: _saving || !_loaded ? null : _save,
                icon: const Icon(Icons.track_changes_outlined, size: 16),
                label: Text(_saving
                    ? 'Saving…'
                    : !_loaded
                        ? 'Loading saved IDs…'
                        : 'Save tracking settings'),
              ),
            ]),
            const SizedBox(height: AppSpace.sm),
            if (_loadFailed) ...[
              Text(
                  'The saved tracking IDs could not be loaded, so '
                  'saving is paused — it would overwrite them with '
                  'blanks. Check your connection and reopen Settings.',
                  style: AppType.bodySmall(color: cc.error)),
              const SizedBox(height: AppSpace.sm),
            ],
            Text(
                'Paste your Meta Pixel ID to track ad conversions: '
                'WhatsApp taps count as Contact, form submissions as '
                'Lead, page views as PageView. Leave empty to load no '
                'Meta script at all. Google Analytics 4 is always on '
                'through Firebase.',
                style: AppType.bodySmall()),
            const SizedBox(height: AppSpace.md),
            TextField(
              controller: _pixelId,
              decoration: const InputDecoration(
                  labelText: 'Meta Pixel ID',
                  helperText:
                      'Meta Events Manager -> Data sources -> your pixel '
                      '(numbers only)'),
            ),
            const SizedBox(height: AppSpace.md),
            TextField(
              controller: _gtmId,
              decoration: const InputDecoration(
                  labelText: 'Google Tag Manager container ID',
                  helperText: 'Looks like GTM-XXXXXXX. Tags added inside '
                      'GTM go live without another app deploy. Empty = '
                      'no GTM script loads.'),
            ),
          ],
        ),
    );
  }
}
