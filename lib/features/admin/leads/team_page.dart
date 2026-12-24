/// Team: Today, Performance, Who gets new leads (DESIGN-ASSIGN 6.1, 6.2, 6.5).
/// A page inside the Leads section, for lead managers.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'lead_ask.dart';

class TeamPage extends ConsumerWidget {
  const TeamPage({super.key, this.tab = TeamTab.today, required this.onBack});

  final TeamTab tab;

  /// Back to the list.
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      throw UnimplementedError('builder A');
}
