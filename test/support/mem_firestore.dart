/// An in-memory Firestore behind the real cloud_firestore API, so
/// AdminRepo's own code runs unchanged in a test: queries by equality
/// and range, limits, batches and transactions.
///
/// Reads and writes can be made to fail ([MemStore.readFails],
/// [MemStore.writeFails]), which is how a save that stops half-way is
/// told apart from one that finished. Nothing leaves the test process.
// ignore_for_file: depend_on_referenced_packages, implementation_imports
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide TransactionHandler;
import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';

/// What is in the database: a document's path, and its fields.
class MemStore {
  final docs = <String, Map<String, dynamic>>{};
  var _n = 0;

  /// Every document written since the test last cleared this, in order.
  final writes = <String>[];

  /// Answers true for a path whose read must fail: a collection for a
  /// query, a document for a single read.
  bool Function(String path)? readFails;

  /// Answers true for a document whose write must fail.
  bool Function(String path)? writeFails;

  /// Called before a read is answered, with what is read: how a test lets
  /// somebody else change the database between two steps of a save.
  void Function(String path)? onRead;

  /// Answers true for a path this login may neither read nor write: the
  /// database refuses it, as the rules do.
  bool Function(String path)? denied;

  /// Called after a commit landed, with what it wrote. True: the answer is
  /// lost on its way back. The library then runs a transaction again, as
  /// the web SDK does for an error that is not permanent; anything else
  /// throws.
  bool Function(List<String> paths, bool transaction)? answerLost;

  /// What the database's rules answer for one document of a commit: as it
  /// [was] (null: it is not there yet) and as it is to be [next] (null: it is
  /// deleted). Every other document is as it stands before the commit, as the
  /// rules' own `get()` reads it. False refuses all of the commit.
  bool Function(String path, Map<String, dynamic>? was,
      Map<String, dynamic>? next)? rules;

  void clear() {
    docs.clear();
    writes.clear();
    readFails = null;
    writeFails = null;
    onRead = null;
    denied = null;
    answerLost = null;
    rules = null;
    _inTransaction = false;
    _next.clear();
  }

  /// Transactions run one after another, as the database makes them behave:
  /// each reads what the one before it wrote. Everyone waits on a completer
  /// of his own: a future made under the clock of one widget test never
  /// answers under another.
  var _inTransaction = false;
  final _next = <Completer<void>>[];

  Future<void> _takeTurn() async {
    while (_inTransaction) {
      final turn = Completer<void>();
      _next.add(turn);
      await turn.future;
    }
    _inTransaction = true;
  }

  void _endTurn() {
    _inTransaction = false;
    if (_next.isNotEmpty) _next.removeAt(0).complete();
  }

  String autoId() => 'auto${(++_n).toString().padLeft(4, '0')}';

  final _watchers = <void Function()>{};

  /// What [read] answers now, and again after every commit: the console's
  /// lists follow the database like this.
  Stream<T> live<T>(T Function() read) {
    late final StreamController<T> out;
    void push() => out.add(read());
    out = StreamController<T>(
        onListen: () {
          push();
          _watchers.add(push);
        },
        onCancel: () => _watchers.remove(push));
    return out.stream;
  }

  /// The documents of one collection, not of the collections under it.
  List<MapEntry<String, Map<String, dynamic>>> col(String path) => [
        for (final e in docs.entries)
          if (e.key.startsWith('$path/') &&
              !e.key.substring(path.length + 1).contains('/'))
            e,
      ];

  void _refuse(String path) {
    if (denied?.call(path) ?? false) {
      throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
          message: 'Missing or insufficient permissions.');
    }
  }

  void _read(String path) {
    onRead?.call(path);
    _refuse(path);
    if (readFails?.call(path) ?? false) {
      throw FirebaseException(
          plugin: 'fake', code: 'unavailable', message: 'no answer for $path');
    }
  }

  void _write(String path) {
    _refuse(path);
    if (writeFails?.call(path) ?? false) {
      throw FirebaseException(
          plugin: 'fake', code: 'unavailable', message: 'no answer for $path');
    }
    writes.add(path);
  }
}

