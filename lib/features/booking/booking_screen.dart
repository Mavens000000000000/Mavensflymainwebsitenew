import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/design/tokens.dart';
import '../../core/analytics.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/package_card.dart' show PriceText, formatPkr;
import '../../core/utils/export/pdf_lazy.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/smart_image.dart';
import '../../data/cms_providers.dart';
import '../../data/models/booking.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/travel_package.dart';
import '../../data/repositories.dart';
import '../../data/sample_data.dart';

/// Built-in document checklist used until the admin defines their own in
/// the Documents tab (docRequirements collection).
const _builtinDocs = [
  DocRequirement(id: 'passport', title: 'Passport (front page scan)'),
  DocRequirement(id: 'cnic', title: 'CNIC (front & back)'),
  DocRequirement(id: 'photo', title: 'Passport-size photograph'),
];

/// 5-step booking wizard: trip details → documents → payment → done.
/// Live summary with taxes/discounts (settings/pricing) alongside.
class BookingScreen extends ConsumerStatefulWidget {
  const BookingScreen({super.key, required this.packageId});

  final String packageId;

  @override
  ConsumerState<BookingScreen> createState() => _BookingScreenState();
}

class _UploadedDoc {
  _UploadedDoc(this.fileName, this.bytes, this.mime);
  final String fileName;
  final Uint8List bytes;
  final String mime;
}

