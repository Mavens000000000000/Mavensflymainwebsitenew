// ignore_for_file: depend_on_referenced_packages
/// An in-memory Firestore behind the real cloud_firestore API, so a
/// widget test runs the REAL cost writer (`FirestoreInvoiceCostWriter`:
/// the account seeding, then a transaction that reads the bill's
/// document, sets it and logs an activity entry) and reads back the
/// rows it wrote. Documents by path; queries by equality and range,
/// order and limit; batches and transactions. Nothing leaves the test
/// process.
///
/// Trimmed from the read-only audit's harness of 22 Dec (audit 23,
/// zz_mem.dart). A connection that fails is told by [MemStore.wire], for
/// transactions only.
///
/// A test may refuse writes as the rules do ([MemStore.refuse]), let
/// somebody else save in the middle of a transaction
/// ([MemStore.meanwhile]) and lose the words of an error thrown inside one,
/// as the web does ([MemStore.asOnTheWeb]).
///
///     late MemStore store;
///     setUpAll(() async => store = await installMemFirestore());
///     setUp(store.clear);
///     ...
///     store.wire.addAll(noAnswer);
///     ...
///     store.col('finTxns')   // the vendor bills a window posted
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide TransactionHandler;
import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';

/// What becomes of one try of a transaction.
enum Wire {
  /// It reaches the database and the answer comes back.
  clear,

  /// It never reaches the database.
  cut,

  /// It reaches the database and the answer is lost.
  deaf,

  /// Nobody waits for it any longer (the console gives up after 30
  /// seconds, the Firestore client goes on): it is kept in
  /// [MemStore.underWay] until the test lets it arrive.
  slow,
}

/// The line is down: five tries, and an error.
const lineDown = [Wire.cut, Wire.cut, Wire.cut, Wire.cut, Wire.cut];

/// The entry is written, then the line is down: an error all the same.
const noAnswer = [Wire.deaf, Wire.cut, Wire.cut, Wire.cut, Wire.cut];

/// The answer is lost once and the Firestore client asks again by itself.
const askedAgain = [Wire.deaf];

/// What is in the database: a document's path, and its fields.
class MemStore {
  final docs = <String, Map<String, dynamic>>{};
  var _n = 0;

  /// Fires after every commit, for live lists.
  final changes = StreamController<void>.broadcast();

  /// What becomes of the next tries, in order; with nothing left the line
  /// is clear.
  final wire = <Wire>[];

  /// While it is set, transactions wait for it.
  Completer<void>? gate;

  /// The transactions that nobody waits for, not yet run.
  final underWay = <Future<void> Function()>[];

  /// A document the database will not take at all, and with it all that
  /// was to be written in the same go. For the rules themselves, with the
  /// document before and after, see [refuse].
  bool Function(String path, Map<String, dynamic> data)? blocks;

  /// Why a write of [path] is refused, as a Firestore error code, or null.
  /// [was] and [now] are the document before and after the commit, [stored]
  /// reads any document as it stood before it. One refused write undoes the
  /// whole commit.
  String? Function(String path, Map<String, dynamic>? was,
      Map<String, dynamic>? now, Map<String, dynamic>? Function(String) stored)?
      refuse;

  /// Runs once, between the reads of the next transaction and its commit:
  /// another person's save. A transaction that read what this changed runs
  /// again from the start, as the database does it.
  Future<void> Function()? meanwhile;

  /// Why a plain read of the document at [path] is refused, as a Firestore
  /// error code, or null. The rules refuse some reads to some accounts (an
  /// invoice to an accounts member whose permission map lacks
  /// invoices.view) while they judge that account's writes by the very
  /// document. Queries and the reads inside a transaction are not asked.
  String? Function(String path)? refuseRead;

  /// Awaited before every plain read ([kind] 'doc' or 'query' of [path]),
  /// the reads inside a transaction not among them: a test's slow line
  /// waits here, a broken one throws here. The writes are not touched.
  Future<void> Function(String kind, String path)? onRead;

  /// An error thrown in the body of a transaction comes back on the web
  /// without its type and its words.
  bool asOnTheWeb = false;

