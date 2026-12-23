// The wire between the console's own windows and the server's own routes.
//
// What the two said to each other on one made-up day is written down in
// tool/rules/fixtures/posting-wire.json, and held against both of them:
// posting_wire_test.dart drives the real screens with the real api classes,
// hears the server's answers from the file, and fails when the console says
// anything else than what stands there; tool/rules/postingwire.test.mjs puts
// what the console said to the server's real routes, and fails when the
// server answers anything else.
//
// Written down anew, when one side changes on purpose:
//   NODE_PATH=$PWD/server/node_modules \
//     node tool/rules/postingwire.test.mjs --record 8123
//   flutter test --dart-define=POSTING_WIRE=8123 test/posting_wire_test.dart
//
// The two platform packages come with firebase_core and firebase_auth; they
// only sign a made-up login in. Every name is made up.
// ignore_for_file: depend_on_referenced_packages
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

typedef Json = Map<String, dynamic>;

/// The logins of the wire.
const kWireAccounts = 'accounts@example.test';
const kWireHotelDesk = 'hotel.desk@example.test';
const kWireCeo = 'ceo@example.test';

const kWireFile = 'tool/rules/fixtures/posting-wire.json';

/// One act of the conversation: everything the console asks from the first
/// screen to the last, in its order.
class PostingWire {
  PostingWire(this.act, {this.also = ''}) {
    _open = this;
    if (recording) {
      _door('world', {'name': act});
      return;
    }
    _steps = stepsOf(act);
  }

  /// The steps of [act] as they stand in the file.
  static List<Json> stepsOf(String act) {
    final file = jsonDecode(File(kWireFile).readAsStringSync()) as Json;
    final steps = (file['acts'] as Json)[act] as List;
    // What was said before to the letter stands there once.
    Object? open(Object? v) => switch (v) {
          {'sameAs': final String path} => open(path.split('/').fold<Object?>(
              steps, (x, k) => x is List ? x[int.parse(k)] : (x! as Map)[k])),
          final Map<String, dynamic> m => {
              for (final e in m.entries) e.key: open(e.value),
            },
          final List<dynamic> l => [for (final x in l) open(x)],
          _ => v,
        };
    return [for (final s in steps) open(s)! as Json];
  }

  /// The port of the server that writes it all down; '' reads the file.
  static const _port = String.fromEnvironment('POSTING_WIRE');
  static bool get recording => _port.isNotEmpty;
  static PostingWire? _open;

  final String act;

  /// One more address that is part of this act.
  final String also;
  List<Json> _steps = const [];
  int _at = 0;

  /// Who is signed in.
  String who = kWireAccounts;

  /// What went wrong first: the console asked for something else than what
  /// stands in the file. A window shows its own words for that, so the test
  /// asks here.
  String wrong = '';

  /// What was asked, in its order: "/admin/posting/post", with its body.
  final asked = <({String path, Json body, int status, Json answer})>[];

  /// The body of the last request to [path].
  Json sent(String path) =>
      asked.lastWhere((a) => a.path.split('?').first == path).body;

  /// The last answer of [path], whatever was asked of it.
  Json answered(String path) =>
      asked.lastWhere((a) => a.path.split('?').first == path).answer;