class _BookingScreenState extends ConsumerState<BookingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _travelersCtrl = TextEditingController(text: '2');
  final _txnRef = TextEditingController();

  int _step = 0;
  DateTimeRange? _dates;
  final Map<String, _UploadedDoc> _docs = {};
  PaymentMethod _method = PaymentMethod.bankTransfer;
  Uint8List? _receiptBytes;
  String? _receiptName;
  bool _submitting = false;
  // Customer chose to send passports/CNICs on WhatsApp instead of
  // uploading — step 2 must not dead-end them.
  bool _docsViaWhatsApp = false;
  String? _confirmedId;
  /// The MF-REQ-… reference the booking was created with — what staff
  /// see in Leads & CRM and what the public tracker answers to. The
  /// screen used to show the first eight characters of the Firestore
  /// id, upper-cased, as "MF-K3JD9A2P": a reference nobody else used,
  /// so a customer quoting it found nothing in the tracker and staff
  /// searching for it found nothing in the CRM.
  String _confirmedRef = '';
  int _confirmedTotal = 0;

  /// Manual traveler count — any group size, entered by the customer.
  int get _travelers {
    final n = int.tryParse(_travelersCtrl.text.trim()) ?? 0;
    return n < 1 ? 1 : n;
  }

  @override
  void dispose() {
    _phone.dispose();
    _email.dispose();
    _travelersCtrl.dispose();
    _txnRef.dispose();
    super.dispose();
  }

  // ---- pricing -----------------------------------------------------------

  ({int subtotal, int discount, int tax, int total}) _pricing(
      TravelPackage package, double taxPct, double discountPct) {
    final subtotal = package.pricePkr * _travelers;
    final discount = (subtotal * discountPct / 100).round();
    final taxable = subtotal - discount;
    final tax = (taxable * taxPct / 100).round();
    return (
      subtotal: subtotal,
      discount: discount,
      tax: tax,
      total: taxable + tax
    );
  }

  // ---- pickers -----------------------------------------------------------

  Future<Uint8List?> _pickFile({bool allowPdf = false}) async {
    final typeGroup = XTypeGroup(
        label: allowPdf ? 'Images & PDF' : 'Images',
        extensions: [
          'png', 'jpg', 'jpeg', 'webp', if (allowPdf) 'pdf' //
        ]);
    final file = await openFile(acceptedTypeGroups: [typeGroup]);
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.length > 600 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('File too large (max 600 KB). A phone photo or '
                'screenshot works best.')));
      }
      return null;
    }
    _lastPickedName = file.name;
    return bytes;
  }

  String _lastPickedName = '';

  static String _mimeFor(String name) {
    final n = name.toLowerCase();
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.webp')) return 'image/webp';
    if (n.endsWith('.pdf')) return 'application/pdf';
    return 'image/jpeg';
  }

  Future<void> _pickDoc(DocRequirement req) async {
    final bytes = await _pickFile(allowPdf: true);
    if (bytes == null) return;
    setState(() => _docs[req.id] =
        _UploadedDoc(_lastPickedName, bytes, _mimeFor(_lastPickedName)));
  }

  Future<void> _pickReceipt() async {
    final bytes = await _pickFile();
    if (bytes == null) return;
    setState(() {
      _receiptBytes = bytes;
      _receiptName = _lastPickedName;
    });
  }

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 540)),
      initialDateRange: _dates,
      helpText: 'Select check-in and check-out',
      saveText: 'CONFIRM DATES',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
              primary: AppColors.ink500, onPrimary: Colors.white),
        ),
        child: child!,
      ),
    );
    if (range != null) setState(() => _dates = range);
  }

  // ---- step gating -------------------------------------------------------

  String? _stepBlocker(List<DocRequirement> requirements, bool cardEnabled) {
    switch (_step) {
      case 0:
        if (!(_formKey.currentState?.validate() ?? false)) {
          return 'Please complete your details.';
        }
        return null;
      case 1:
        if (_docsViaWhatsApp) return null;
        final missing =
            requirements.where((r) => !_docs.containsKey(r.id)).length;
        return missing == 0
            ? null
            : 'Please upload all required documents ($missing remaining).';
      case 2:
        if (_method == PaymentMethod.bankTransfer && _receiptBytes == null) {
          return 'Please attach your bank transfer receipt.';
        }
        if (_method == PaymentMethod.payfast &&
            _txnRef.text.trim().length < 4) {
          return 'Please enter the transaction reference from your card '
              'payment.';
        }
        return null;
    }
    return null;
  }

  // ---- submit ------------------------------------------------------------

  Future<void> _submit(TravelPackage package,
      List<DocRequirement> requirements, int total,
      // Passed rather than re-derived: settings/pricing.taxPct is read
      // once in build() and this is the component of `total` it made.
      {required int taxPkr}) async {
    setState(() => _submitting = true);
    String? receiptData;
    if (_receiptBytes != null) {
      receiptData =
          'data:${_mimeFor(_receiptName ?? '')};base64,${base64Encode(_receiptBytes!)}';
    } else if (_method == PaymentMethod.payfast) {
      receiptData = 'Card transaction ref: ${_txnRef.text.trim()}';
    }
    final booking = Booking(
      packageId: package.id,
      packageTitle: package.title,
      dept: package.category == PackageCategory.umrah ? 'umrah' : 'tours',
      // No name field per owner: the WhatsApp number identifies the lead.
      customerName: _phone.text.trim(),
      phone: _phone.text.trim(),
      // Lower-cased on the way in. Firebase normalises the token's email
      // to lower case, and the My Account hub queries `email ==` the
      // token's — so a customer who typed Bilal@Example.com here never
      // saw this booking in their hub and was told they had none.
      email: _email.text.trim().isEmpty
          ? null
          : _email.text.trim().toLowerCase(),
      travelers: _travelers,
      status: BookingStatus.paymentReview,
      paymentMethod: _method,
      receiptUrl: receiptData,
      checkIn: _dates?.start,
      checkOut: _dates?.end,
      totalPkr: total,
      // The split that Finance needs. `total` is taxable + tax, and the
      // rate that produced it is the rate that applied TODAY — so the
      // component is recorded now rather than re-derived at import,
      // when settings/pricing.taxPct may have moved.
      taxPkr: taxPkr,
    );
    try {
      final actions = ref.read(customerActionsProvider);
      final id = await actions.createBooking(booking);
      Analytics.bookingSubmit(package.id); // GA4 booking conversion

      // Documents upload IN PARALLEL — four serial large writes was
      // most of this screen's wait. Each is its own Firestore document,
      // so nothing orders them.
      await Future.wait([
        for (final req in requirements)
          if (_docs[req.id] != null)
            actions.addBookingDocument(id, {
              'title': req.title,
              'fileName': _docs[req.id]!.fileName,
              'data': 'data:${_docs[req.id]!.mime};base64,'
                  '${base64Encode(_docs[req.id]!.bytes)}',
              'uploadedAt': DateTime.now().toUtc().toIso8601String(),
            }),
        if (_docsViaWhatsApp &&
            requirements.any((r) => !_docs.containsKey(r.id)))
          // Staff-visible marker so the file shows why uploads are
          // missing.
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
          _confirmedTotal = total;
          _step = 3;
        });
      }
    } on BackendOfflineException {
      await openWhatsApp(
        message: 'Assalam o Alaikum! I want to book "${package.title}" '
            '(${package.durationLabel}, from ${formatPkr(package.pricePkr)}). '
            'WhatsApp: ${booking.phone}, travelers: $_travelers.',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Could not submit — please try WhatsApp. ($e)')));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // ---- build -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(packageByIdProvider(widget.packageId));
    final package = async.value ?? SampleData.byId(widget.packageId);
    if (package == null) {
      return const Padding(
        padding: EdgeInsets.all(64),
        child: Center(child: Text('Package not found.')),
      );
    }

    final dept =
        package.category == PackageCategory.umrah ? 'umrah' : 'tours';
    final cmsDocs = ref.watch(docRequirementsProvider).value ?? const [];
    final activeDocs = cmsDocs
        .where((d) =>
            d.enabled && (d.appliesTo == 'all' || d.appliesTo == dept))
        .toList();
    final requirements = activeDocs.isEmpty ? _builtinDocs : activeDocs;

    final pricingDoc = ref.watch(pricingSettingsProvider).value;
    final taxPct = (pricingDoc?['taxPct'] as num?)?.toDouble() ?? 0;
    final discountPct =
        (pricingDoc?['discountPct'] as num?)?.toDouble() ?? 0;
    final p = _pricing(package, taxPct, discountPct);

    final paymentDoc = ref.watch(paymentSettingsProvider).value;
    final cardEnabled = paymentDoc?['cardEnabled'] as bool? ?? false;

    if (_confirmedId != null) {
      return _Confirmation(
        package: package,
        bookingId: _confirmedId!,
        reference: _confirmedRef,
        method: _method,
        total: _confirmedTotal,
        travelers: _travelers,
        dates: _dates,
      );
    }

    final mobile = context.isMobile;
    final summary = _SummaryCard(
      package: package,
      travelers: _travelers,
      dates: _dates,
      pricing: p,
      taxPct: taxPct,
      discountPct: discountPct,
    );

    return Column(
      children: [
        PageHeader(
          eyebrow: 'Secure booking',
          title: 'Book: ${package.title}',
          subtitle:
              '${package.durationLabel} · from ${formatPkr(package.pricePkr)} per person',
          imageUrl: package.imageUrl,
        ),
        const SizedBox(height: 36),
        ContentContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StepIndicator(current: _step),
              const SizedBox(height: AppSpace.xl),
              Form(
                key: _formKey,
                child: Flex(
                  direction: mobile ? Axis.vertical : Axis.horizontal,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: mobile ? 0 : 3,
                      child: AnimatedSwitcher(
                        duration: AppMotion.base,
                        switchInCurve: Curves.easeOutCubic,
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: SlideTransition(
                            position: Tween(
                                    begin: const Offset(0, .03),
                                    end: Offset.zero)
                                .animate(anim),
                            child: child,
                          ),
                        ),
                        child: KeyedSubtree(
                          key: ValueKey(_step),
                          child: switch (_step) {
                            0 => _buildTripStep(package),
                            1 => _buildDocsStep(requirements),
                            _ => _buildPaymentStep(cardEnabled),
                          },
                        ),
                      ),
                    ),
                    SizedBox(
                        width: mobile ? 0 : AppSpace.xl,
                        height: mobile ? AppSpace.xl : 0),
                    Expanded(flex: mobile ? 0 : 2, child: summary),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.xl),
              _buildNavButtons(package, requirements, cardEnabled, p.total,
                  taxPkr: p.tax),
            ],
          ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }

  Widget _buildNavButtons(TravelPackage package,
      List<DocRequirement> requirements, bool cardEnabled, int total,
      {required int taxPkr}) {
    final last = _step == 2;
    return Row(
      children: [
        if (_step > 0)
          OutlinedButton.icon(
            onPressed:
                _submitting ? null : () => setState(() => _step -= 1),
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('Back'),
          ),
        const Spacer(),
        GoldButton(
          label: _submitting
              ? 'Submitting…'
              : last
                  ? 'Submit Booking'
                  : 'Continue',
          icon: last ? Icons.verified_outlined : Icons.arrow_forward,
          onPressed: _submitting
              ? () {}
              : () {
                  final blocker = _stepBlocker(requirements, cardEnabled);
                  if (blocker != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(blocker)));
                    return;
                  }
                  if (last) {
                    _submit(package, requirements, total, taxPkr: taxPkr);
                  } else {
                    setState(() => _step += 1);
                  }
                },
        ),
      ],
    );
  }

  // ---- step 1: package details & travelers -------------------------------

  Widget _buildTripStep(TravelPackage package) {
    final isUmrah = package.category == PackageCategory.umrah;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Full package details, presented gently — no forms mixed in.
        _PackageDetailsCard(package: package),
        const SizedBox(height: AppSpace.xl),
        Text('Your booking', style: AppType.h2()),
        const SizedBox(height: AppSpace.lg),
        TextFormField(
          controller: _travelersCtrl,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
              hintText: 'Number of travelers *',
              prefixIcon: Icon(Icons.group_outlined, size: 20)),
          validator: (v) {
            final n = int.tryParse((v ?? '').trim());
            return (n == null || n < 1)
                ? 'Enter how many travelers (1 or more)'
                : null;
          },
        ),
        const SizedBox(height: AppSpace.md),
        TextFormField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
              hintText: 'Email',
              prefixIcon: Icon(Icons.mail_outline, size: 20)),
        ),
        const SizedBox(height: AppSpace.md),
        TextFormField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
              hintText: 'WhatsApp number *',
              prefixIcon: Icon(Icons.chat_outlined, size: 20)),
          // Count DIGITS, not characters. Length alone accepts ten
          // letters and, more to the point, accepts a number that is
          // ten characters of formatting — "+92 300 12" — so the desk
          // receives a lead it cannot ring back. The visa and flight
          // forms already strip first; these two did not.
          validator: (v) =>
              (v ?? '').replaceAll(RegExp(r'[^0-9]'), '').length < 10
                  ? 'Valid WhatsApp number required'
                  : null,
        ),
        // Umrah packages have fixed durations — dates are confirmed with
        // our team. Tours may pick preferred dates (optional).
        if (!isUmrah) ...[
          const SizedBox(height: AppSpace.md),
          _DateRangeField(dates: _dates, onTap: _pickDates),
        ],
      ],
    );
  }

  // ---- step 2: documents --------------------------------------------------

  Widget _buildDocsStep(List<DocRequirement> requirements) {
    return _StepPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Required documents', style: AppType.h2()),
          const SizedBox(height: AppSpace.sm),
          Text(
            'Upload a clear photo or scan of each document below. Your '
            'documents are shared only with our processing team.',
            style: AppType.bodySmall(),
          ),
          const SizedBox(height: AppSpace.lg),
          for (final req in requirements)
            _DocTile(
              requirement: req,
              uploaded: _docs[req.id],
              onPick: () => _pickDoc(req),
              onClear: () => setState(() => _docs.remove(req.id)),
            ),
          const SizedBox(height: AppSpace.md),
          // Trust panel — passports/CNICs are sensitive; say clearly how
          // they are handled and offer a WhatsApp alternative.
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
                          'visible only to our visa-processing team, and '
                          'deleted after processing on request.',
                          style: AppType.bodySmall(
                              color: AppColors.textSecondary)),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                TextButton.icon(
                  onPressed: () {
                    setState(() => _docsViaWhatsApp = true);
                    openWhatsApp(
                        message:
                            'Assalam o Alaikum! I am booking online and '
                            'would prefer to send my documents here on '
                            'WhatsApp instead of uploading.');
                  },
                  icon: Icon(
                      _docsViaWhatsApp
                          ? Icons.check_circle
                          : Icons.chat,
                      size: 16),
                  label: Text(_docsViaWhatsApp
                      ? 'Noted — send your documents on WhatsApp and '
                          'continue to payment'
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

  // ---- step 3: payment ----------------------------------------------------

  Widget _buildPaymentStep(bool cardEnabled) {
    final gateways = [
      (
        PaymentMethod.bankTransfer,
        true,
        'Transfer to our bank account and attach the receipt — verified '
            'by our team, usually same day.'
      ),
      (
        PaymentMethod.payfast,
        cardEnabled,
        cardEnabled
            ? 'Pay online with debit/credit card, then enter your '
                'transaction reference below.'
            : 'Pay online with debit/credit card. Coming soon.'
      ),
      // Mobile wallets removed (owner decision, 14 Aug 2026): the
      // agency takes bank transfer, online card payment and cash. A
      // greyed-out "coming soon" for something nobody intends to
      // enable is just a promise the desk has to keep apologising for.
    ];
    return _StepPanel(
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Payment', style: AppType.h2()),
        const SizedBox(height: AppSpace.lg),
        for (final (method, enabled, description) in gateways)
          // The PayFast tile renders only when card payments are actually
          // enabled — a greyed "coming soon" tile promises what we can't take.
          if (method != PaymentMethod.payfast || cardEnabled)
            _GatewayTile(
              method: method,
              enabled: enabled,
              description: description,
              selected: _method == method,
              onTap: enabled ? () => setState(() => _method = method) : null,
            ),
        if (_method == PaymentMethod.bankTransfer) ...[
          const SizedBox(height: AppSpace.lg),
          _BankDetailsCard(),
          const SizedBox(height: AppSpace.md),
          _ReceiptPicker(
            receiptName: _receiptName,
            onPick: _pickReceipt,
            onClear: () => setState(() {
              _receiptBytes = null;
              _receiptName = null;
            }),
          ),
        ],
        if (_method == PaymentMethod.payfast && cardEnabled) ...[
          const SizedBox(height: AppSpace.lg),
          TextFormField(
            controller: _txnRef,
            decoration: const InputDecoration(
                hintText: 'Bank transfer receipt / reference *'),
          ),
        ],
        const SizedBox(height: AppSpace.lg),
        // Trust signals AT the payment decision, not only on the homepage.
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
                (Icons.account_balance_outlined,
                    'Bank-verified payments'),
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
        const SizedBox(height: AppSpace.md),
        Text(
          'Your booking is confirmed after our team verifies the payment. '
          'You will receive a WhatsApp confirmation.',
          style: AppType.bodySmall(color: AppColors.textTertiary),
        ),
      ],
      ),
    );
  }
}

