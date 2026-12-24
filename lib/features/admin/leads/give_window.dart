/// "Give this lead to": one window for one lead, for many, and for sharing
/// out (DESIGN-ASSIGN 6.3 and 6.4).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/lead_desk_models.dart';
import '../../../data/lead_fields.dart';
import '../../../data/models/cms_models.dart';

/// What is to be given, as the caller knows it.
class GiveAsk {
  const GiveAsk(
    this.leads, {
    this.lead,
    this.service = '',
    this.about = '',
    this.share = false,
    this.cannotWait = const [],
    this.old = false,
  });

  /// In the order they are dealt out.
  final List<LeadSeen> leads;

  /// One lead: the window says what it is about and until when it wants a
  /// call.
  final Lead? lead;

  /// For "Next in turn"; '' when they are of several services.
  final String service;

  /// "7 Hotel, 5 Umrah / Hajj. Nobody has them yet." or the board's sentence.
  final String about;

  /// Opens as "Share out", with everybody ticked who is here.
  final bool share;

  /// Of [leads]: "What cannot wait 2 | All 9".
  final List<LeadSeen> cannotWait;

  /// An old list: "How many now?", no limit, nothing measured.
  final bool old;
}

/// What the server did, or null when the window was left without a press: the
/// ticks in the list stay then.
Future<GiveResult?> showGiveLeads(
  BuildContext context,
  WidgetRef ref,
  GiveAsk ask,
) => throw UnimplementedError('builder A');
