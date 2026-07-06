import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/package_card.dart' show PriceText, formatPkr;
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../data/models/booking.dart';
import '../../data/models/travel_package.dart';
import '../../data/repositories.dart';
import '../../data/sample_data.dart';

/// Gateway availability — flips to enabled as merchant accounts go live.
const _gateways = [
  (PaymentMethod.bankTransfer, true, 'Transfer to our bank account and attach the receipt — verified by our team, usually same day.'),
  (PaymentMethod.payfast, false, 'Pay online with debit/credit card. Coming soon.'),
  (PaymentMethod.jazzcash, false, 'Pay from your JazzCash wallet. Coming soon.'),
  (PaymentMethod.easypaisa, false, 'Pay from your EasyPaisa wallet. Coming soon.'),
];

class BookingScreen extends ConsumerStatefulWidget {
  const BookingScreen({super.key, required this.packageId});

  final String packageId;

  @override
  ConsumerState<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends ConsumerState<BookingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _month = TextEditingController();
  final _notes = TextEditingController();
  int _travelers = 2;
  PaymentMethod _method = PaymentMethod.bankTransfer;
  Uint8List? _receiptBytes;
  String? _receiptName;
  bool _submitting = false;
  String? _confirmedId;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _month.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickReceipt() async {
    const typeGroup = XTypeGroup(
        label: 'Images', extensions: ['png', 'jpg', 'jpeg', 'webp']);
    final file = await openFile(acceptedTypeGroups: [typeGroup]);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.length > 600 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Receipt image too large (max 600 KB). A phone screenshot '
                'works best.')));
      }
      return;
    }
    setState(() {
      _receiptBytes = bytes;
      _receiptName = file.name;
    });
  }

  Future<void> _submit(TravelPackage package) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    final monthNote =
        _month.text.trim().isEmpty ? '' : 'Preferred: ${_month.text.trim()}. ';
    String? receiptData;
    if (_receiptBytes != null) {
      final mime = (_receiptName ?? '').toLowerCase().endsWith('.png')
          ? 'image/png'
          : 'image/jpeg';
      receiptData = 'data:$mime;base64,${base64Encode(_receiptBytes!)}';
    }
    final booking = Booking(
      packageId: package.id,
      packageTitle: package.title,
      dept: package.category == PackageCategory.umrah ? 'umrah' : 'tours',
      customerName: _name.text.trim(),
      phone: _phone.text.trim(),
      email: _email.text.trim().isEmpty ? null : _email.text.trim(),
      travelers: _travelers,
      notes: '$monthNote${_notes.text.trim()}'.trim().isEmpty
          ? null
          : '$monthNote${_notes.text.trim()}'.trim(),
      status: receiptData != null
          ? BookingStatus.paymentReview
          : BookingStatus.pending,
      paymentMethod: _method,
      receiptUrl: receiptData,
    );
    try {
      final id =
          await ref.read(customerActionsProvider).createBooking(booking);
      if (mounted) setState(() => _confirmedId = id);
    } on BackendOfflineException {
      await openWhatsApp(
        message: 'Assalam o Alaikum! I want to book "${package.title}" '
            '(${package.durationLabel}, from ${formatPkr(package.pricePkr)}). '
            'Name: ${booking.customerName}, phone: ${booking.phone}, '
            'travelers: $_travelers. $monthNote${_notes.text.trim()}',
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
    if (_confirmedId != null) {
      return _Confirmation(
          package: package,
          bookingId: _confirmedId!,
          method: _method,
          hasReceipt: _receiptBytes != null);
    }
    final mobile = context.isMobile;
    return Column(
      children: [
        PageHeader(
          eyebrow: 'Booking request',
          title: 'Book: ${package.title}',
          subtitle:
              '${package.durationLabel} · from ${formatPkr(package.pricePkr)} per person',
          imageUrl: package.imageUrl,
        ),
        const SizedBox(height: 40),
        ContentContainer(
          child: Form(
            key: _formKey,
            child: Flex(
              direction: mobile ? Axis.vertical : Axis.horizontal,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: mobile ? 0 : 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Your details', style: AppType.h2()),
                      const SizedBox(height: AppSpace.lg),
                      TextFormField(
                        controller: _name,
                        decoration: const InputDecoration(
                            hintText: 'Full name (as on passport) *'),
                        validator: (v) =>
                            (v == null || v.trim().length < 3)
                                ? 'Please enter your name'
                                : null,
                      ),
                      const SizedBox(height: AppSpace.md),
                      Row(children: [
                        Expanded(
                          child: TextFormField(
                            controller: _phone,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                                hintText: 'WhatsApp number *'),
                            validator: (v) =>
                                (v == null || v.trim().length < 10)
                                    ? 'Valid number required'
                                    : null,
                          ),
                        ),
                        const SizedBox(width: AppSpace.md),
                        SizedBox(
                          width: 140,
                          child: DropdownButtonFormField<int>(
                            initialValue: _travelers,
                            decoration: const InputDecoration(),
                            items: [
                              for (var i = 1; i <= 15; i++)
                                DropdownMenuItem(
                                    value: i,
                                    child: Text(
                                        '$i traveler${i > 1 ? 's' : ''}')),
                            ],
                            onChanged: (v) =>
                                setState(() => _travelers = v ?? 1),
                          ),
                        ),
                      ]),
                      const SizedBox(height: AppSpace.md),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                            hintText: 'Email (optional)'),
                      ),
                      const SizedBox(height: AppSpace.md),
                      TextFormField(
                        controller: _month,
                        decoration: const InputDecoration(
                            hintText:
                                'Preferred travel month (e.g. Ramadan, December)'),
                      ),
                      const SizedBox(height: AppSpace.md),
                      TextFormField(
                        controller: _notes,
                        maxLines: 3,
                        decoration: const InputDecoration(
                            hintText:
                                'Anything we should know? (room preferences, '
                                'elderly travelers, wheelchair…)'),
                      ),
                      const SizedBox(height: AppSpace.xl),
                      Text('Payment method', style: AppType.h2()),
                      const SizedBox(height: AppSpace.lg),
                      for (final (method, enabled, description)
                          in _gateways)
                        _GatewayTile(
                          method: method,
                          enabled: enabled,
                          description: description,
                          selected: _method == method,
                          onTap: enabled
                              ? () => setState(() => _method = method)
                              : null,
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
                      const SizedBox(height: AppSpace.xl),
                      GoldButton(
                        label: _submitting
                            ? 'Submitting…'
                            : 'Submit Booking Request',
                        icon: Icons.event_available,
                        onPressed: _submitting
                            ? () {}
                            : () => _submit(package),
                      ),
                      const SizedBox(height: AppSpace.md),
                      Text(
                        'No payment is charged by this form. Our team '
                        'confirms availability and final price before '
                        'anything is due.',
                        style: AppType.bodySmall(
                            color: AppColors.textTertiary),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                    width: mobile ? 0 : AppSpace.xl,
                    height: mobile ? AppSpace.xl : 0),
                Expanded(
                  flex: mobile ? 0 : 2,
                  child: _SummaryCard(
                      package: package, travelers: _travelers),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 56),
      ],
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
        OutlinedButton.icon(
          onPressed: onPick,
          icon: const Icon(Icons.receipt_long_outlined, size: 18),
          label: Text(receiptName == null
              ? 'Attach payment receipt (optional)'
              : 'Receipt: $receiptName'),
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
  const _SummaryCard({required this.package, required this.travelers});

  final TravelPackage package;
  final int travelers;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('SUMMARY',
                style: AppType.eyebrow(color: AppColors.gold600)),
            const SizedBox(height: AppSpace.md),
            Text(package.title, style: AppType.h3()),
            const SizedBox(height: 4),
            Text(package.durationLabel, style: AppType.bodySmall()),
            const Divider(height: AppSpace.lg * 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Per person', style: AppType.bodySmall()),
                PriceText(amount: package.pricePkr, size: 20),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Travelers', style: AppType.bodySmall()),
                Text('× $travelers',
                    style: AppType.h3().copyWith(fontSize: 15)),
              ],
            ),
            const Divider(height: AppSpace.lg * 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Indicative total', style: AppType.body()),
                PriceText(
                    amount: package.pricePkr * travelers, size: 24),
              ],
            ),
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
}

class _Confirmation extends StatelessWidget {
  const _Confirmation(
      {required this.package,
      required this.bookingId,
      required this.method,
      required this.hasReceipt});

  final TravelPackage package;
  final String bookingId;
  final PaymentMethod method;
  final bool hasReceipt;

  @override
  Widget build(BuildContext context) {
    final reference = bookingId.substring(0, 8).toUpperCase();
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
                  Text('Booking request received!',
                      textAlign: TextAlign.center, style: AppType.h2()),
                  const SizedBox(height: AppSpace.sm),
                  Text('Reference: MF-$reference',
                      style: AppType.h3(color: AppColors.gold700)),
                  const SizedBox(height: AppSpace.md),
                  Text(
                    hasReceipt
                        ? 'Your receipt is with our verification team. '
                            'You\'ll get a WhatsApp confirmation for '
                            '"${package.title}" shortly.'
                        : 'Our team will contact you on WhatsApp to '
                            'confirm availability of "${package.title}" '
                            'and share payment details.',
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
                            'MF-$reference for "${package.title}".'),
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