// ---- widgets --------------------------------------------------------------

/// White panel that frames each wizard step's content.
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

  static const _labels = ['Package & Travelers', 'Documents', 'Payment'];

  @override
  Widget build(BuildContext context) {
    final mobile = context.isMobile;
    return Row(
      children: [
        for (var i = 0; i < _labels.length; i++) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  gradient: i <= current ? AppColors.goldGradient : null,
                  color: i <= current ? null : AppColors.line,
                ),
              ),
            ),
          AnimatedContainer(
            duration: AppMotion.base,
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: i <= current ? AppColors.goldGradient : null,
              color: i <= current ? null : Colors.white,
              border: i <= current
                  ? null
                  : Border.all(color: AppColors.line, width: 1.4),
              boxShadow: i == current ? AppShadows.goldGlow : null,
            ),
            child: Center(
              child: i < current
                  ? const Icon(Icons.check, size: 18, color: Colors.white)
                  : Text('${i + 1}',
                      style: AppType.h3().copyWith(
                          fontSize: 14,
                          color: i <= current
                              ? Colors.white
                              : AppColors.textTertiary)),
            ),
          ),
          if (!mobile) ...[
            const SizedBox(width: 10),
            Text(_labels[i],
                style: AppType.bodySmall(
                        color: i <= current
                            ? AppColors.textPrimary
                            : AppColors.textTertiary)
                    .copyWith(
                        fontWeight:
                            i == current ? FontWeight.w800 : FontWeight.w600)),
          ],
        ],
      ],
    );
  }
}

