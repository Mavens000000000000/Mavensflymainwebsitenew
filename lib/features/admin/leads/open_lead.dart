/// The one door to a lead, for the list, the bell, the dashboard, a booking
/// and the board: mine or a manager's opens the window; a free one the claim
/// window; a colleague's says "This lead is with a colleague."
/// (DESIGN-DAY 8, audit A2).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// [path] is `collection/id`. [walk]: the list it was opened from, for "1 of
/// 3" and next and previous.
Future<void> openLead(
  BuildContext context,
  WidgetRef ref,
  String path, {
  List<String> walk = const [],
}) => throw UnimplementedError('builder L');
