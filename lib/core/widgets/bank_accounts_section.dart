import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/app_constants.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import 'external_links.dart';

/// Official MavensFLY bank accounts — supplied by the owner
/// (Bank Account Details PDF, updated 9 November 2026).
///
/// These values are the company's real payment details. Do NOT edit them
/// without the owner: a wrong digit sends a customer's money nowhere.
/// The desk changes them only by replacing this list from a new
/// owner-supplied document — never from memory, never from a guess.
///
/// Grouped exactly as the PDF groups them: COMPANY accounts first,
/// then the OWNER'S accounts. The UBL account carries its branch code,
/// as the PDF does.
enum BankAccountGroup { company, owner }

class BankAccount {
  const BankAccount({
    required this.bankName,
    required this.accountTitle,
    required this.accountNumber,
    required this.iban,
    required this.group,
    this.branchCode,
  });

  final String bankName;
  final String accountTitle;
  final String accountNumber;
  final String iban;
  final BankAccountGroup group;

  /// Shown as a chip under the bank name (UBL only, per the PDF).
  final String? branchCode;
}

/// The four official accounts, in PDF order.
const kMavensFlyBankAccounts = <BankAccount>[
  BankAccount(
    bankName: 'Askari Bank Limited',
    accountTitle: 'MAVENS FLY TRAVEL AND TOURS (SMC-PRIVATE)',
    accountNumber: '01070900007520',
    iban: 'PK08ASCM0001070900007520',
    group: BankAccountGroup.company,
  ),
  BankAccount(
    bankName: 'United Bank Limited',
    accountTitle: 'MAVENS FLY TRAVEL AND TOURS SMC PVT LTD',
    accountNumber: '406745772',
    iban: 'PK31UNIL0109000406745772',
    group: BankAccountGroup.company,
    branchCode: '0357',
  ),
  BankAccount(
    bankName: 'JS Bank Limited',
    accountTitle: 'MUKHTAR ALI',
    accountNumber: '0001336425',
    iban: 'PK24JSBL9104000001336425',
    group: BankAccountGroup.owner,
  ),
  BankAccount(
    bankName: 'Meezan Bank Limited',
    accountTitle: 'MUKHTAR ALI',
    accountNumber: '02780113893197',
    iban: 'PK71MEZN0002780113893197',
    group: BankAccountGroup.owner,
  ),
];

