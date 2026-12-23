/// A small ledger behind the real cloud_firestore API, for the journal
/// window: collections read by equality, batches written whole. A test can
/// hold a batch "on its way" ([HeldLedger.hold]), which is how a window
/// closed during a post is tried, have it refused ([HeldLedger.refuse]),
/// or let it land and lose the answer ([HeldLedger.loseAnswer]). Nothing
/// leaves the test process.
// ignore_for_file: depend_on_referenced_packages
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide TransactionHandler;
import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';

class HeldLedger {
  final docs = <String, Map<String, dynamic>>{};
  final _onTheWay = <Map<String, Map<String, dynamic>>>[];
  Completer<void>? _gate;
  var _n = 0;

  /// Thrown by a batch instead of landing, as the rules do for a closed
  /// month or a missing right ([denied]).
  Object? refuse;

  /// Thrown by a batch that did land.
  Object? loseAnswer;

  /// Thrown by a look-up, as without a connection.
  Object? failLookUp;

  /// As in the browser, a look-up also shows this page's own writes that
  /// the server has not answered yet. Off when a test plays two people.
  bool ownWritesSeen = true;

  /// Batches that landed: a test can show that several rows went in ONE.
  int commits = 0;

  static final denied = FirebaseException(
      plugin: 'cloud_firestore', code: 'permission-denied');

  /// Fires after every write.
  final changes = StreamController<void>.broadcast();

  void hold() => _gate = Completer<void>();
  void release() {
    _gate?.complete();
    _gate = null;
  }

  void clear() {
    release();
    docs.clear();
    refuse = loseAnswer = failLookUp = null;
    ownWritesSeen = true;
    commits = 0;
  }

  List<MapEntry<String, Map<String, dynamic>>> col(String path) =>
      _in(docs, path);

  List<MapEntry<String, Map<String, dynamic>>> _look(String path) => _in({
        ...docs,
        if (ownWritesSeen)
          for (final sets in _onTheWay) ...sets,
      }, path);

  List<MapEntry<String, Map<String, dynamic>>> _in(
          Map<String, Map<String, dynamic>> all, String path) =>
      [
        for (final e in all.entries)
          if (e.key.startsWith('$path/') &&
              !e.key.substring(path.length + 1).contains('/'))
            e,
      ];
}

class _Fs extends FirebaseFirestorePlatform {
  _Fs(this.led) : super();
  final HeldLedger led;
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

  /// One transaction, as Release 3's writer makes it: every read sees the
  /// ledger as it stands (a failing look-up fails here too), every write
  /// lands as ONE batch, counted once in [HeldLedger.commits], refused as
  /// a whole by [HeldLedger.refuse]. Nobody else writes meanwhile in a
  /// test, so one attempt is the transaction.
  @override
  Future<T?> runTransaction<T>(TransactionHandler<T> transactionHandler,
      {Duration timeout = const Duration(seconds: 30),
      int maxAttempts = 5}) async {
    final tx = _Txn(this);
    final out = await transactionHandler(tx);
    await tx.batch.commit();
    return out;
  }
}

class _Txn extends TransactionPlatform {
  _Txn(this.fs) : batch = _Batch(fs);
  final _Fs fs;
  final _Batch batch;

