/// A made-up member, signed in, and a made-up server that answers for
/// ours: what the console sends it is kept in [FakeServer.sent], so a
/// test can read a record's history or an approval back.
///
/// The platform packages come with firebase_core and firebase_auth; they
/// are used here only to sign the member in.
// ignore_for_file: depend_on_referenced_packages
library;

import 'dart:convert';

import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Auth extends FirebaseAuthPlatform {
  _Auth() : super();
  _User? _u;
  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;
  @override
  FirebaseAuthPlatform setInitialValues(
          {InternalUserDetails? currentUser, String? languageCode}) =>
      this;
  @override
  UserPlatform? get currentUser => _u ??= _User(this);
}

class _Mf extends MultiFactorPlatform {
  _Mf(super.auth);
}

class _User extends UserPlatform {
  _User(FirebaseAuthPlatform auth)
      : super(
            auth,
            _Mf(auth),
            InternalUserDetails(
                userInfo: InternalUserInfo(
                    uid: 'u-acc',
                    email: 'accounts@example.test',
                    isAnonymous: false,
                    isEmailVerified: true),
                providerData: []));
  @override
  Future<String?> getIdToken(bool forceRefresh) async => 'tok';
}

/// Signs the made-up member in. Call once, in `setUpAll`.
Future<void> installSignedIn() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();
  if (Firebase.apps.isEmpty) await Firebase.initializeApp();
  FirebaseAuthPlatform.instance = _Auth();
}

/// The server, as far as these tests need it. [answers] maps the end of
/// a path to the JSON it answers with; anything else gets `{}`.
class FakeServer {
  FakeServer([this.answers = const {}]);
  final Map<String, Map<String, dynamic>> answers;

  /// Every request, as (path, body), in the order it came.
  final sent = <(String, Map<String, dynamic>)>[];

  /// Called with the path of a request before it is answered: how a test
  /// lets somebody else change the books in that very moment.
  void Function(String path)? onSent;

  /// The history lines written, newest last.
  List<Map<String, dynamic>> get history => [
        for (final (path, body) in sent)
          if (path.endsWith('/admin/record-history')) body,
      ];

  http.Client _client() => MockClient((r) async {
        final body = r.body.isEmpty ? const {} : json.decode(r.body) as Map;
        sent.add((r.url.path, Map<String, dynamic>.from(body)));
        onSent?.call(r.url.path);
        for (final e in answers.entries) {
          if (r.url.path.endsWith(e.key)) {
            return http.Response(json.encode(e.value), 200);
          }
        }
        return http.Response('{}', 200);
      });

  /// Runs [body] with this server in place of ours.
  Future<T> run<T>(Future<T> Function() body) =>
      http.runWithClient(body, _client);
}