/// Full package details, shown gently at the top of the booking flow:
/// photo banner, duration, hotels/destination and inclusions — everything
/// the customer is booking, with no form fields mixed in.
class _PackageDetailsCard extends StatelessWidget {
  const _PackageDetailsCard({required this.package});

  final TravelPackage package;

  @override
  Widget build(BuildContext context) {
    final isUmrah = package.category == PackageCategory.umrah;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.ink200, width: 1.2),
        boxShadow: AppShadows.rest,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (package.imageUrl != null)
            SizedBox(
              height: 190,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SmartImage(url: package.imageUrl!),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xCC05101F)],
                      ),
                    ),
                  ),
                  Positioned(
                    left: AppSpace.lg,
                    right: AppSpace.lg,
                    bottom: AppSpace.md,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(package.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.h2(color: Colors.white)
                                .copyWith(fontSize: 22)),
                        const SizedBox(height: 2),
                        Text(package.subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.bodySmall(
                                color: const Color(0xFFD7E6F5))),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Material(
                      color: AppColors.ink950.withValues(alpha: .5),
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: 'Download PDF brochure',
                        onPressed: () => LazyPdf.printPackagePdf(context, package),
                        icon: const Icon(Icons.picture_as_pdf_outlined,
                            size: 18, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpace.lg,
                  runSpacing: AppSpace.sm,
                  children: [
                    _fact(Icons.nights_stay_outlined, package.durationLabel),
                    if (isUmrah && package.makkahHotel != null)
                      _fact(Icons.location_city_outlined,
                          'Makkah: ${package.makkahHotel}'),
                    if (isUmrah && package.madinahHotel != null)
                      _fact(Icons.mosque_outlined,
                          'Madinah: ${package.madinahHotel}'),
                    if (!isUmrah && package.destination != null)
                      _fact(Icons.place_outlined, package.destination!),
                  ],
                ),
                if (package.inclusions.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.md),
                  Text('INCLUDED IN THIS PACKAGE',
                      style: AppType.eyebrow(color: AppColors.gold600)
                          .copyWith(fontSize: 10.5)),
                  const SizedBox(height: AppSpace.sm),
                  Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.sm,
                    children: [
                      for (final inc in package.inclusions)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.gold100.withValues(alpha: .5),
                            borderRadius:
                                BorderRadius.circular(AppRadius.pill),
                            border: Border.all(
                                color: AppColors.gold200),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.check,
                                  size: 13, color: AppColors.gold700),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(inc,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.bodySmall(
                                            color:
                                                AppColors.textPrimary)
                                        .copyWith(fontSize: 12.5)),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _fact(IconData icon, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.gold600),
          const SizedBox(width: 6),
          Flexible(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: AppColors.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700))),
        ],
      );
}

