// The Vendor Master behind a vendor box: what each made-up vendor is marked
// for. The boxes of the Posting Center ask it themselves, over the network.
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fake_posting_server.dart';

/// [body] with a server whose Vendor Master says of each vendor what
/// [marked] does; null when it does not answer. [asked] is told of every
/// question. A vendor who is added becomes "Test Vendor Nine". Somebody has
/// to be signed in (`signInMadeUp`).
Future<void> withVendorMaster(
        Map<String, List<String>>? marked, Future<void> Function() body,
        {void Function()? asked}) =>
    http.runWithClient(body, () => MockClient((r) async {
          http.Response say(Object body) =>
              http.Response(jsonEncode(body), 200);
          if (r.url.path.endsWith('/admin/vendor-names')) {
            asked?.call();
            if (marked != null) {
              return say({
                'vendors': [
                  for (final v in kTestVendors.entries)
                    {'id': v.key, 'name': v.value, 'services': marked[v.key]},
                ],
              });
            }
          }
          if (r.url.path.endsWith('/admin/posting/party')) {
            return say({'ok': true, 'id': 'V9', 'name': 'Test Vendor Nine'});
          }
          return http.Response('{"error":"not now"}', 503);
        }));
