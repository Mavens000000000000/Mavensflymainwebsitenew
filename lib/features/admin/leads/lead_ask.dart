/// What the leads page should show when it opens next: set by the board, the
/// dashboard, the bell and the settings card, read once by the page.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The numbers above the list that can be switched on.
enum LeadNumber {
  callNow,
  available,
  today,
  late,
  all,
  held,
  handling,
  fresh,
  converted,
  lost,
  closed,
}

enum TeamTab { today, performance, rules }

class LeadAsk {
  const LeadAsk({this.number, this.holder = '', this.team});
  final LeadNumber? number;
  final String holder; // e-mail: this person's leads
  final TeamTab? team; // the Team page instead of the list
}

class LeadAskNotifier extends Notifier<LeadAsk?> {
  @override
  LeadAsk? build() => null;

  void ask(LeadAsk what) => state = what;

  /// The page took it.
  void done() => state = null;
}

final leadAskProvider = NotifierProvider<LeadAskNotifier, LeadAsk?>(
  LeadAskNotifier.new,
);
