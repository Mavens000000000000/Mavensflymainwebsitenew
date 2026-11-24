import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/bank_accounts_section.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/package_card.dart' show formatPkr;
import 'ramadan_enrol_service.dart';
import 'ramadan_image_compress.dart';
import 'ramadan_offer_models.dart';

/// The per-file upload ceiling, 5 MB.
///
/// The verified endpoint contract (2026-11-18): files go to Drive via
/// Apps Script, which accepts what Apps Script accepts — so the cap is
/// 5 MB per file, not the 600 KB ceiling of the Firestore-backed
/// booking/visa flows (their pickers check the same 600 KB literal;
/// that constraint does not apply here — nothing in this flow writes a
/// Firestore document).
const int _kMaxUploadBytes = 5 * 1024 * 1024;

/// Opens the Ramadan enrolment dialog for [initialPackage] (the package
/// whose Enroll button the visitor tapped). The package can be changed
/// inside the form — the advance and monthly figures follow it.
Future<void> showRamadanEnrolForm(
  BuildContext context, {
  required RamadanOfferPackage initialPackage,
  RamadanEnrolService? service,
  Future<RamadanUploadFile?> Function(String label)? pickFile,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => RamadanEnrolFormDialog(
      initialPackage: initialPackage,
      service: service,
      pickFile: pickFile,
    ),
  );
}

/// The 3-step enrolment dialog.
///
/// Step 1 — Your details (name, mobile, WhatsApp, email).
/// Step 2 — Advance payment (exact advance + official bank accounts +
/// receipt upload).
/// Step 3 — Documents (CNIC + passport only).
///
/// The file picker and the submit service are injectable so the flow is
/// widget-testable; in production both default to the real picker and
/// the real Apps Script endpoint.
class RamadanEnrolFormDialog extends StatefulWidget {
  const RamadanEnrolFormDialog({
    super.key,
    required this.initialPackage,
    this.service,
    this.pickFile,
  });

  final RamadanOfferPackage initialPackage;
  final RamadanEnrolService? service;
  final Future<RamadanUploadFile?> Function(String label)? pickFile;

  @override
  State<RamadanEnrolFormDialog> createState() => _RamadanEnrolFormDialogState();
}

class _RamadanEnrolFormDialogState extends State<RamadanEnrolFormDialog> {
  static const List<String> _stepLabels = <String>[
    'Your details',
    'Advance payment',
    'Documents',
  ];

  late RamadanOfferPackage _package;
  int _step = 0;
  bool _submitting = false;
  bool _sameAsMobile = false;
  String? _submitError;
  String? _successRef;
  // S5: the staged submit status shown under the progress bar, and
  // whether the success-screen reference has been copied.
  RamadanSubmitStage? _submitStage;
  bool _copiedRef = false;

  final GlobalKey<FormState> _detailsFormKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _mobileController = TextEditingController();
  final TextEditingController _whatsappController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();

  RamadanUploadFile? _receipt;
  RamadanUploadFile? _cnic;
  RamadanUploadFile? _passport;
  String? _receiptError;
  String? _cnicError;
  String? _passportError;

