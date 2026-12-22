/// Which vendors a posting of one service offers (owner, 22 Dec: a vendor
/// only in his own marked service everywhere costing is chosen): his own
/// first, everybody else behind "Show every vendor".
library;

import '../../../data/invoice_costs.dart' show vendorsForService;
import '../../../data/service_posting.dart' show PostingAgent;
import 'search_picker.dart' show PickOption;
import 'vendor_field.dart' show fetchVendorNames, vendorServiceOf;

const kEveryVendor = 'Show every vendor';

class ServiceVendors {
  ServiceVendors(this.service);

  /// The service of the Posting Center: 'visa', 'hotel'…
  final String service;

  /// What each vendor supplies, by his id. Empty until the Vendor Master has
  /// answered, and when it does not: then every vendor is offered, as before
  /// anybody was marked.
  var _supplies = const <String, List<String>>{};
  final _addedHere = <String>{};

  /// Asks the Vendor Master.
  Future<void> read() async {
    try {
      final all = await fetchVendorNames();
      _supplies = {for (final v in all) v.id: v.services};
    } catch (_) {}
  }

  /// A vendor added from here is one for this service, marked or not.
  void add(String id) => _addedHere.add(id);

  /// [vendors] for a box that holds [keep]: that one is always offered.
  ({List<PickOption> own, List<PickOption> others}) offer(
      List<PostingAgent> vendors, String keep) {
    final own = vendorsForService(vendors, vendorServiceOf(service),
        servicesOf: (v) => _supplies[v.id] ?? const [],
        keep: (v) => v.id == keep || _addedHere.contains(v.id));
    final ids = {for (final v in own) v.id};
    return (
      own: [
        for (final v in own)
          PickOption(v.id, v.name, subtitle: v.code, tag: 'Vendor'),
      ],
      others: [
        for (final v in vendors)
          if (!ids.contains(v.id))
            PickOption(v.id, v.name, subtitle: v.code, tag: 'Other service'),
      ],
    );
  }
}
