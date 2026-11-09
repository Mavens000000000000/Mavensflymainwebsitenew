import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/bank_accounts_section.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/package_card.dart'
    show PriceText, formatPkr;
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../data/cms_providers.dart';
import '../../data/content/content_models.dart';
import '../../data/content/visa_countries_data.dart';
import '../../data/models/booking.dart';
import '../../data/repositories.dart';

class _UploadedDoc {
  const _UploadedDoc(this.fileName, this.bytes, this.mime);
  final String fileName;
  final Uint8List bytes;
  final String mime;
}

/// Visa application wizard (/apply-visa/:slug) — mirrors the package
/// booking flow the owner approved: application details → documents
/// (requirements set by admin per visa) → payment → confirmation.
/// Files a Visa-department booking the CRM quotes from.
class VisaApplyScreen extends ConsumerStatefulWidget {
  const VisaApplyScreen({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<VisaApplyScreen> createState() =>
      _VisaApplyScreenState();
}

class _VisaApplyScreenState extends ConsumerState<VisaApplyScreen> {
  final _formKey = GlobalKey<FormState>();
  final _travelersCtrl = TextEditingController(text: '1');
  final _phone = TextEditingController();
  final _email = TextEditingController();

  int _step = 0;
  int _tier = 0;
  final Map<String, _UploadedDoc> _docs = {};
  bool _payLater = true;
  Uint8List? _receiptBytes;
  String? _receiptName;
  bool _docsViaWhatsApp = false;
  bool _submitting = false;
  String? _confirmedId;

  /// The MF-REQ-… reference the application was filed with — what staff
  /// see in the CRM and what the tracker answers to. (Was: the raw
  /// Firestore document id, which nobody else uses.)
  String _confirmedRef = '';

  int get _travelers =>
      (int.tryParse(_travelersCtrl.text.trim()) ?? 1).clamp(1, 99);

  @override
  void dispose() {
    _travelersCtrl.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  // ---- upload helpers (same constraints as the booking wizard) ----------

  String? _lastPickedName;

  Future<Uint8List?> _pickFile() async {
    const grp = XTypeGroup(
        label: 'Images or PDF',
        extensions: ['png', 'jpg', 'jpeg', 'webp', 'pdf']);
    final file = await openFile(acceptedTypeGroups: const [grp]);
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.length > 600 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('File too large — please keep it under 600 KB.')));
      }
      return null;
    }
    _lastPickedName = file.name;
    return bytes;
  }

  String _mimeFor(String name) {
    final n = name.toLowerCase();
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.webp')) return 'image/webp';
    if (n.endsWith('.pdf')) return 'application/pdf';
    return 'image/jpeg';
  }

  Future<void> _pickDoc(String requirement) async {
    final bytes = await _pickFile();
    if (bytes == null) return;
    setState(() {
      _docs[requirement] = _UploadedDoc(
          _lastPickedName ?? 'document', bytes,
          _mimeFor(_lastPickedName ?? ''));
    });
  }

  // ---- step gating -------------------------------------------------------

  String? _stepBlocker(VisaCountry v) {
    switch (_step) {
      case 0:
        if (!_formKey.currentState!.validate()) {
          return 'Please complete the highlighted fields.';
        }
        return null;
      case 1:
        if (_docsViaWhatsApp) return null;
        final missing =
            v.requirements.where((r) => !_docs.containsKey(r)).length;
        return missing == 0
            ? null
            : 'Please upload all required documents ($missing remaining).';
      default:
        if (!_payLater && _receiptBytes == null) {
          return 'Please attach your bank transfer receipt, or choose '
              '"Decide with our team".';
        }
        return null;
    }
  }

  // ---- submit ------------------------------------------------------------

  Future<void> _submit(VisaCountry v) async {
    setState(() => _submitting = true);
    final tier = v.tiers.isEmpty ? null : v.tiers[_tier];
    final total = (tier?.pricePkr ?? 0) * _travelers;
    String? receiptData;
    if (_receiptBytes != null) {
      receiptData = 'data:${_mimeFor(_receiptName ?? '')};base64,'
          '${base64Encode(_receiptBytes!)}';
    }
    final booking = Booking(
      packageId: 'visa-${v.slug}',
      packageTitle:
          '${v.country} Visa${tier == null ? '' : ' — ${tier.label}'}',
      dept: 'visas',
      // No name field per owner: the WhatsApp number identifies the lead.
      customerName: _phone.text.trim(),
      phone: _phone.text.trim(),
      email: _email.text.trim().isEmpty ? null : _email.text.trim(),
      travelers: _travelers,
      status: BookingStatus.paymentReview,
      paymentMethod: PaymentMethod.bankTransfer,
      receiptUrl: receiptData ??
          (_payLater ? 'Payment: decide with team after quote' : null),
      totalPkr: total,
    );
    try {
      final actions = ref.read(customerActionsProvider);
      final id = await actions.createBooking(booking);
      // Documents upload IN PARALLEL (they used to go one round-trip
      // at a time — four documents was four serial large writes). Each
      // is its own Firestore document, so nothing orders them.
      await Future.wait([
        for (final entry in _docs.entries)
          actions.addBookingDocument(id, {
            'title': entry.key,
            'fileName': entry.value.fileName,
            'data': 'data:${entry.value.mime};base64,'
                '${base64Encode(entry.value.bytes)}',
            'uploadedAt': DateTime.now().toUtc().toIso8601String(),
          }),
        if (_docsViaWhatsApp &&
            v.requirements.any((r) => !_docs.containsKey(r)))
          actions.addBookingDocument(id, {
            'title': 'Documents via WhatsApp',
            'fileName':
                'Customer will send remaining documents on WhatsApp.',
            'uploadedAt': DateTime.now().toUtc().toIso8601String(),
          }),
      ]);
      if (mounted) {
        setState(() {
          _confirmedId = id;
          _confirmedRef = booking.requestRef;
        });
      }
    } on BackendOfflineException {
      await openWhatsApp(service: 'visa',
        message: 'Assalam o Alaikum! I want to apply for the '
            '${v.country} visa${tier == null ? '' : ' (${tier.label})'} '
            'for $_travelers traveler${_travelers == 1 ? '' : 's'}. '
            'WhatsApp: ${_phone.text.trim()}.',
      );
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

  // ---- build -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final live = ref.watch(visaProductsProvider).value ?? const [];
    final v = live.where((x) => x.slug == widget.slug).firstOrNull ??
        visaCountryBySlug(widget.slug);
    if (v == null) {
      return const Padding(
        padding: EdgeInsets.all(64),
        child: Center(child: Text('Visa not found.')),
      );
    }
    final tier = v.tiers.isEmpty ? null : v.tiers[_tier.clamp(0, v.tiers.length - 1)];
    final total = (tier?.pricePkr ?? 0) * _travelers;
    return Column(
      children: [
        PageHeader(
          eyebrow: 'Visa application',
          title: '${v.country} Visa',
          subtitle: v.visaType,
          imageUrl: v.imageUrl,
        ),
        const SizedBox(height: 40),
        ContentContainer(
          child: _confirmedId != null
              ? _Confirmation(
                  visa: v,
                  tierLabel: tier?.label,
                  reference: _confirmedRef,
                  travelers: _travelers,
                  total: total,
                  payLater: _payLater && _receiptBytes == null)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _StepIndicator(current: _step),
                    const SizedBox(height: AppSpace.lg),
                    Form(
                      key: _formKey,
                      child: AnimatedSwitcher(
                        duration: AppMotion.base,
                        child: KeyedSubtree(
                          key: ValueKey(_step),
                          child: switch (_step) {
                            0 => _buildDetailsStep(v),
                            1 => _buildDocsStep(v),
                            _ => _buildPaymentStep(v, total),
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.lg),
                    Row(
                      children: [
                        if (_step > 0)
                          OutlinedButton.icon(
                            onPressed: () => setState(() => _step--),
                            icon:
                                const Icon(Icons.arrow_back, size: 15),
                            label: const Text('Back'),
                          ),
                        const Spacer(),
                        GoldButton(
                          label: _submitting
                              ? 'Submitting…'
                              : _step == 2
                                  ? 'Submit Application'
                                  : 'Continue',
                          icon: _step == 2
                              ? Icons.send
                              : Icons.arrow_forward,
                          onPressed: () {
                            if (_submitting) return;
                            final err = _stepBlocker(v);
                            if (err != null) {
                              ScaffoldMessenger.of(context)
                                  .showSnackBar(
                                      SnackBar(content: Text(err)));
                              return;
                            }
                            if (_step < 2) {
                              setState(() => _step++);
                            } else {
                              _submit(v);
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }

  // ---- step 1: application details ---------------------------------------

  Widget _buildDetailsStep(VisaCountry v) {
    return _StepPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Your application', style: AppType.h2()),
          const SizedBox(height: AppSpace.sm),
          Text(
              'Processing: ${v.processingTime} · Stay: ${v.stayLength}',
              style: AppType.bodySmall(color: AppColors.textTertiary)),
          const SizedBox(height: AppSpace.lg),
          if (v.tiers.isNotEmpty) ...[
            Text('SELECT DURATION',
                style: AppType.eyebrow(color: AppColors.gold600)
                    .copyWith(fontSize: 10.5)),
            const SizedBox(height: AppSpace.sm),
            // Visa is charged as per the number of days of stay.
            for (final (i, t) in v.tiers.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                // Single-select price tier. `selected` is what tells a
                // screen-reader user which duration is currently chosen —
                // the fill colour alone does not.
                child: Semantics(
                  button: true,
                  selected: _tier == i,
                  child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => setState(() => _tier = i),
                    child: AnimatedContainer(
                      duration: AppMotion.fast,
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.md, vertical: 13),
                      decoration: BoxDecoration(
                        color: _tier == i
                            ? AppColors.ink50
                            : Colors.white,
                        borderRadius:
                            BorderRadius.circular(AppRadius.md),
                        border: Border.all(
                            color: _tier == i
                                ? AppColors.ink500
                                : AppColors.ink100,
                            width: _tier == i ? 1.6 : 1),
                      ),
                      child: Row(
                        children: [
                          Icon(
                              _tier == i
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              size: 18,
                              color: _tier == i
                                  ? AppColors.ink500
                                  : AppColors.ink100),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(t.label,
                                style: AppType.bodySmall().copyWith(
                                    fontWeight: FontWeight.w700)),
                          ),
                          PriceText(amount: t.pricePkr, size: 16),
                        ],
                      ),
                    ),
                  ),
                ),
                ),
              ),
            Text('Visa is charged as per the number of days of stay.',
                style: AppType.bodySmall(color: AppColors.textTertiary)
                    .copyWith(fontSize: 11.5)),
            const SizedBox(height: AppSpace.lg),
          ],
          TextFormField(
            controller: _travelersCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
                labelText: 'Number of travelers',
                hintText: 'Any group size — 1, 5, 20…'),
            validator: (val) {
              final n = int.tryParse((val ?? '').trim());
              return (n == null || n < 1)
                  ? 'Enter how many travelers need this visa'
                  : null;
            },
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpace.md),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
                labelText: 'Email address',
                hintText: 'youremail@gmail.com'),
            validator: (val) {
              final t = (val ?? '').trim();
              if (t.isEmpty) return null; // optional
              return (t.contains('@') && t.contains('.'))
                  ? null
                  : 'Enter a valid email';
            },
          ),
          const SizedBox(height: AppSpace.md),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
                labelText: 'WhatsApp number *',
                hintText: '+92 3XX XXXXXXX'),
            validator: (val) {
              final digits =
                  (val ?? '').replaceAll(RegExp(r'[^0-9]'), '');
              return digits.length < 10
                  ? 'Valid WhatsApp number required'
                  : null;
            },
          ),
        ],
      ),
    );
  }

  // ---- step 2: documents (admin-set per visa) ------------------------------

  Widget _buildDocsStep(VisaCountry v) {
    return _StepPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Required documents', style: AppType.h2()),
          const SizedBox(height: AppSpace.sm),
          Text(
            'These requirements are specific to the ${v.country} visa. '
            'Upload a clear photo or scan of each document.',
            style: AppType.bodySmall(),
          ),
          const SizedBox(height: AppSpace.lg),
          for (final r in v.requirements)
            _DocTile(
              title: r,
              uploaded: _docs[r],
              onPick: () => _pickDoc(r),
              onClear: () => setState(() => _docs.remove(r)),
            ),
          const SizedBox(height: AppSpace.md),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpace.md),
            decoration: BoxDecoration(
              color: AppColors.ink50,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.ink100),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.lock_outline,
                        size: 16, color: AppColors.ink500),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                          'Your documents are encrypted in transit, '
                          'visible only to our visa-processing team, '
                          'and deleted after processing on request.',
                          style: AppType.bodySmall(
                              color: AppColors.textSecondary)),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                TextButton.icon(
                  onPressed: () {
                    setState(() => _docsViaWhatsApp = true);
                    openWhatsApp(service: 'visa',
                        message:
                            'Assalam o Alaikum! I am applying for the '
                            '${v.country} visa online and would prefer '
                            'to send my documents here on WhatsApp.');
                  },
                  icon: Icon(
                      _docsViaWhatsApp ? Icons.check_circle : Icons.chat,
                      size: 16),
                  label: Text(_docsViaWhatsApp
                      ? 'Noted — send your documents on WhatsApp and '
                          'continue'
                      : 'Prefer WhatsApp? Send your documents to our '
                          'team instead'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---- step 3: payment -----------------------------------------------------

  Widget _buildPaymentStep(VisaCountry v, int total) {
    return _StepPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Payment', style: AppType.h2()),
          const SizedBox(height: AppSpace.sm),
          if (total > 0)
            Row(
              children: [
                Text('Total for $_travelers traveler'
                    '${_travelers == 1 ? '' : 's'}:  '),
                PriceText(amount: total, size: 22),
              ],
            )
          else
            Text('Your exact fee is confirmed in the written quote.',
                style: AppType.bodySmall()),
          const SizedBox(height: AppSpace.lg),
          _PayOption(
            selected: _payLater,
            title: 'Decide with our team (recommended)',
            caption:
                'Submit now — we confirm the exact fee on WhatsApp and '
                'share payment details with your quote.',
            icon: Icons.support_agent,
            onTap: () => setState(() => _payLater = true),
          ),
          const SizedBox(height: AppSpace.sm),
          _PayOption(
            selected: !_payLater,
            title: 'Bank transfer now',
            caption:
                'Transfer${total > 0 ? ' ${formatPkr(total)}' : ''} to '
                'our account and attach the receipt — verified by our '
                'team, usually same day.',
            icon: Icons.account_balance_outlined,
            onTap: () => setState(() => _payLater = false),
          ),
          if (!_payLater) ...[
            const SizedBox(height: AppSpace.md),
            const BankAccountsSection(),
            const SizedBox(height: AppSpace.md),
            OutlinedButton.icon(
              onPressed: () async {
                final bytes = await _pickFile();
                if (bytes == null) return;
                setState(() {
                  _receiptBytes = bytes;
                  _receiptName = _lastPickedName;
                });
              },
              icon: Icon(
                  _receiptBytes == null
                      ? Icons.upload_file
                      : Icons.check_circle,
                  size: 17,
                  color: _receiptBytes == null
                      ? null
                      : AppColors.success),
              label: Text(_receiptBytes == null
                  ? 'Attach bank transfer receipt'
                  : 'Receipt attached: ${_receiptName ?? ''}'),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              'Photo or PDF, up to 600 KB.',
              style: AppType.bodySmall(color: AppColors.textTertiary),
            ),
          ],
          const SizedBox(height: AppSpace.lg),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpace.md),
            decoration: BoxDecoration(
              color: AppColors.ink50,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.ink100),
            ),
            child: Wrap(
              spacing: AppSpace.md + 4,
              runSpacing: 8,
              children: [
                for (final (icon, label) in const [
                  (Icons.lock_outline, 'Secure checkout'),
                  // TODO(owner): licensed claim removed pending real DTS number.
                  (Icons.verified_outlined, 'Pvt Ltd company'),
                  (Icons.support_agent, '24/7 human support'),
                ])
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 15, color: AppColors.ink500),
                      const SizedBox(width: 6),
                      Text(label,
                          style: AppType.bodySmall(
                                  color: AppColors.textSecondary)
                              .copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600)),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---- widgets ---------------------------------------------------------------

class _StepPanel extends StatelessWidget {
  const _StepPanel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.lg + 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.ink200, width: 1.2),
        boxShadow: AppShadows.rest,
      ),
      child: child,
    );
  }
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.current});
  final int current;

  static const _labels = ['Application', 'Documents', 'Payment'];

  @override
  Widget build(BuildContext context) {
    final mobile = context.isMobile;
    return Row(
      children: [
        for (final (i, label) in _labels.indexed) ...[
          Column(
            children: [
              AnimatedContainer(
                duration: AppMotion.fast,
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient:
                      i <= current ? AppColors.goldGradient : null,
                  color: i <= current ? null : AppColors.ink50,
                  border: Border.all(
                      color: i <= current
                          ? Colors.transparent
                          : AppColors.ink100),
                ),
                child: i < current
                    ? const Icon(Icons.check,
                        size: 17, color: Colors.white)
                    : Text('${i + 1}',
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: i <= current
                                ? Colors.white
                                : AppColors.textTertiary)),
              ),
              if (!mobile) ...[
                const SizedBox(height: 6),
                Text(label,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: i == current
                            ? AppColors.ink800
                            : AppColors.textTertiary)),
              ],
            ],
          ),
          if (i < _labels.length - 1)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.symmetric(
                    horizontal: AppSpace.sm),
                color: i < current
                    ? AppColors.gold500
                    : AppColors.ink100,
              ),
            ),
        ],
      ],
    );
  }
}

