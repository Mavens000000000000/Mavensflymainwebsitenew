/// "I am away…", for oneself and, on the board, for a colleague
/// (DESIGN-ASSIGN 6.6).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/lead_desk_models.dart';

/// [person] null: the one who is signed in. He writes his own record
/// (`staff/{email}.notify.leadsAway`); for a colleague the server does.
Future<void> showAwaySheet(
  BuildContext context,
  WidgetRef ref, {
  DeskPerson? person,
}) => throw UnimplementedError('builder A');

/// The line over the list while the one who is signed in is away: "You are
/// away until Tue 10:00 AM. I am back". Nothing otherwise.
class AwayLine extends ConsumerWidget {
  const AwayLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => const SizedBox.shrink();
}
