/// Who sees Accounts & Finance in the console: the one place that says so.
///
/// Finance stays with Accounts (owner, 23 December 2026). A button, a total
/// or a window of the Accounts desk is drawn for Accounts, by department or
/// by the CEO's tick "Also: work as Accounts", and for the CEO. For everybody
/// else it only refused, or showed figures they do nothing with.
///
/// This decides what is drawn. What a login may write is held by the
/// database and the server, as before.
library;

import 'cms_models.dart';

/// The parts of the Accounts desk, under the names the permissions module
/// gives them. Every place that draws one names its part, so that module
/// hands them out one by one by changing [showsFinance] alone: it asks for
/// the option's [id] there.
enum FinanceOption {
  /// The desk's own windows: the daily rates, the payments to verify, one
  /// payment for several invoices, vendor costs to post, every approval, a
  /// receipt to correct.
  desk('accounts.desk'),

  /// Writing into the ledger: a receipt, a sale, a cost.
  post('accounts.post'),

  /// Posting the rows of a service sheet, reversing and correcting them.
  postSheets('posting.post'),

  /// Outstanding and Collected above the invoice list.
  totals('invoices.totals');

  const FinanceOption(this.id);
  final String id;
}

/// Whether [me] is shown [option]: Accounts and the CEO. The Manager (the
/// Admin role) is not Accounts; a login still being loaded, or switched off,
/// is shown nothing.
bool showsFinance(StaffMember? me, FinanceOption option) =>
    me != null &&
    me.enabled &&
    (me.department == Department.superAdmin || me.worksAccounts);
