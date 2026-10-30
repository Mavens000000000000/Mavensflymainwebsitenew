/// Confirmed bookings + vouchers — mirrors the Sheets system.
///
/// Two invariants from the study, enforced here by CONSTRUCTION (not by a
/// comment asking the next reader nicely):
/// 1. Bookings carry NO money columns — `MFLY-BKG-YYYY-NNNN` is created
///    when a quotation reaches a confirmed status. The booking view-model
///    below has no amount field at all, so a price cannot be rendered.
/// 2. Vouchers are PRICE-FREE — `MFLY-VCH-YYYY-NNNN` in 7 scopes
///    (FULL/HOTEL/TRANSPORT/ZIYARAT/VISA/FLIGHT/TOUR) with an APPROVED
///    stamp. `AdminVoucher.issue` REFUSES any view-model that carries an
///    amount before a number is issued — the same refusal the study
///    documents in the web app.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';
import '../../../data/models/cms_models.dart';
import '../widgets/admin_ui.dart';
import 'admin_quotation_models.dart';

/// A confirmed booking. NOTE: no amount fields exist on this class —
/// bookings carry no money by design (operations-safe).
class AdminBooking {
  const AdminBooking({
    required this.number,
    required this.quotationNo,
    required this.customer,
    required this.type,
    required this.clientType,
    required this.totalPax,
    required this.takeOff,
    required this.returnDate,
    required this.status,
  });

  /// `MFLY-BKG-YYYY-NNNN`.
  final String number;
  final String quotationNo;
  final String customer;
  final QuotationType type;
  final QuotationClientType clientType;
  final int totalPax;
  final DateTime takeOff;
  final DateTime returnDate;
  final QuotationStatus status;
}

/// A voucher request. Amounts are NOT representable here on purpose.
class AdminVoucherRequest {
  const AdminVoucherRequest({
    required this.quotationNo,
    required this.scope,
    required this.customer,
  });

  final String quotationNo;
  final VoucherScope scope;
  final String customer;
}

/// Voucher issuance with the price-free invariant enforced.
///
/// Throws [StateError] if a voucher is ever requested against a quotation
/// whose view-model carries pricing — mirroring the web app's refusal.
class AdminVoucher {
  const AdminVoucher._();

  /// Issues `MFLY-VCH-YYYY-NNNN`. `carriesAmounts` must be false; the
  /// caller proves the view-model is price-free before a number is issued.
  static String issue(AdminVoucherRequest request,
      {required bool carriesAmounts}) {
    if (carriesAmounts) {
      throw StateError(
        'Vouchers cannot carry prices — refused before numbering '
        '(mirrors the web app rule).',
      );
    }
    // Numbering itself is issued by the web app under a lock; the UI
    // never allocates MFLY-VCH numbers.
    throw UnimplementedError(
      'Voucher numbers are issued by the web app (MFLY-VCH-YYYY-NNNN).',
    );
  }
}

/// Bookings + vouchers tab set.
class AdminQuotationBookings extends StatelessWidget {
  const AdminQuotationBookings({required this.viewer, super.key});

  final StaffMember viewer;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionToolbar(
            title: 'Bookings & vouchers',
            subtitle: 'Confirmed work — money-free by design',
          ),
          TabBar(
            labelColor: cc.ink800,
            unselectedLabelColor: cc.textSecondary,
            indicatorColor: cc.ink500,
            tabs: const [
              Tab(text: 'CONFIRMED BOOKINGS'),
              Tab(text: 'VOUCHERS'),
            ],
          ),
          const Expanded(
            child: TabBarView(
              children: [
                _BookingsTab(),
                _VouchersTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BookingsTab extends StatelessWidget {
  const _BookingsTab();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Setting a quotation to a confirmed status creates '
            'MFLY-BKG-YYYY-NNNN in the confirmed bookings register. '
            'Bookings carry no money columns — operations work from the '
            'itinerary, never the price.',
            style: AppType.bodySmall(color: cc.textSecondary),
          ),
          const SizedBox(height: 12),
          const Expanded(
            child: EmptyState(
              icon: Icons.event_available_outlined,
              title: 'No bookings yet',
              message: 'Confirmed quotations appear here as '
                  'MFLY-BKG-YYYY-NNNN bookings.',
            ),
          ),
        ],
      ),
    );
  }
}

class _VouchersTab extends StatefulWidget {
  const _VouchersTab();

  @override
  State<_VouchersTab> createState() => _VouchersTabState();
}

class _VouchersTabState extends State<_VouchersTab> {
  VoucherScope _scope = VoucherScope.full;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Voucher scope', style: AppType.h3()),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final s in VoucherScope.values)
                ConsoleSelectCard(
                  label: s.label,
                  selected: _scope == s,
                  stretch: false,
                  onSelected: (_) => setState(() => _scope = s),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: cc.ink50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: cc.line),
            ),
            child: Row(
              children: [
                Icon(Icons.verified_outlined,
                    size: 16, color: cc.ink700),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Vouchers are price-free with an APPROVED stamp. Any '
                    'amount in the voucher view-model is refused before a '
                    'MFLY-VCH-YYYY-NNNN number is issued.',
                    style: AppType.bodySmall(color: cc.ink700),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () {
              // carriesAmounts: false is the proof — the request type
              // cannot represent amounts at all.
              try {
                AdminVoucher.issue(
                  AdminVoucherRequest(
                    quotationNo: '',
                    scope: _scope,
                    customer: '',
                  ),
                  carriesAmounts: false,
                );
              } on UnimplementedError catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(e.message ?? 'Web app issues numbers')),
                );
              }
            },
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('Print voucher'),
          ),
        ],
      ),
    );
  }
}