class _AnswerLost implements Exception {}

Object? _plain(Object? v) {
  if (v is FieldValuePlatform) return '<fieldvalue>';
  if (v is Map) return {for (final e in v.entries) '${e.key}': _plain(e.value)};
  if (v is List) return [for (final x in v) _plain(x)];
  return v;
}

Map<String, dynamic> _deepMerge(
    Map<String, dynamic> a, Map<String, dynamic> b) {
  final out = Map<String, dynamic>.from(a);
  b.forEach((k, v) {
    if (v is Map && out[k] is Map) {
      out[k] = _deepMerge(Map<String, dynamic>.from(out[k] as Map),
          Map<String, dynamic>.from(v));
    } else {
      out[k] = v;
    }
  });
  return out;
}

class _Fs extends FirebaseFirestorePlatform {
  _Fs(this.store) : super();
  final MemStore store;

  @override
  FirebaseFirestorePlatform delegateFor(
          {required FirebaseApp app, required String databaseId}) =>
      this;
  @override
  CollectionReferencePlatform collection(String p) => _Col(this, p);
  @override
  DocumentReferencePlatform doc(String p) => _Doc(this, p);
  @override
  WriteBatchPlatform batch() => _Batch(this);

  /// One whose documents somebody writes meanwhile, without a transaction, is
  /// run again.
  @override
  Future<T?> runTransaction<T>(TransactionHandler<T> transactionHandler,
      {Duration timeout = const Duration(seconds: 30),
      int maxAttempts = 5}) async {
    await store._takeTurn();
    try {
      for (var attempt = 1;; attempt++) {
        final tx = _Txn(this);
        final T? out;
        try {
          out = await transactionHandler(tx);
        } catch (_) {
          // As on the web, where the console runs: whatever the body throws
          // comes back as an anonymous JavaScript error, its type and its
          // words gone.
          throw Exception('Dart exception thrown from converted Future. Use '
              "the properties 'error' to fetch the boxed error and 'stack' "
              'to recover the stack trace.');
        }
        if (tx.overtaken) {
          if (attempt < maxAttempts) continue;
          throw FirebaseException(plugin: 'fake', code: 'aborted');
        }
        try {
          await tx.batch.commit(true);
        } on _AnswerLost {
          if (attempt < maxAttempts) continue;
          throw FirebaseException(plugin: 'fake', code: 'unavailable');
        }
        return out;
      }
    } finally {
      store._endTurn();
    }
  }
}

class _Txn extends TransactionPlatform {
  _Txn(this.fs) : batch = _Batch(fs);
  final _Fs fs;
  final _Batch batch;

  /// What was read, as it was stored then: every write stores a new map.
  final _read = <String, Object?>{};
  bool get overtaken =>
      _read.entries.any((e) => !identical(fs.store.docs[e.key], e.value));

  @override
  Future<DocumentSnapshotPlatform> get(String documentPath) async {
    fs.store._read(documentPath);
    _read.putIfAbsent(documentPath, () => fs.store.docs[documentPath]);
    return _snap(fs, documentPath);
  }

  @override
  TransactionPlatform delete(String documentPath) {
    batch.delete(documentPath);
    return this;
  }

  @override
  TransactionPlatform update(
      String documentPath, Map<FieldPath, dynamic> data) {
    batch.update(documentPath, data);
    return this;
  }

  @override
  TransactionPlatform set(String documentPath, Map<String, dynamic> data,
      [SetOptions? options]) {
    batch.set(documentPath, data, options);
    return this;
  }
}

DocumentSnapshotPlatform _snap(_Fs fs, String path) {
  final d = fs.store.docs[path];
  return DocumentSnapshotPlatform(
      fs,
      path,
      d == null ? null : Map<String, dynamic>.from(d),
      InternalSnapshotMetadata(hasPendingWrites: false, isFromCache: false));
}

