/// One-click import of everything the public website currently shows
/// from built-in sample content into the live backend, so every card,
/// rate and listing can be edited, disabled, reordered or deleted from
/// the admin portal. Idempotent: each collection is only seeded while
/// it is still empty — real data is never overwritten.
library;

import '../core/utils/format.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'content/services_data.dart';
import 'firebase/firebase_bootstrap.dart';
import 'models/group_ticket.dart';
import 'sample_data.dart';

/// Seeds all frontend sample data. Returns how many records were written.
Future<int> seedFrontendData() async {
  if (!FirebaseBootstrap.initialized) return 0;
  final db = FirebaseFirestore.instance;
  var written = 0;

  Future<bool> isEmpty(String collection) async =>
      (await db.collection(collection).limit(1).get()).docs.isEmpty;

  // ── Packages & tours (storefront cards) ────────────────────────────────
  if (await isEmpty('packages')) {
    final batch = db.batch();
    for (final (i, p) in SampleData.packages.indexed) {
      batch.set(db.collection('packages').doc(p.id), {
        ...p.toMap(),
        'order': i,
      });
      written++;
    }
    await batch.commit();
  }

  // ── Service categories, services and rate options ──────────────────────
  // Mirrors the rate cards on the landing page (hotels, flights,
  // transport, visas) so the same data is editable in the backend.
  if (await isEmpty('categories')) {
    final batch = db.batch();

    void category(String id, String title, String subtitle, String icon,
        String dept, int order) {
      batch.set(db.collection('categories').doc(id), {
        'title': title,
        'subtitle': subtitle,
        'icon': icon,
        'dept': dept,
        'order': order,
        'enabled': true,
      });
      written++;
    }

    var serviceOrder = 0;
    String service(String categoryId, String title, String description) {
      final doc = db.collection('services').doc();
      batch.set(doc, {
        'categoryId': categoryId,
        'title': title,
        'description': description,
        'order': serviceOrder++,
        'enabled': true,
      });
      written++;
      return doc.id;
    }

    var rateOrder = 0;
    void rate(String serviceId, String label, num pricePkr,
        String detail) {
      batch.set(db.collection('rates').doc(), {
        'serviceId': serviceId,
        'label': label,
        'pricePkr': money2(pricePkr),
        'detail': detail,
        'order': rateOrder++,
        'enabled': true,
      });
      written++;
    }

    category('hotels', 'Haram Hotels', 'Makkah & Madinah stays',
        'hotel', 'hotels', 0);
    for (final h in hotelRates) {
      final id = service('hotels', h.name,
          '${h.city} · ${h.distance} · ${h.category}');
      rate(id, 'Per night', h.perNightPkr, h.distance);
    }

    category('flights', 'Air Tickets', 'Return airfares',
        'flight', 'ticketing', 1);
    for (final f in flightRoutes) {
      final id = service('flights', '${f.from} › ${f.to}',
          f.airlineHint);
      rate(id, 'Return fare from', f.fromPkr,
          f.tag == null ? '' : f.tag!);
    }

    category('transport', 'Saudi Transport',
        'Airport transfers & Ziyarat', 'transport', 'transport', 2);
    for (final t in transportOptions) {
      final id = service('transport', '${t.vehicle} (${t.capacity})',
          t.route);
      rate(id, 'From', t.fromPkr, t.route);
    }

    category('visas', 'Visa Services', 'E-visas & assistance',
        'visa', 'visas', 3);
    for (final v in visaRates) {
      final id = service('visas', v.country, v.type);
      rate(id, v.type, v.fromPkr, 'Processing ${v.days}');
    }

    await batch.commit();
  }

  // ── Sample group tickets (from the popular Umrah routes) ───────────────
  if (await isEmpty('groupTickets')) {
    final batch = db.batch();
    var order = 0;
    for (final f in flightRoutes.where((f) => f.tag == 'UMRAH')) {
      batch.set(
          db.collection('groupTickets').doc(),
          GroupTicket(
            tripType: TripType.returnTrip,
            segments: [
              FlightSegment(
                  airline: f.airlineHint.split('·').first.trim(),
                  fromCity: f.from,
                  toCity: f.to),
              FlightSegment(
                  airline: f.airlineHint.split('·').first.trim(),
                  fromCity: f.to,
                  toCity: f.from),
            ],
            airline: f.airlineHint.split('·').first.trim(),
            baggage: '30kg + 7kg hand carry',
            seatsTotal: 40,
            seatsAvailable: 40,
            sellingPrice: f.fromPkr,
            status: 'available',
            notes: 'Sample group — update dates, seats and fare from '
                'the admin portal.',
            order: order++,
          ).toMap());
      written++;
    }
    await batch.commit();
  }

  // ── Booking document requirements ───────────────────────────────────────
  if (await isEmpty('docRequirements')) {
    final batch = db.batch();
    const docs = [
      ('Passport (minimum 6 months validity)', 'all'),
      ('CNIC copy', 'all'),
      ('Passport-size photograph (white background)', 'all'),
      ('Vaccination certificate', 'umrah'),
      ('Bank statement (last 6 months)', 'tours'),
    ];
    for (final (i, d) in docs.indexed) {
      batch.set(db.collection('docRequirements').doc(), {
        'title': d.$1,
        'appliesTo': d.$2,
        'order': i,
        'enabled': true,
      });
      written++;
    }
    await batch.commit();
  }

  return written;
}