/// The reusable Banks section for every customer payment step
/// (`/book/:id` and `/apply-visa/:slug`).
///
/// One widget, used everywhere, so the accounts can never drift between
/// flows: all four accounts, grouped COMPANY / OWNER'S, each value with
/// its own Copy button and visible "Copied" feedback; the match-the-title
/// instruction; the safety note; and the navy receipt + WhatsApp band
/// (the PDF's own layout, in the site's locked navy/blue tokens).
///
/// Copy uses the framework clipboard (`flutter/services`) — no new
/// dependency. Copy buttons are ≥44px. Bank details are static text:
/// nothing here animates.
class BankAccountsSection extends StatelessWidget {
  const BankAccountsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final company = kMavensFlyBankAccounts
        .where((a) => a.group == BankAccountGroup.company)
        .toList(growable: false);
    final owner = kMavensFlyBankAccounts
        .where((a) => a.group == BankAccountGroup.owner)
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Icon(Icons.account_balance_outlined,
              color: AppColors.gold700, size: 20),
          const SizedBox(width: 8),
          Text('Pay by bank transfer',
              style: AppType.h3().copyWith(fontSize: 15)),
        ]),
        const SizedBox(height: AppSpace.sm),
        Text(
          'Transfer to any account below. Please match the account title '
          'in your banking app before you confirm.',
          style: AppType.bodySmall(color: AppColors.textPrimary),
        ),
        const SizedBox(height: AppSpace.lg),
        Text('COMPANY ACCOUNTS',
            style: AppType.eyebrow(color: AppColors.gold600)),
        const SizedBox(height: AppSpace.sm),
        for (final account in company) ...[
          _BankAccountCard(account: account),
          const SizedBox(height: AppSpace.sm),
        ],
        const SizedBox(height: AppSpace.sm),
        Text("OWNER'S ACCOUNTS",
            style: AppType.eyebrow(color: AppColors.gold600)),
        const SizedBox(height: AppSpace.sm),
        for (final account in owner) ...[
          _BankAccountCard(account: account),
          const SizedBox(height: AppSpace.sm),
        ],
        const SizedBox(height: AppSpace.sm),
        // Safety note — the PDF's own words, kept verbatim.
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: AppColors.ink50,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.ink100),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.shield_outlined,
                  size: 18, color: AppColors.gold700),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'For your safety: MavensFLY receives payments only in '
                  'the accounts listed on this page. We never change bank '
                  'details over a call or message. If anyone asks you to '
                  'pay into a different account, confirm with us on '
                  'WhatsApp first.',
                  style: AppType.bodySmall(
                      color: AppColors.textPrimary),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.md),
        // Navy receipt + WhatsApp band — the PDF's payment-confirmation
        // band, in the site's ink gradient.
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpace.lg),
          decoration: BoxDecoration(
            gradient: AppColors.inkGradient,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('PAYMENT CONFIRMATION',
                  style: AppType.eyebrow(color: Colors.white)
                      .copyWith(fontSize: 11)),
              const SizedBox(height: AppSpace.sm),
              Text(
                'After completing the payment, kindly share the payment '
                'receipt along with the required documents, so we can '
                'proceed with your booking process.',
                style: AppType.body(color: Colors.white),
              ),
              const SizedBox(height: AppSpace.md),
              Semantics(
                button: true,
                label: 'Send your receipt on WhatsApp '
                    '${AppConstants.whatsappDisplay}',
                child: InkWell(
                  onTap: () => openWhatsApp(
                    message: 'Assalam o Alaikum! I have made the bank '
                        'transfer and I am sending my payment receipt.',
                  ),
                  borderRadius:
                      BorderRadius.circular(AppRadius.sm),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        const Icon(Icons.chat,
                            size: 18, color: Colors.white),
                        const SizedBox(width: 8),
                        Text('WHATSAPP',
                            style: AppType.eyebrow(color: Colors.white)
                                .copyWith(fontSize: 11)),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            AppConstants.whatsappDisplay,
                            style: AppType.h3(color: Colors.white)
                                .copyWith(fontSize: 16),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One account: bank name (+ branch chip) and three labelled, copyable
/// rows — title, number, IBAN.
class _BankAccountCard extends StatelessWidget {
  const _BankAccountCard({required this.account});

  final BankAccount account;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.ink200, width: 1.2),
        boxShadow: AppShadows.rest,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(account.bankName,
                    style: AppType.h3().copyWith(fontSize: 15)),
              ),
              if (account.branchCode != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.ink50,
                    borderRadius:
                        BorderRadius.circular(AppRadius.pill),
                    border: Border.all(color: AppColors.ink100),
                  ),
                  child: Text('Branch Code ${account.branchCode}',
                      style: AppType.bodySmall(
                              color: AppColors.textSecondary)
                          .copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w700)),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpace.md),
          _CopyRow(label: 'ACCOUNT TITLE', value: account.accountTitle),
          const SizedBox(height: AppSpace.sm),
          _CopyRow(label: 'ACCOUNT NUMBER', value: account.accountNumber),
          const SizedBox(height: AppSpace.sm),
          _CopyRow(label: 'IBAN', value: account.iban),
        ],
      ),
    );
  }
}

/// One labelled value with its own Copy button.
///
/// The value is full-width and wraps if it must (a 24-character IBAN on
/// a 320px phone); the Copy button copies the exact string either way,
/// so the user never retypes a number.
class _CopyRow extends StatelessWidget {
  const _CopyRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: AppType.labelSmall(
                      color: AppColors.textTertiary)),
              const SizedBox(height: 2),
              Text(value,
                  style: AppType.h3().copyWith(
                    fontSize: 15,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  )),
            ],
          ),
        ),
        const SizedBox(width: AppSpace.sm),
        _CopyButton(label: label, value: value),
      ],
    );
  }
}

/// A ≥44px Copy button with visible "Copied" feedback next to it.
///
/// Feedback is inline text, not a SnackBar: a SnackBar would cover the
/// submit button below, and the dev skill asks for the confirmation
/// next to the button.
class _CopyButton extends StatefulWidget {
  const _CopyButton({required this.label, required this.value});

  final String label;
  final String value;

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.value));
    if (!mounted) return;
    setState(() => _copied = true);
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Copy ${widget.label.toLowerCase()}',
      child: OutlinedButton.icon(
        onPressed: _copy,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(72, 44),
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
        icon: Icon(_copied ? Icons.check : Icons.content_copy,
            size: 16,
            color:
                _copied ? AppColors.success : AppColors.gold700),
        label: Text(_copied ? 'Copied' : 'Copy',
            style: AppType.button().copyWith(
                fontSize: 13,
                color: _copied
                    ? AppColors.success
                    : AppColors.gold700)),
      ),
    );
  }
}
