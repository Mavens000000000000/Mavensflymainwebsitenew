/// What a lead is called, in words, and what others may read of it. Pure.
/// Ported 1:1 from scratch leads/mock/day-src/logic.js.
library;

import 'lead_fields.dart';
import 'models/cms_models.dart';

/// "Hotel", "Umrah / Hajj" …; the category of the lead, else of its words.
String serviceWord(Lead l) =>
    kLeadServices[l.category] ?? kLeadServices[l.dept] ?? 'Other';

/// The customer's name when there is one and [mayRead] allows it, else the
/// request: "Hotel in Makkah". Never a number or an address.
String leadTitle(Lead l, {required bool mayRead}) =>
    throw UnimplementedError('builder L');

/// The request in one line: "Hotel in Makkah · 4 star · 12 Jan · 5 nights".
String leadAsks(Lead l) => throw UnimplementedError('builder L');

/// For lines that others read (bell, activity): "MF-REQ-1042", without one
/// "Umrah lead of 20 Dec". Never name or number (audit A3, F5).
String leadRef(Lead l) => throw UnimplementedError('builder L');