  @override
  void initState() {
    super.initState();
    _package = widget.initialPackage;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _mobileController.dispose();
    _whatsappController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  RamadanEnrolService get _service => widget.service ?? RamadanEnrolService();

  Future<RamadanUploadFile?> _pickFile(String label) async {
    if (widget.pickFile != null) return widget.pickFile!(label);
    final file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[
        XTypeGroup(
          label: 'Images or PDF',
          extensions: <String>['png', 'jpg', 'jpeg', 'webp', 'pdf'],
        ),
      ],
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.lengthInBytes > _kMaxUploadBytes) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('File too large — please keep it under 5 MB'),
          ),
        );
      }
      return null;
    }
    // S5: photos shrink on the device before upload (JPEG q80, max
    // 1600px) — the latency fix. PDFs, small files and undecodable
    // bytes pass through unchanged; see ramadan_image_compress.dart.
    final compressed = compressForUpload(
      bytes: bytes,
      mime: _mimeFor(file.name),
      name: file.name,
    );
    return RamadanUploadFile(
      name: compressed.name,
      mime: compressed.mime,
      bytes: compressed.bytes,
    );
  }

  static String _mimeFor(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  void _continue() {
    if (_step == 0) {
      if (_detailsFormKey.currentState?.validate() != true) return;
      if (_sameAsMobile) {
        _whatsappController.text = _mobileController.text;
      }
      setState(() => _step = 1);
      return;
    }
    if (_step == 1) {
      if (_receipt == null) {
        setState(
          () => _receiptError =
              'Receipt required — upload your advance transfer '
              'receipt (PDF, JPG, PNG or WebP, up to 5 MB).',
        );
        return;
      }
      setState(() => _step = 2);
      return;
    }
    _submit();
  }

  Future<void> _submit() async {
    var hasError = false;
    if (_cnic == null) {
      _cnicError =
          'CNIC is required — upload a photo or scan of your CNIC/ID card '
          '(PDF, JPG, PNG or WebP, up to 5 MB).';
      hasError = true;
    }
    if (_passport == null) {
      _passportError =
          'Passport is required — upload a photo or scan of your passport '
          '(PDF, JPG, PNG or WebP, up to 5 MB).';
      hasError = true;
    }
    if (hasError) {
      setState(() {});
      return;
    }
    setState(() {
      _submitting = true;
      _submitError = null;
      _submitStage = null;
      _copiedRef = false;
    });
    final result = await _service.submit(
      package: _package,
      name: _nameController.text,
      mobile: _mobileController.text,
      whatsapp: _whatsappController.text,
      email: _emailController.text,
      receipt: _receipt!,
      cnic: _cnic!,
      passport: _passport!,
      // S5: staged honest status while the submit is in flight — the
      // service reports preparation of each file, then the send.
      onProgress: (stage) {
        if (!mounted) return;
        setState(() => _submitStage = stage);
      },
    );
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _submitStage = null;
      if (result.ok) {
        _successRef = result.ref;
      } else {
        _submitError =
            result.error ??
            'Something went wrong while sending your enrolment. Your '
                'details are still here — please try again.';
      }
    });
  }

  /// The staged submit status, and how far along the bar shows.
  ///
  /// The three preparation stages are quick (base64-encoding); the
  /// send is where the time goes, so it runs indeterminate rather than
  /// pretending a percentage.
  static String submitStageLabel(RamadanSubmitStage stage) {
    switch (stage) {
      case RamadanSubmitStage.preparingReceipt:
        return 'Preparing receipt… 1 of 3 files';
      case RamadanSubmitStage.preparingCnic:
        return 'Preparing CNIC… 2 of 3 files';
      case RamadanSubmitStage.preparingPassport:
        return 'Preparing passport… 3 of 3 files';
      case RamadanSubmitStage.sending:
        return 'Sending your enrolment…';
    }
  }

  static double? submitStageProgress(RamadanSubmitStage stage) {
    switch (stage) {
      case RamadanSubmitStage.preparingReceipt:
        return 0.25;
      case RamadanSubmitStage.preparingCnic:
        return 0.5;
      case RamadanSubmitStage.preparingPassport:
        return 0.75;
      case RamadanSubmitStage.sending:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: _successRef != null ? _buildSuccess() : _buildForm(),
        ),
      ),
    );
  }

  Widget _buildSuccess() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.check_circle, color: AppColors.gold600, size: 48),
        const SizedBox(height: 12),
        Text('Enrolment received', style: AppType.h3()),
        const SizedBox(height: 8),
        if (_successRef != null) ...[
          Text(
            'Your reference: $_successRef',
            style: AppType.body().copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.ink800,
            ),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: _successRef!),
              );
              if (mounted) setState(() => _copiedRef = true);
            },
            icon: Icon(
              _copiedRef ? Icons.check : Icons.copy,
              size: 18,
            ),
            label: Text(_copiedRef ? 'Copied' : 'Copy reference'),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          'Thank you — our team will contact you on WhatsApp to confirm '
          'your ${_package.tierName} Umrah enrolment and your payment '
          'schedule. Please keep your reference safe.',
          style: AppType.body(),
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: GoldButton(
            label: 'Message us on WhatsApp',
            icon: Icons.chat,
            onPressed: () => openWhatsApp(
              source: 'ramadan-offer-enrolment',
              service: 'umrah',
              message:
                  'Assalam-o-Alaikum, I enrolled for the Ramadan Umrah '
                  'installment offer${_successRef != null ? ' (ref: $_successRef)' : ''}. '
                  'Please confirm my enrolment.',
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ),
      ],
    );
  }

  Widget _buildForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Enrol for Ramadan Umrah', style: AppType.h3()),
            ),
            IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close),
              tooltip: 'Close',
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Enrolling for ${_package.tierName} Umrah · '
          '${formatPkr(_package.pricePkr)}',
          key: const ValueKey('ramadan-enrol-selected-package'),
          style: AppType.body(color: AppColors.ink500)
              .copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 16),
        _buildPackageSelector(),
        const SizedBox(height: 20),
        _buildStepIndicator(),
        const SizedBox(height: 20),
        if (_submitError != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.error),
            ),
            child: Text(_submitError!, style: AppType.body()),
          ),
          const SizedBox(height: 16),
        ],
        if (_step == 0) _buildDetailsStep(),
        if (_step == 1) _buildPaymentStep(),
        if (_step == 2) _buildDocumentsStep(),
        const SizedBox(height: 24),
        Row(
          children: [
            if (_step > 0)
              TextButton.icon(
                onPressed: _submitting
                    ? null
                    : () => setState(() => _step -= 1),
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('Back'),
              ),
            const Spacer(),
            Opacity(
              opacity: _submitting ? 0.5 : 1.0,
              child: GoldButton(
                label: _step == 2 ? 'Submit enrolment' : 'Continue',
                icon: _step == 2 ? Icons.check : Icons.arrow_forward,
                onPressed: _submitting ? () {} : _continue,
              ),
            ),
          ],
        ),
        if (_submitting) ...[
          const SizedBox(height: 16),
          LinearProgressIndicator(
            value: _submitStage == null
                ? null
                : submitStageProgress(_submitStage!),
          ),
          if (_submitStage != null) ...[
            const SizedBox(height: 8),
            Text(
              submitStageLabel(_submitStage!),
              style: AppType.bodyDense(),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildPackageSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Package',
          style: AppType.bodySmall(color: AppColors.ink800)
              .copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Row(
          children: kRamadanOfferPackages.map((package) {
            final selected = package.id == _package.id;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: InkWell(
                  key: ValueKey('ramadan-package-option-${package.id}'),
                  onTap: () => setState(() => _package = package),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 8,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.gold500.withValues(alpha: 0.10)
                          : Colors.white,
                      border: Border.all(
                        color: selected ? AppColors.gold500 : AppColors.line,
                        width: selected ? 2 : 1,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        if (selected)
                          const Icon(
                            Icons.check_circle,
                            color: AppColors.gold600,
                            size: 18,
                          )
                        else
                          const Icon(
                            Icons.circle_outlined,
                            color: AppColors.textSecondary,
                            size: 18,
                          ),
                        const SizedBox(height: 4),
                        Text(
                          package.tierName,
                          style: AppType.bodySmall(color: AppColors.ink800)
                              .copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          formatPkr(package.pricePkr),
                          style: AppType.bodyDense(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildStepIndicator() {
    return Row(
      children: List<Widget>.generate(_stepLabels.length, (index) {
        final isDone = index < _step;
        final isCurrent = index == _step;
        final color = isCurrent || isDone
            ? AppColors.ink800
            : AppColors.textSecondary;
        return Expanded(
          child: Column(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: isCurrent || isDone
                      ? AppColors.ink800
                      : AppColors.paper,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isCurrent || isDone
                        ? AppColors.ink800
                        : AppColors.line,
                  ),
                ),
                alignment: Alignment.center,
                child: isDone
                    ? const Icon(Icons.check, color: Colors.white, size: 18)
                    : Text(
                        '${index + 1}',
                        style: AppType.bodySmall(
                          color: isCurrent ? Colors.white : color,
                        ).copyWith(fontWeight: FontWeight.w800),
                      ),
              ),
              const SizedBox(height: 6),
              Text(
                _stepLabels[index],
                textAlign: TextAlign.center,
                style: AppType.bodyDense(color: color).copyWith(
                  fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildDetailsStep() {
    return Form(
      key: _detailsFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Step 1 of 3 — Your details', style: AppType.h3()),
          const SizedBox(height: 4),
          Text(
            'We will contact you on WhatsApp to confirm your enrolment.',
            style: AppType.body(),
          ),
          const SizedBox(height: 16),
          _textField(
            controller: _nameController,
            label: 'Full name',
            hint: 'e.g. Muhammad Ahmed',
            keyboardType: TextInputType.name,
            validator: (value) => validateRequired(value, 'Full name'),
          ),
          const SizedBox(height: 12),
          _textField(
            controller: _mobileController,
            label: 'Mobile number',
            hint: '0321 1234567',
            keyboardType: TextInputType.phone,
            validator: validatePakistaniMobile,
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            value: _sameAsMobile,
            onChanged: (value) {
              setState(() => _sameAsMobile = value ?? false);
              if (_sameAsMobile) {
                _whatsappController.text = _mobileController.text;
              }
            },
            title: Text(
              'Same as my mobile number',
              style: AppType.body(),
            ),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
          _textField(
            controller: _whatsappController,
            label: 'WhatsApp number',
            hint: '0321 1234567',
            keyboardType: TextInputType.phone,
            validator: validatePakistaniMobile,
          ),
          const SizedBox(height: 12),
          _textField(
            controller: _emailController,
            label: 'Email',
            hint: 'name@example.com',
            keyboardType: TextInputType.emailAddress,
            validator: validateEmail,
          ),
        ],
      ),
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required TextInputType keyboardType,
    required String? Function(String?) validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: TextInputAction.next,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
      ),
    );
  }

  Widget _buildPaymentStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Step 2 of 3 — Advance payment', style: AppType.h3()),
        const SizedBox(height: 4),
        Text(
          'Pay the 40% advance to any account below. Then upload '
          'your receipt.',
          style: AppType.body(),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.ink800,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Advance to pay now — 40% of '
                '${formatPkr(_package.pricePkr)}',
                style: AppType.bodySmall(
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                formatPkr(_package.advancePkr),
                style: AppType.h1(color: Colors.white),
              ),
              const SizedBox(height: 4),
              Text(
                'Remaining ${formatPkr(_package.balancePkr)} in '
                '6 monthly installments of '
                '${formatPkr(_package.monthlyPkr)}',
                style: AppType.body(
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const BankAccountsSection(),
        const SizedBox(height: 16),
        _uploadField(
          label: 'Payment receipt',
          hint: 'Upload the receipt for your advance transfer',
          file: _receipt,
          error: _receiptError,
          onPick: () async {
            final picked = await _pickFile('receipt');
            if (picked != null) {
              setState(() {
                _receipt = picked;
                _receiptError = null;
              });
            }
          },
          onRemove: () => setState(() => _receipt = null),
        ),
      ],
    );
  }

  Widget _buildDocumentsStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Step 3 of 3 — Documents', style: AppType.h3()),
        const SizedBox(height: 4),
        Text(
          'Only these two for now. We will ask for anything else '
          'after we contact you.',
          style: AppType.body(),
        ),
        const SizedBox(height: 16),
        _uploadField(
          label: 'CNIC / ID card',
          hint: 'Photo or scan of your CNIC or ID card',
          file: _cnic,
          error: _cnicError,
          onPick: () async {
            final picked = await _pickFile('cnic');
            if (picked != null) {
              setState(() {
                _cnic = picked;
                _cnicError = null;
              });
            }
          },
          onRemove: () => setState(() => _cnic = null),
        ),
        const SizedBox(height: 12),
        _uploadField(
          label: 'Passport',
          hint: 'Photo or scan of your passport',
          file: _passport,
          error: _passportError,
          onPick: () async {
            final picked = await _pickFile('passport');
            if (picked != null) {
              setState(() {
                _passport = picked;
                _passportError = null;
              });
            }
          },
          onRemove: () => setState(() => _passport = null),
        ),
      ],
    );
  }

  Widget _uploadField({
    required String label,
    required String hint,
    required RamadanUploadFile? file,
    required String? error,
    required VoidCallback onPick,
    required VoidCallback onRemove,
  }) {
    // S5: a picked file shows what it is — a thumbnail for images, a
    // document icon for PDFs — plus its name AND its size, so the
    // visitor can see the right file attached before submitting.
    final isImage = file != null && file.mime.startsWith('image/');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(
              color: error != null ? AppColors.error : AppColors.line,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              if (file != null && isImage)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    file.bytes,
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                    // A corrupt pick must not break the form: fall
                    // back to the generic image mark.
                    errorBuilder: (context, error, stackTrace) =>
                        const Icon(
                          Icons.image,
                          color: AppColors.textSecondary,
                          size: 28,
                        ),
                  ),
                )
              else
                Icon(
                  file != null
                      ? Icons.picture_as_pdf
                      : Icons.upload_file,
                  color: file != null
                      ? AppColors.gold600
                      : AppColors.textSecondary,
                  size: 28,
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: AppType.body(color: AppColors.ink800)
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      file != null ? file.name : hint,
                      style: AppType.bodyDense(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (file != null)
                      Text(
                        formatUploadSize(file.bytes.lengthInBytes),
                        style: AppType.bodyDense(),
                      )
                    else
                      Text(
                        'PDF, JPG, PNG or WebP · up to 5 MB',
                        style: AppType.bodyDense(),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (file == null)
                OutlinedButton(onPressed: onPick, child: const Text('Upload'))
              else ...[
                const Icon(
                  Icons.check_circle,
                  color: AppColors.gold600,
                  size: 20,
                ),
                const SizedBox(width: 4),
                TextButton(onPressed: onRemove, child: const Text('Remove')),
              ],
            ],
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(error, style: AppType.bodyDense(color: AppColors.error)),
        ],
      ],
    );
  }
}