class _Doc extends DocumentReferencePlatform {
  _Doc(this.fs, String path) : super(fs, path);
  final _Fs fs;
  @override
  Future<DocumentSnapshotPlatform> get(
      [GetOptions options = const GetOptions()]) async {
    fs.store._read(path);
    return _snap(fs, path);
  }

  @override
  Stream<DocumentSnapshotPlatform> snapshots(
          {bool includeMetadataChanges = false,
          required ListenSource listenSource}) =>
      Stream.value(_snap(fs, path));
  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    final b = _Batch(fs)..set(path, data, options);
    await b.commit();
  }

  @override
  Future<void> update(Map<FieldPath, dynamic> data) async {
    final b = _Batch(fs)..update(path, data);
    await b.commit();
  }

  @override
  Future<void> delete() async {
    final b = _Batch(fs)..delete(path);
    await b.commit();
  }
}

class _Query extends QueryPlatform {
  _Query(this.fs, this.path, [Map<String, dynamic>? params])
      : super(fs, params);
  final _Fs fs;
  final String path;

  _Query _with(String k, Object? v) =>
      _Query(fs, path, {...parameters, k: v});
  @override
  QueryPlatform where(List<List<dynamic>> conditions) =>
      _with('where', conditions);
  @override
  QueryPlatform limit(int limit) => _with('limit', limit);
  @override
  QueryPlatform orderBy(Iterable<List<dynamic>> orders) =>
      _with('orderBy', orders.toList());

  static Object? _field(Map<String, dynamic> m, Object f) {
    final parts = f is FieldPath ? f.components : '$f'.split('.');
    Object? cur = m;
    for (final p in parts) {
      if (cur is! Map) return null;
      cur = cur[p];
    }
    return cur;
  }

  static int? _cmp(Object? a, Object? b) {
    if (a is num && b is num) return a.compareTo(b);
    if (a is String && b is String) return a.compareTo(b);
    if (a is bool && b is bool) return a == b ? 0 : (a ? 1 : -1);
    return null;
  }

  bool _match(Map<String, dynamic> m) {
    for (final c in (parameters['where'] as List? ?? const [])) {
      final v = _field(m, c[0] as Object);
      final op = c[1] as String;
      final want = c[2];
      final r = _cmp(v, want);
      final ok = switch (op) {
        '==' => v == want,
        '!=' => v != want,
        '<' => r != null && r < 0,
        '<=' => r != null && r <= 0,
        '>' => r != null && r > 0,
        '>=' => r != null && r >= 0,
        'in' => (want as List).contains(v),
        'array-contains' => v is List && v.contains(want),
        _ => throw UnimplementedError(op),
      };
      if (!ok) return false;
    }
    return true;
  }

  @override
  Future<QuerySnapshotPlatform> get(
      [GetOptions options = const GetOptions()]) async {
    fs.store._read(path);
    var rows = [
      for (final e in fs.store.col(path))
        if (_match(e.value)) e,
    ];
    final orders = parameters['orderBy'] as List? ?? const [];
    if (orders.isNotEmpty) {
      rows.sort((a, b) {
        for (final o in orders) {
          final r = _cmp(_field(a.value, o[0] as Object),
                  _field(b.value, o[0] as Object)) ??
              0;
          if (r != 0) return (o[1] == true) ? -r : r;
        }
        return 0;
      });
    }
    final lim = parameters['limit'] as int?;
    if (lim != null && rows.length > lim) rows = rows.sublist(0, lim);
    return QuerySnapshotPlatform([for (final e in rows) _snap(fs, e.key)],
        const [], SnapshotMetadataPlatform(false, false));
  }

  @override
  Stream<QuerySnapshotPlatform> snapshots(
          {bool includeMetadataChanges = false,
          required ListenSource listenSource}) =>
      Stream.fromFuture(get());
}