class _DateRangeField extends StatelessWidget {
  const _DateRangeField({required this.dates, required this.onTap});

  final DateTimeRange? dates;
  final VoidCallback onTap;

  static String _fmt(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];

  @override
  Widget build(BuildContext context) {
    final nights = dates == null ? 0 : dates!.duration.inDays;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
              color: dates == null ? AppColors.line : AppColors.gold400,
              width: dates == null ? 1 : 1.4),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_month_outlined,
                size: 20,
                color:
                    dates == null ? AppColors.textTertiary : AppColors.gold600),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Text(
                dates == null
                    ? 'Preferred travel dates (optional)'
                    : '${_fmt(dates!.start)}  –  ${_fmt(dates!.end)}   ·   '
                        '$nights night${nights == 1 ? '' : 's'}',
                style: dates == null
                    ? AppType.body(color: AppColors.textTertiary)
                    : AppType.body(color: AppColors.textPrimary)
                        .copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const Icon(Icons.edit_calendar_outlined,
                size: 18, color: AppColors.textTertiary),
          ],
        ),
      ),
    );
  }
}

class _DocTile extends StatelessWidget {
  const _DocTile(
      {required this.requirement,
      required this.uploaded,
      required this.onPick,
      required this.onClear});

  final DocRequirement requirement;
  final _UploadedDoc? uploaded;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final done = uploaded != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm + 2),
      child: Container(
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: done
              ? AppColors.success.withValues(alpha: .06)
              : Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
              color: done ? AppColors.success : AppColors.line,
              width: done ? 1.4 : 1),
        ),
        child: Row(
          children: [
            Icon(
                done
                    ? Icons.check_circle
                    : Icons.upload_file_outlined,
                color: done ? AppColors.success : AppColors.gold600,
                size: 22),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(requirement.title,
                      style: AppType.h3().copyWith(fontSize: 15)),
                  if (done)
                    Text(uploaded!.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall()),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            if (done)
              IconButton(
                  onPressed: onClear,
                  tooltip: 'Remove',
                  icon: const Icon(Icons.close, size: 18))
            else
              OutlinedButton(
                  onPressed: onPick, child: const Text('Upload')),
          ],
        ),
      ),
    );
  }
}

