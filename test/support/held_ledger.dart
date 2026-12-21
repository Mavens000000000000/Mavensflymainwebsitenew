/// A small ledger behind the real cloud_firestore API, for the journal
/// window: collections read by equality, batches written whole. A test can
/// hold a batch "on its way" ([HeldLedger.hold]), which is how a window
/// closed during a post is tried. Nothing leaves the test process.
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
  Completer<void>? _gate;
  var _n = 0;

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
  }

  List<MapEntry<String, Map<String, dynamic>>> col(String path) => [
        for (final e in docs.entries)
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
}

class _Doc extends DocumentReferencePlatform {
  _Doc(_Fs super.fs, super.path);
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
    final wants = parameters['where'] as List? ?? const [];
    bool hit(Map<String, dynamic> m) => wants.every((c) {
          final f = c[0];
          return m[f is FieldPath ? f.components.join('.') : '$f'] == c[2];
        });
    return QuerySnapshotPlatform([
      for (final e in fs.led.col(path))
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
  @override
  void set(String documentPath, Map<String, dynamic> data,
          [SetOptions? options]) =>
      _sets[documentPath] = data;
  @override
  Future<void> commit() async {
    await fs.led._gate?.future;
    fs.led.docs.addAll(_sets);
    fs.led.changes.add(null);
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