  /// Signs a made-up login in; once for a whole file of tests.
  static Future<void> signIn() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    FirebaseAuthPlatform.instance = _Auth();
  }

  /// Runs [body] with every request of the console going over this wire.
  Future<void> run(Future<void> Function() body) async {
    await http.runWithClient(body, () => MockClient(_answer));
    expect(wrong, '', reason: 'the console and the file must say the same');
    if (recording) {
      _door('done', const {});
    } else {
      expect(_at, _steps.length,
          reason: 'the file goes on: ${_words(_at < _steps.length ? _steps[_at] : const {})}');
    }
  }

  /// Something that happens beside the console: [data] stands at [path] of
  /// the database from now on.
  void put(String path, Json data) => _aside({'put': path, 'data': data});

  /// What stands at [path] of the database, as the console's own listeners
  /// read it.
  Json read(String path) => _aside({'read': path})['doc'] as Json;

  Json _aside(Json step) {
    if (recording) {
      final put = step.containsKey('put');
      return _door(put ? 'put' : 'read',
          {'path': step[put ? 'put' : 'read'], 'data': ?step['data']});
    }
    final next = _next();
    for (final k in step.keys) {
      expect(next[k], step[k], reason: 'step ${_at - 1} of the file');
    }
    return next;
  }

  Json _next() => _at < _steps.length ? _steps[_at++] : const {};

  static String _words(Json step) => jsonEncode({
        for (final e in step.entries)
          if (e.key != 'answer' && e.key != 'doc') e.key: e.value,
      });

  Future<http.Response> _answer(http.Request r) async {
    final path = r.url.path + (r.url.hasQuery ? '?${r.url.query}' : '');
    final Json body = r.body.isEmpty ? const {} : jsonDecode(r.body) as Json;
    // The invoice editor asks for more than these; it is no part of this.
    if (!RegExp('^/admin/(posting|visa-travel|fx)(/|\$)')
            .hasMatch(r.url.path) &&
        r.url.path != also) {
      return r.url.path == '/admin/books'
          ? http.Response('{}', 200)
          : http.Response('{"error":"not on this wire"}', 404);
    }
    final Json step;
    if (recording) {
      step = _curl(path, r.method == 'POST' ? body : null, who);
    } else {
      step = _next();
      final said = {
        'as': who,
        r.method == 'POST' ? 'post' : 'get': path,
        if (r.method == 'POST') 'body': body,
      };
      final stands = jsonDecode(_words(step)) as Json..remove('status');
      if (wrong.isEmpty && !_same(said, stands)) {
        wrong = 'step ${_at - 1}:\n the console says ${jsonEncode(said)}\n'
            ' the file says    ${jsonEncode(stands)}';
      }
      if (wrong.isNotEmpty) {
        return http.Response('{"error":"not what the file says"}', 500);
      }
    }
    final answer = step['answer'] as Json;
    asked.add((
      path: path,
      body: body,
      status: step['status'] as int,
      answer: answer,
    ));
    return http.Response(jsonEncode(answer), step['status'] as int,
        headers: const {'content-type': 'application/json; charset=utf-8'});
  }

  /// The two say the same, in whatever order their keys come.
  static bool _same(Object? a, Object? b) {
    if (a is Map && b is Map) {
      return a.length == b.length &&
          a.keys.every((k) => b.containsKey(k) && _same(a[k], b[k]));
    }
    if (a is List && b is List) {
      return a.length == b.length &&
          [for (final (i, x) in a.indexed) _same(x, b[i])].every((x) => x);
    }
    return a == b;
  }

  // ── The server that writes it down ───────────────────────────────────

  /// Through curl and at once: the clock of a widget test stands still
  /// while it waits.
  static Json _curl(String path, Object? body, String who) {
    final file = testWireFile()..writeAsStringSync(jsonEncode(body));
    final r = Process.runSync('curl', [
      '-s', '--noproxy', '*', '-w', r'\n%{http_code}',
      '-H', 'Authorization: Bearer $who',
      if (body != null) ...[
        '-H', 'Content-Type: application/json', '--data-binary',
        '@${file.path}', //
      ],
      'http://127.0.0.1:$_port$path',
    ], stdoutEncoding: utf8);
    final out = '${r.stdout}'.trimRight();
    final cut = out.lastIndexOf('\n');
    if (cut < 0) throw StateError('no server on port $_port: $out');
    return {
      'status': int.parse(out.substring(cut + 1)),
      'answer': jsonDecode(out.substring(0, cut)),
    };
  }

  static File testWireFile() => File('build/test-output/posting-wire.json')
    ..parent.createSync(recursive: true);

  static Json _door(String name, Json body) {
    final r = _curl('/_wire/$name', body, '');
    if (r['status'] != 200) throw StateError('$name: ${r['answer']}');
    return r['answer'] as Json;
  }
}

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

/// Whoever the wire says is signed in: the login is the token.
class _User extends UserPlatform {
  _User(FirebaseAuthPlatform auth)
      : super(
            auth,
            _Mf(auth),
            InternalUserDetails(
                userInfo: InternalUserInfo(
                    uid: 'u-wire',
                    email: kWireAccounts,
                    isAnonymous: false,
                    isEmailVerified: true),
                providerData: []));
  @override
  Future<String?> getIdToken(bool forceRefresh) async =>
      PostingWire._open!.who;
}
