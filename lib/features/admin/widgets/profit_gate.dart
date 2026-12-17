/// Who is shown profit. Beside an entry and on a dashboard: the CEO.
/// In the reports: the CEO and whoever the CEO ticked
/// (`accounts.profit`). Owner decision 2026-12-17.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/permissions.dart';
import '../admin_providers.dart';

final profitVisibleProvider = Provider<bool>(
    (ref) => canSeeProfit(ref.watch(staffSelfProvider).value));

final profitReportsVisibleProvider = Provider<bool>(
    (ref) => canSeeProfitReports(ref.watch(staffSelfProvider).value));

/// Shows [child] to the CEO only; nothing to anyone else.
class ProfitOnly extends ConsumerWidget {
  const ProfitOnly({super.key, required this.child, this.reports = false});
  final Widget child;

  /// True on a report: the `accounts.profit` grant counts too.
  final bool reports;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(
          reports ? profitReportsVisibleProvider : profitVisibleProvider)
      ? child
      : const SizedBox.shrink();
}