class _GatewayTile extends StatelessWidget {
  const _GatewayTile(
      {required this.method,
      required this.enabled,
      required this.description,
      required this.selected,
      this.onTap});

  final PaymentMethod method;
  final bool enabled;
  final String description;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm + 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Container(
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: enabled ? Colors.white : AppColors.mist,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: selected ? AppColors.gold500 : AppColors.line,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color:
                    selected ? AppColors.gold600 : AppColors.textTertiary,
                size: 20,
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Text(method.label,
                          style: AppType.h3().copyWith(
                              fontSize: 15,
                              color: enabled
                                  ? AppColors.textPrimary
                                  : AppColors.textTertiary)),
                      if (!enabled) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.ink100,
                            borderRadius:
                                BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text('COMING SOON',
                              style: AppType.eyebrow(
                                      color: AppColors.ink500)
                                  .copyWith(
                                      fontSize: 9, letterSpacing: 1.2)),
                        ),
                      ],
                    ]),
                    const SizedBox(height: 2),
                    Text(description, style: AppType.bodySmall()),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BankDetailsCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(paymentSettingsProvider).value;
    final bank = settings?['bankName'] as String?;
    final title = settings?['accountTitle'] as String?;
    final iban = settings?['iban'] as String?;
    final hasDetails = bank != null && iban != null;
    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: AppColors.gold100.withValues(alpha: .5),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.gold300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.account_balance_outlined,
                color: AppColors.gold700, size: 20),
            const SizedBox(width: 8),
            Text('Bank transfer details',
                style: AppType.h3().copyWith(fontSize: 15)),
          ]),
          const SizedBox(height: AppSpace.sm),
          if (hasDetails)
            SelectableText(
              'Bank: $bank\n'
              'Account title: ${title ?? '-'}\n'
              'IBAN: $iban',
              style: AppType.body(color: AppColors.textPrimary),
            )
          else
            Text(
              'Our team shares the official company account details on '
              'WhatsApp right after you submit — always verify the account '
              'with us before transferring.',
              style: AppType.bodySmall(color: AppColors.textPrimary),
            ),
        ],
      ),
    );
  }
}

