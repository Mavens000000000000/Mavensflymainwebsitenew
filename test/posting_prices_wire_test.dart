// What the Posting Center sends and reads of a price: the new parts of the
// contract of 22 December, always beside the parts of today, because the
// server and the console go live some minutes apart.
//
// Every name and figure is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/hotel_pricing.dart';
import 'package:mavensfly/data/service_posting.dart';

const _nightly = HotelPrice(basis: HotelRateMode.perRoomNight, rate: '470',
    currency: 'SAR', roe: '77');
const _cost = HotelPrice(basis: HotelRateMode.total, rate: '246400');
const PostingFx _fx = (currency: 'SAR', amount: '3760', rate: '77');

/// A server that has not heard of the new parts.
class _Today extends ServicePostingApi {
  final calls = <String>[];
  @override
  Future<List<String>> update(String id, Map<String, String> fields,
      {TravelSeen? travelSeen, ({PostingFx? fx})? pricedAt,
      String? description}) async {
    calls.add('update $id $fields ${pricedAt?.fx}');
    return const [];
  }

  @override
  Future<PostingOutcome> post(List<String> ids, {String agentId = '',
      Map<String, num> rates = const {},
      Map<String, ({String vendorId, num costPkr})> costs = const {},
      Map<String, PostingFx> rateFx = const {},
      Map<String, PostingFx> costFx = const {}, String departure = '',
      String returnDate = '', List<String> datesOver = const [],
      String description = ''}) async {
    calls.add('post $ids $agentId $rates $costs $rateFx $costFx');
    return const PostingOutcome(postings: [], already: 0);
  }

  @override
  Future<PostedEdit> editPosted(String id, {required String agentId,
      required Map<String, String> fields,
      ({String vendorId, num costPkr})? cost, PostingFx? costFx,
      bool clearCost = false, String reason = '',
      TravelSeen? travelSeen}) async {
    calls.add('edit $id $fields $cost $costFx');
    return (invoice: '', agentName: '', amountPkr: 0, moved: false, bill: '',
      billPkr: 0, vendorName: '', voidedBill: '');
  }

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError();
}