class _Col extends _Query implements CollectionReferencePlatform {
  _Col(super.fs, super.path);
  @override
  String get id => path.split('/').last;
  @override
  DocumentReferencePlatform? get parent => null;
  @override
  DocumentReferencePlatform doc([String? p]) =>
      _Doc(fs, '$path/${p ?? fs.store.autoId()}');
}

class _Batch extends WriteBatchPlatform {
  _Batch(this.fs);
  final _Fs fs;
  final _ops = <(String, void Function())>[];
  @override
  void set(String documentPath, Map<String, dynamic> data,
      [SetOptions? options]) {
    _ops.add((
      documentPath,
      () {
        final plain = _plain(data) as Map<String, dynamic>;
        final old = fs.store.docs[documentPath];
        fs.store.docs[documentPath] = (options?.merge ?? false) && old != null
            ? _deepMerge(old, plain)
            : plain;
      }
    ));
  }

  @override
  void update(String documentPath, Map<FieldPath, dynamic> data) {
    _ops.add((
      documentPath,
      () {
        final m = Map<String, dynamic>.from(fs.store.docs[documentPath]!);
        data.forEach((fp, v) {
          final parts = fp.components;
          Map<String, dynamic> cur = m;
          for (var i = 0; i < parts.length - 1; i++) {
            cur =
                (cur[parts[i]] ??= <String, dynamic>{}) as Map<String, dynamic>;
          }
          cur[parts.last] = _plain(v);
        });
        fs.store.docs[documentPath] = m;
      }
    ));
    _mustExist.add(documentPath);
  }

  /// An update of a document that is not there fails the whole batch.
  final _mustExist = <String>[];

  @override
  void delete(String documentPath) =>
      _ops.add((documentPath, () => fs.store.docs.remove(documentPath)));

  /// All of it or none of it, as the database commits a batch.
  /// [transaction]: this is the commit of a transaction.
  @override
  Future<void> commit([bool transaction = false]) async {
    for (final p in _mustExist) {
      if (!fs.store.docs.containsKey(p)) {
        throw FirebaseException(plugin: 'fake', code: 'not-found', message: p);
      }
    }
    _holdAgainstRules();
    for (final (path, _) in _ops) {
      fs.store._write(path);
    }
    for (final (_, apply) in _ops) {
      apply();
    }
    for (final tell in [...fs.store._watchers]) {
      tell();
    }
    final wrote = [for (final (p, _) in _ops) p];
    if (fs.store.answerLost?.call(wrote, transaction) ?? false) {
      if (transaction) throw _AnswerLost();
      throw FirebaseException(plugin: 'fake', code: 'unavailable');
    }
  }

  /// Tries the commit, puts everything back as it was, and asks
  /// [MemStore.rules] for each document of it.
  void _holdAgainstRules() {
    final rules = fs.store.rules;
    if (rules == null) return;
    final docs = fs.store.docs;
    final was = {for (final (p, _) in _ops) p: docs[p]};
    was.forEach((p, m) {
      if (m != null) docs[p] = _plain(m) as Map<String, dynamic>;
    });
    for (final (_, apply) in _ops) {
      apply();
    }
    final next = {for (final p in was.keys) p: docs[p]};
    was.forEach((p, m) => m == null ? docs.remove(p) : docs[p] = m);
    for (final p in was.keys) {
      if (rules(p, was[p], next[p])) continue;
      throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
          message: 'Missing or insufficient permissions.');
    }
  }
}

/// Puts a new, empty store behind `FirebaseFirestore.instance`.
Future<MemStore> installMemFirestore() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();
  if (Firebase.apps.isEmpty) await Firebase.initializeApp();
  final store = MemStore();
  FirebaseFirestorePlatform.instance = _Fs(store);
  // The cached instance is made on this store, not on a later one.
  FirebaseFirestore.instance;
  return store;
}