class _ReceiptPicker extends StatelessWidget {
  const _ReceiptPicker(
      {required this.receiptName,
      required this.onPick,
      required this.onClear});

  final String? receiptName;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Flexible(
          child: OutlinedButton.icon(
            onPressed: onPick,
            icon: const Icon(Icons.receipt_long_outlined, size: 18),
            label: Text(
                receiptName == null
                    ? 'Attach payment receipt *'
                    : 'Receipt: $receiptName',
                overflow: TextOverflow.ellipsis),
          ),
        ),
        if (receiptName != null)
          IconButton(
              onPressed: onClear,
              tooltip: 'Remove',
              icon: const Icon(Icons.close, size: 18)),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.package,
    required this.travelers,
    required this.dates,
    required this.pricing,
    required this.taxPct,
    required this.discountPct,
  });

  final TravelPackage package;
  final int travelers;
  final DateTimeRange? dates;
  final ({int subtotal, int discount, int tax, int total}) pricing;
  final double taxPct;
  final double discountPct;

  @override
  Widget build(BuildContext context) {
    final nights = dates?.duration.inDays ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('BOOKING SUMMARY',
                style: AppType.eyebrow(color: AppColors.gold600)),
            const SizedBox(height: AppSpace.md),
            Text(package.title, style: AppType.h3()),
            const SizedBox(height: 4),
            Text(package.durationLabel, style: AppType.bodySmall()),
            if (dates != null) ...[
              const SizedBox(height: AppSpace.sm),
              Row(children: [
                const Icon(Icons.calendar_month_outlined,
                    size: 15, color: AppColors.gold600),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${_DateRangeField._fmt(dates!.start)} – '
                    '${_DateRangeField._fmt(dates!.end)} '
                    '($nights night${nights == 1 ? '' : 's'})',
                    style: AppType.bodySmall(color: AppColors.textPrimary)
                        .copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ]),
            ],
            const Divider(height: AppSpace.lg * 2),
            _line('Per person', PriceText(amount: package.pricePkr, size: 18)),
            const SizedBox(height: AppSpace.sm),
            _line('Travelers',
                Text('× $travelers', style: AppType.h3().copyWith(fontSize: 15))),
            const SizedBox(height: AppSpace.sm),
            _line('Subtotal', PriceText(amount: pricing.subtotal, size: 18)),
            if (pricing.discount > 0) ...[
              const SizedBox(height: AppSpace.sm),
              _line(
                'Discount (${discountPct.toStringAsFixed(discountPct % 1 == 0 ? 0 : 1)}%)',
                Text('− ${formatPkr(pricing.discount)}',
                    style: AppType.h3()
                        .copyWith(fontSize: 15, color: AppColors.success)),
              ),
            ],
            if (pricing.tax > 0) ...[
              const SizedBox(height: AppSpace.sm),
              _line(
                'Tax (${taxPct.toStringAsFixed(taxPct % 1 == 0 ? 0 : 1)}%)',
                Text('+ ${formatPkr(pricing.tax)}',
                    style: AppType.h3().copyWith(fontSize: 15)),
              ),
            ],
            const Divider(height: AppSpace.lg * 2),
            _line('Total payable', PriceText(amount: pricing.total, size: 24)),
            const SizedBox(height: AppSpace.sm),
            Text(
              'Final quote confirmed by our team based on dates, hotels '
              'and availability.',
              style: AppType.bodySmall(color: AppColors.textTertiary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _line(String label, Widget value) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall()),
          ),
          const SizedBox(width: AppSpace.sm),
          value,
        ],
      );
}