void main() {
  test('a posting carries the price as it was typed, and today\'s rupees',
      () {
    expect(
        postBody(['r1', 'r2'], const PostingWorkings(
            rates: {'r1': _nightly},
            costs: {'r1': _cost},
            roeReasons: {'SAR|78': 'Agreed with the agent'}),
            agentId: 'AG1',
            rates: {'r1': 289520, 'r2': 50000},
            costs: {'r1': (vendorId: 'V1', costPkr: 246400)},
            rateFx: {'r1': _fx},
            description: 'Group of January'),
        {
          'ids': ['r1', 'r2'],
          'agentId': 'AG1',
          'rates': {'r1': 289520, 'r2': 50000},
          'costs': {'r1': {'vendorId': 'V1', 'costPkr': 246400}},
          'fx': {
            'rates': {
              'r1': {'currency': 'SAR', 'amount': '3760', 'rate': '77'},
            },
            'costs': <String, Object>{},
          },
          'description': 'Group of January',
          'pricing': {
            'rates': {
              'r1': {'basis': 'perRoomNight', 'rate': '470',
                'currency': 'SAR', 'roe': '77', 'roeReason': ''},
            },
            'costs': {
              'r1': {'basis': 'total', 'rate': '246400', 'currency': 'PKR',
                'roe': '', 'roeReason': ''},
            },
          },
          'roeReasons': {'SAR|78': 'Agreed with the agent'},
        });
  });

  test('every posting says that this console asks for reasons, also when '
      'there is none', () {
    final body = postBody(['r1'], const PostingWorkings());
    expect(body, {'ids': ['r1'], 'roeReasons': <String, String>{}});
    // The key is the currency and the rate as the server writes it.
    for (final (roe, key) in [(77, 'SAR|77'), (77.0, 'SAR|77'),
        (77.5, 'SAR|77.5'), (78.125, 'SAR|78.125')]) {
      expect(PostingWorkings.key('SAR', roe), key);
    }
  });

  test('a correction says a price only when one was changed', () {
    expect(updateBody('r1', {'name': 'Traveller One'}),
        {'id': 'r1', 'fields': {'name': 'Traveller One'}});
    expect(
        updateBody('r1', {'salePkr': '289520'},
            pricedAt: (fx: _fx),
            pricing: (price: _nightly.because('Agreed with the agent')),
            roeReason: 'Agreed with the agent'),
        {
          'id': 'r1',
          'fields': {'salePkr': '289520'},
          'pricedAt': {'currency': 'SAR', 'amount': '3760', 'rate': '77',
            'roeReason': 'Agreed with the agent'},
          'pricing': {'basis': 'perRoomNight', 'rate': '470',
            'currency': 'SAR', 'roe': '77',
            'roeReason': 'Agreed with the agent'},
        });
    // Taken off: said, and not left out.
    final off = updateBody('r1', {'salePkr': ''},
        pricedAt: (fx: null), pricing: (price: null));
    expect(off.containsKey('pricing') && off['pricing'] == null, isTrue);
    expect(off.containsKey('pricedAt') && off['pricedAt'] == null, isTrue);
    // A price of another service: the server is told that nobody gave a
    // reason, or it would take this for a console that never asks.
    expect(updateBody('v1', {}, pricedAt: (fx: _fx))['pricedAt'],
        containsPair('roeReason', ''));
  });

  test('the correction of a posted stay carries both prices', () {
    expect(
        editPostedBody('r1', agentId: '', fields: {'salePkr': '289520'},
            cost: (vendorId: 'V1', costPkr: 246400), costFx: null,
            price: _nightly, costPrice: _cost, reason: 'Wrong month'),
        {
          'id': 'r1',
          'fields': {'salePkr': '289520'},
          'cost': {'vendorId': 'V1', 'costPkr': 246400,
            'pricing': {'basis': 'total', 'rate': '246400',
              'currency': 'PKR', 'roe': '', 'roeReason': ''}},
          'costFx': null,
          'reason': 'Wrong month',
          'pricing': {'basis': 'perRoomNight', 'rate': '470',
            'currency': 'SAR', 'roe': '77', 'roeReason': ''},
          'roeReason': '',
        });
    // Nothing of it is changed: nothing of it is said.
    expect(editPostedBody('r1', agentId: '', fields: {'name': 'X'}),
        {'id': 'r1', 'fields': {'name': 'X'}, 'roeReason': ''});
  });

  group('a row', () {
    Map<String, dynamic> row([Map<String, dynamic> more = const {}]) => {
          'id': 'r1', 'line': 2, 'state': 'imported',
          'fields': {'name': 'Traveller One', 'checkIn': '2027-01-10',
            'checkOut': '2027-01-14', 'rooms': 2, 'guests': 4,
            'salePkr': 289520},
          'pricedAt': {'currency': 'SAR', 'amount': 3760, 'rate': 77},
          'cost': {'vendorId': 'V1', 'vendorName': 'Test Vendor One',
            'costPkr': 246400,
            'fx': {'currency': 'SAR', 'amount': 3200, 'rate': 77}},
          ...more,
        };
    test('of today\'s server has its rupees and no sum', () {
      final r = PostingRow.fromJson(row());
      expect((r.salePkr, r.pricing, r.costPkr, r.costPricing),
          (289520, null, 246400, null));
      expect(r.pricedAt?.amount, '3760');
    });
    test('of the new server has its price and its cost with their sums', () {
      const pricing = {'basis': 'perRoomNight', 'rate': 470,
        'currency': 'SAR', 'roe': 77, 'amountPkr': 289520};
      final r = PostingRow.fromJson(row({
        'pricing': pricing,
        'cost': {'vendorId': 'V1', 'costPkr': 246400,
          'pricing': {...pricing, 'rate': 400}},
      }));
      expect(r.pricing!.typed.same(_nightly), isTrue);
      expect(r.costPricing!.rate, 400);
      // A save shows until the list is read again: what it did not touch
      // stays, and a sum never stands beside facts it was not made for.
      expect(r.saved(agentId: 'AG2').pricing, same(r.pricing));
      expect(r.saved(fields: {'rooms': 3}).pricing, isNull);
      expect(r.saved(fields: {'city': 'Makkah'}, pricing: (sum: r.pricing))
          .pricing, same(r.pricing));
      expect(r.saved(cost: (vendorId: '', vendor: '', pkr: 0, fx: null))
          .costPricing, isNull);
    });
  });

  test('a server that does not take the new parts gets today\'s, whole',
      () async {
    expect(const HttpServicePostingApi(), isA<PricedPostingApi>());
    final ServicePostingApi server = _Today();
    await server.updatePriced('r1', {'salePkr': '289520'},
        pricedAt: (fx: _fx), pricing: (price: _nightly), roeReason: 'x');
    await server.postPriced(['r1'],
        const PostingWorkings(rates: {'r1': _nightly}),
        agentId: 'AG1', rates: {'r1': 289520}, rateFx: {'r1': _fx});
    await server.editPostedPriced('r1', agentId: '', fields: {},
        cost: (vendorId: 'V1', costPkr: 5), costPrice: _cost, price: _nightly);
    expect((server as _Today).calls, [
      'update r1 {salePkr: 289520} (amount: 3760, currency: SAR, rate: 77)',
      'post [r1] AG1 {r1: 289520} {} '
          '{r1: (amount: 3760, currency: SAR, rate: 77)} {}',
      'edit r1 {} (costPkr: 5, vendorId: V1) null',
    ]);
  });
}