  void clear() {
    docs.clear();
    wire.clear();
    gate = null;
    underWay.clear();
    blocks = null;
    refuse = null;
    meanwhile = null;
    refuseRead = null;
    onRead = null;
    asOnTheWeb = false;
  }

  String autoId() => 'auto${(++_n).toString().padLeft(4, '0')}';

  /// The documents of one collection, not of the collections under it.
  List<MapEntry<String, Map<String, dynamic>>> col(String path) => [
        for (final e in docs.entries)
          if (e.key.startsWith('$path/') &&
              !e.key.substring(path.length + 1).contains('/'))
            e,
      ];
}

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

  /// The body runs against the store as it is; its writes land together
  /// when it returns, as the database commits a transaction. A try without
  /// an answer is followed by another one, which runs the body again, as
  /// the TransactionRunner of the Firestore client does.
  @override
  Future<T?> runTransaction<T>(TransactionHandler<T> transactionHandler,
      {Duration timeout = const Duration(seconds: 30),
      int maxAttempts = 5}) async {
    Future<T?> once() async {
      for (var attempt = 1;; attempt++) {
        final tx = _Txn(this);
        final T? out;
        try {
          out = await transactionHandler(tx);
        } catch (e) {
          if (!store.asOnTheWeb) rethrow;
          throw Exception('Dart exception thrown from converted Future.');
        }
        final other = store.meanwhile;
        store.meanwhile = null;
        await other?.call();
        if (tx.read.entries
            .any((r) => !identical(store.docs[r.key], r.value))) {
          if (attempt < maxAttempts) continue;
          throw FirebaseException(plugin: 'fake', code: 'aborted');
        }
        await tx.batch.commit();
        return out;
      }
    }

    await store.gate?.future;
    for (var tries = 0; tries < maxAttempts; tries++) {
      switch (store.wire.isEmpty ? Wire.clear : store.wire.removeAt(0)) {
        case Wire.clear:
          return once();
        case Wire.deaf:
          await once();
        case Wire.slow:
          store.underWay.add(once);
          throw TimeoutException('runTransaction', timeout);
        case Wire.cut:
          break;
      }
    }
    throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
  }
}

class _Txn extends TransactionPlatform {
  _Txn(this.fs) : batch = _Batch(fs);
  final _Fs fs;
  final _Batch batch;

  /// The documents read, as they stood.
  final read = <String, Map<String, dynamic>?>{};
  @override
  Future<DocumentSnapshotPlatform> get(String documentPath) async {
    read[documentPath] = fs.store.docs[documentPath];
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
    await fs.store.onRead?.call('doc', path);
    final why = fs.store.refuseRead?.call(path);
    if (why != null) {
      throw FirebaseException(plugin: 'fake', code: why, message: path);
    }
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
    await fs.store.onRead?.call('query', path);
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
  final _sets = <(String, Map<String, dynamic>)>[];

  /// An update of a document that is not there fails the whole batch.
  final _mustExist = <String>[];

  @override
  void set(String documentPath, Map<String, dynamic> data,
      [SetOptions? options]) {
    _sets.add((documentPath, data));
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

  @override
  void delete(String documentPath) =>
      _ops.add((documentPath, () => fs.store.docs.remove(documentPath)));

  /// All of it or none of it, as the database commits a batch.
  @override
  Future<void> commit() async {
    for (final p in _mustExist) {
      if (!fs.store.docs.containsKey(p)) {
        throw FirebaseException(plugin: 'fake', code: 'not-found', message: p);
      }
    }
    for (final (path, data) in _sets) {
      if (fs.store.blocks?.call(path, data) ?? false) {
        throw FirebaseException(
            plugin: 'cloud_firestore', code: 'permission-denied');
      }
    }
    final was = Map.of(fs.store.docs);
    for (final (_, apply) in _ops) {
      apply();
    }
    for (final path in {for (final (p, _) in _ops) p}) {
      final why = fs.store.refuse
          ?.call(path, was[path], fs.store.docs[path], (p) => was[p]);
      if (why == null) continue;
      fs.store.docs
        ..clear()
        ..addAll(was);
      throw FirebaseException(plugin: 'fake', code: why, message: path);
    }
    fs.store.changes.add(null);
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