class _DocTile extends StatelessWidget {
  const _DocTile(
      {required this.title,
      required this.uploaded,
      required this.onPick,
      required this.onClear});

  final String title;
  final _UploadedDoc? uploaded;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final done = uploaded != null;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.sm + 2),
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md, vertical: 10),
      decoration: BoxDecoration(
        color: done
            ? AppColors.success.withValues(alpha: .06)
            : Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
            color: done
                ? AppColors.success.withValues(alpha: .4)
                : AppColors.ink100),
      ),
      child: Row(
        children: [
          Icon(done ? Icons.check_circle : Icons.description_outlined,
              size: 20,
              color: done ? AppColors.success : AppColors.textTertiary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: AppType.bodySmall()
                        .copyWith(fontWeight: FontWeight.w700)),
                if (done)
                  Text(uploaded!.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(
                              color: AppColors.textTertiary)
                          .copyWith(fontSize: 11)),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          if (done)
            IconButton(
              tooltip: 'Remove',
              onPressed: onClear,
              icon: const Icon(Icons.close, size: 17),
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
            )
          else
            OutlinedButton(
              onPressed: onPick,
              style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact),
              child: const Text('Upload', style: TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }
}

class _PayOption extends StatelessWidget {
  const _PayOption(
      {required this.selected,
      required this.title,
      required this.caption,
      required this.icon,
      required this.onTap});

  final bool selected;
  final String title;
  final String caption;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '$title. $caption',
      excludeSemantics: true,
      child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: selected ? AppColors.ink50 : Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
                color: selected ? AppColors.ink500 : AppColors.ink100,
                width: selected ? 1.6 : 1),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon,
                  size: 20,
                  color: selected
                      ? AppColors.ink500
                      : AppColors.textTertiary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: AppType.bodySmall()
                            .copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(caption,
                        style: AppType.bodySmall(
                                color: AppColors.textTertiary)
                            .copyWith(fontSize: 12)),
                  ],
                ),
              ),
              Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  size: 19,
                  color:
                      selected ? AppColors.ink500 : AppColors.ink100),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _Confirmation extends StatelessWidget {
  const _Confirmation(
      {required this.visa,
      required this.tierLabel,
      required this.reference,
      required this.travelers,
      required this.total,
      required this.payLater});

  final VisaCountry visa;
  final String? tierLabel;

  /// The application's own MF-REQ-… reference (not the Firestore id).
  final String reference;
  final int travelers;
  final int total;
  final bool payLater;

  @override
  Widget build(BuildContext context) {
    return _StepPanel(
      child: Column(
        children: [
          const Icon(Icons.verified_outlined,
              size: 48, color: AppColors.success),
          const SizedBox(height: AppSpace.md),
          Text('Application received!',
              style: AppType.h2().copyWith(fontSize: 22)),
          const SizedBox(height: 6),
          // Copyable: the customer quotes this reference back to the
          // desk and pastes it into the transfer note.
          SelectableText('Reference: $reference',
              style: AppType.bodySmall(color: AppColors.textTertiary)),
          const SizedBox(height: AppSpace.md),
          Text(
            '${visa.country} Visa'
            '${tierLabel == null ? '' : ' — $tierLabel'} · '
            '$travelers traveler${travelers == 1 ? '' : 's'}'
            '${total > 0 ? ' · ${formatPkr(total)}' : ''}',
            textAlign: TextAlign.center,
            style: AppType.bodySmall(),
          ),
          const SizedBox(height: AppSpace.md),
          Text(
            payLater
                ? 'Our visa team is reviewing your application — you '
                    'will get the confirmed fee and payment details on '
                    'WhatsApp or email, usually within a few working '
                    'hours.'
                : 'Your receipt and documents are with our verification '
                    'team — you will get a WhatsApp confirmation '
                    'shortly.',
            textAlign: TextAlign.center,
            style: AppType.bodySmall(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpace.lg),
          FilledButton.icon(
            onPressed: () => openWhatsApp(service: 'visa',
                message: 'Assalam o Alaikum! I just submitted a '
                    '${visa.country} visa application (ref $reference).'),
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.whatsapp),
            icon: const Icon(Icons.chat, size: 18),
            label: const Text('Chat with the visa team'),
          ),
        ],
      ),
    );
  }
}
