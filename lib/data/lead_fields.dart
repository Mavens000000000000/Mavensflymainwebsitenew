/// What the lead desk (the server) and the lead's window write on a lead,
/// read in one place. Every field may be missing: an old lead has none.
/// Owner, status and follow-up are read by `LeadOwnership`.
library;

import 'lead_ownership.dart';
import 'models/cms_models.dart';

/// The services a lead can be about, in the order of every menu. The word is
/// the one on the screens; 'sales' is a lead whose words name no service.
const kLeadServices = <String, String>{
  'umrah': 'Umrah / Hajj',
  'visas': 'Visa',
  'hotels': 'Hotel',
  'ticketing': 'Air ticket',
  'groupTickets': 'Group tickets',
  'transport': 'Transport',
  'tours': 'Tour',
  'sales': 'Other',
};

/// The last call, WhatsApp or e-mail (`lastContact`, a map: the Central Leads
/// register copies plain fields into a cell). [text] is what came of it:
/// empty means the question "What happened?" is still open.
class LeadContact {
  const LeadContact(this.kind, this.text, this.at, this.by);
  final String kind; // call | whatsapp | email
  final String text;
  final DateTime? at;
  final String by;
}

/// The same customer's earlier lead and who had it. [name] is for managers.
class LeadBefore {
  const LeadBefore(this.lead, this.who, this.name, this.at);
  final String lead;
  final String who;
  final String name;
  final DateTime? at;
}

/// What a lead became: a booking, an invoice, or a sentence of the seller.
class LeadSale {
  const LeadSale(this.kind, this.number, this.text, this.at);
  final String kind; // booking | invoice | said
  final String number;
  final String text;
  final DateTime? at;
}

DateTime? _time(Object? v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;
String _text(Object? v) => v is String ? v.trim() : '';
Map<String, dynamic>? _map(Object? v) => v is Map && v.isNotEmpty
    ? {for (final e in v.entries) '${e.key}': e.value}
    : null;

extension LeadFields on Lead {
  /// `collection/id`: how routes, notices and the board name a lead.
  String get path => '$collection/$id';

  /// What the lead is about, a key of [kLeadServices]: chosen by hand or
  /// found by the server; '' on a lead from before the lead desk.
  String get category => _text(raw['category']);

  /// First contact since the present holder got it, by anybody; the clock
  /// stops there. '' again after every move.
  DateTime? get heldContactAt => _time(raw['heldContactAt']);

  /// The same, by the holder himself: what counts for him.
  DateTime? get ownContactAt => _time(raw['ownContactAt']);

  /// When the customer sent the same enquiry again.
  DateTime? get wroteAgainAt => _time(raw['resubmittedAt']);

  LeadContact? get lastContact {
    final m = _map(raw['lastContact']);
    if (m == null) return null;
    return LeadContact(
      _text(m['kind']),
      _text(m['text']),
      _time(m['at']),
      _text(m['by']),
    );
  }

  /// Call before; null while no limit is on.
  DateTime? get callBy => _time(raw['callBy']);

  /// When it goes to the next person by itself; null: it stays.
  DateTime? get passAt => _time(raw['passAt']);

  /// night | nobody | noList | tried | imported | before | noNumber | putBack
  String get waitWhy => _text(raw['waitWhy']);

  /// turn | fewest | only | known | campaign | next | manager | share | claim
  /// | typed | before
  String get givenHow => _text(raw['givenHow']);
  String get givenWhy => _text(raw['givenWhy']);

  /// How often the machine passed it on; after two it is free for all.
  int get passes => raw['passes'] is num ? (raw['passes'] as num).toInt() : 0;

  LeadBefore? get knownFrom {
    final m = _map(raw['knownFrom']);
    if (m == null) return null;
    return LeadBefore(
      _text(m['lead']),
      _text(m['who']),
      _text(m['name']),
      _time(m['at']),
    );
  }

  LeadSale? get convertedTo {
    final m = _map(raw['convertedTo']);
    if (m == null) return null;
    return LeadSale(
      _text(m['kind']),
      _text(m['number']),
      _text(m['text']),
      _time(m['at']),
    );
  }

  /// The holder on this screen, for the server to compare.
  LeadSeen get seen => (collection: collection, id: id, seen: owner);
}

/// A lead as somebody saw it: the server refuses a gift when the holder has
/// changed since. [seen] is the holder's e-mail, '' for a free lead.
typedef LeadSeen = ({String collection, String id, String seen});