  @override
  Future<DocumentSnapshotPlatform> get(String documentPath) async {
    final led = fs.led;
    if (led.failLookUp != null) throw led.failLookUp!;
    final data = led.docs[documentPath];
    return DocumentSnapshotPlatform(
        fs,
        documentPath,
        data == null ? null : Map.of(data),
        InternalSnapshotMetadata(hasPendingWrites: false, isFromCache: false));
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

class _Doc extends DocumentReferencePlatform {
  _Doc(_Fs super.fs, super.path);
  _Fs get _fs => firestore as _Fs;

  /// One document as it stands: an entry is looked at once more before it
  /// is voided.
  @override
  Future<DocumentSnapshotPlatform> get(
      [GetOptions options = const GetOptions()]) async {
    final led = _fs.led;
    if (led.failLookUp != null) throw led.failLookUp!;
    final data = led.docs[path];
    return DocumentSnapshotPlatform(
        _fs,
        path,
        data == null ? null : Map.of(data),
        InternalSnapshotMetadata(hasPendingWrites: false, isFromCache: false));
  }

  /// A single write, as the repository's saveDoc makes one (merge) or a
  /// screen sets a document whole.
  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    final led = _fs.led;
    led.docs[path] = options?.merge == true
        ? {...?led.docs[path], ...data}
        : Map.of(data);
    led.changes.add(null);
  }

  @override
  Future<void> update(Map<FieldPath, dynamic> data) async {
    final led = _fs.led;
    led.docs[path] = {
      ...?led.docs[path],
      for (final e in data.entries) e.key.components.join('.'): e.value,
    };
    led.changes.add(null);
  }
}

class _Query extends QueryPlatform {
  _Query(this.fs, this.path, [Map<String, dynamic>? params])
      : super(fs, params);
  final _Fs fs;
  final String path;
  @override
  QueryPlatform where(List<List<dynamic>> conditions) =>
      _Query(fs, path, {...parameters, 'where': conditions});
  @override
  QueryPlatform limit(int limit) =>
      _Query(fs, path, {...parameters, 'limit': limit});
  @override
  Future<QuerySnapshotPlatform> get(
      [GetOptions options = const GetOptions()]) async {
    if (fs.led.failLookUp != null) throw fs.led.failLookUp!;
    final wants = parameters['where'] as List? ?? const [];
    bool hit(Map<String, dynamic> m) => wants.every((c) {
          final f = c[0];
          return m[f is FieldPath ? f.components.join('.') : '$f'] == c[2];
        });
    return QuerySnapshotPlatform([
      for (final e in fs.led._look(path))
        if (hit(e.value))
          DocumentSnapshotPlatform(fs, e.key, Map.of(e.value),
              InternalSnapshotMetadata(
                  hasPendingWrites: false, isFromCache: false)),
    ], const [], SnapshotMetadataPlatform(false, false));
  }
}

class _Col extends _Query implements CollectionReferencePlatform {
  _Col(super.fs, super.path);
  @override
  String get id => path.split('/').last;
  @override
  DocumentReferencePlatform? get parent => null;
  @override
  DocumentReferencePlatform doc([String? p]) =>
      _Doc(fs, '$path/${p ?? 'auto${++fs.led._n}'}');
}

class _Batch extends WriteBatchPlatform {
  _Batch(this.fs);
  final _Fs fs;
  final _sets = <String, Map<String, dynamic>>{};

  /// Fields laid over a document that is there already (a merged set, or
  /// an update): how a whole entry is voided in one batch.
  final _merges = <String, Map<String, dynamic>>{};
  final _deletes = <String>{};
  @override
  void set(String documentPath, Map<String, dynamic> data,
      [SetOptions? options]) {
    if (options?.merge == true) {
      _merges[documentPath] = {...?_merges[documentPath], ...data};
    } else {
      _sets[documentPath] = data;
    }
  }

  @override
  void update(String documentPath, Map<FieldPath, dynamic> data) =>
      _merges[documentPath] = {
        ...?_merges[documentPath],
        for (final e in data.entries) e.key.components.join('.'): e.value,
      };
  @override
  void delete(String documentPath) => _deletes.add(documentPath);
  @override
  Future<void> commit() async {
    final led = fs.led;
    led._onTheWay.add(_sets);
    await led._gate?.future;
    led._onTheWay.remove(_sets);
    if (led.refuse != null) throw led.refuse!;
    led.docs.addAll(_sets);
    for (final e in _merges.entries) {
      led.docs[e.key] = {...?led.docs[e.key], ...e.value};
    }
    for (final path in _deletes) {
      led.docs.remove(path);
    }
    led.commits++;
    led.changes.add(null);
    if (led.loseAnswer != null) throw led.loseAnswer!;
  }
}

/// Puts an empty ledger behind `FirebaseFirestore.instance`.
Future<HeldLedger> installHeldLedger() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();
  if (Firebase.apps.isEmpty) await Firebase.initializeApp();
  final led = HeldLedger();
  FirebaseFirestorePlatform.instance = _Fs(led);
  FirebaseFirestore.instance;
  return led;
}