class _Confirmation extends StatelessWidget {
  const _Confirmation(
      {required this.package,
      required this.bookingId,
      required this.reference,
      required this.method,
      required this.total,
      required this.travelers,
      required this.dates});

  final TravelPackage package;
  final String bookingId;

  /// The booking's own MF-REQ-… reference (Booking.requestRef).
  final String reference;
  final PaymentMethod method;
  final int total;
  final int travelers;
  final DateTimeRange? dates;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 80),
        ContentContainer(
          maxWidth: 640,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.xl),
              child: Column(
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.success.withValues(alpha: .1),
                      border: Border.all(color: AppColors.success),
                    ),
                    child: const Icon(Icons.check,
                        color: AppColors.success, size: 36),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  Text('Booking received!',
                      textAlign: TextAlign.center, style: AppType.h2()),
                  const SizedBox(height: AppSpace.sm),
                  Text('Reference: $reference',
                      style: AppType.h3(color: AppColors.gold700)),
                  const SizedBox(height: 4),
                  Text('Amount: ${formatPkr(total)}',
                      style: AppType.bodySmall()),
                  const SizedBox(height: AppSpace.md),
                  Text(
                    'Your payment and documents are with our verification '
                    'team — the relevant department has been notified. '
                    'You\'ll get a WhatsApp confirmation for '
                    '"${package.title}" shortly.',
                    textAlign: TextAlign.center,
                    style: AppType.body(),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  GoldButton(
                    label: 'Chat with us now',
                    icon: Icons.chat,
                    onPressed: () => openWhatsApp(
                        message:
                            'Assalam o Alaikum! I just submitted booking '
                            '$reference for "${package.title}".'),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  OutlinedButton.icon(
                    onPressed: () => LazyPdf.printBookingPdf(
                      context,
                      reference: reference,
                      package: package,
                      travelers: travelers,
                      totalPkr: total,
                      checkIn: dates?.start,
                      checkOut: dates?.end,
                      paymentMethod: method.label,
                    ),
                    icon: const Icon(Icons.picture_as_pdf_outlined,
                        size: 18),
                    label: const Text('Download Booking PDF'),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  TextButton(
                    onPressed: () => context.go('/'),
                    child: const Text('Back to home'),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    'Save our number: ${AppConstants.whatsappDisplay}',
                    style: AppType.bodySmall(
                        color: AppColors.textTertiary),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 80),
      ],
    );
  }
}
