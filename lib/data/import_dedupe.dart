/// Importing the same file twice must not double the money.
///
/// ── WHAT WAS HAPPENING ─────────────────────────────────────────────────
///
/// Three import paths — the visa CSV, the party CSV and the website
/// booking importer — each ended in an unconditional `add()`. No path
/// asked whether the row was already in. So:
///
///   re-import a 400-row visa sheet  ->  800 sale vouchers, visa revenue
///                                       doubled, 400 customers' AR
///                                       doubled, aging doubled
///   re-import a party sheet         ->  every party duplicated INCLUDING
///                                       its openingPkr, so total
///                                       receivables rose by the whole
///                                       opening set
///   re-import a booking             ->  two files and two sale vouchers
///
/// Supplying a Ref column did not help: the same ref simply posted
/// twice. And where a reference was GENERATED it was built from
/// `DateTime.now()` — a date-and-row tag, or `millisecondsSinceEpoch %
/// 10000` — so the same row imported on a different day produced a
/// different reference and could never be recognised at all.
///
/// ── THE RULE ───────────────────────────────────────────────────────────
///
/// A row's reference must be a function of the ROW, not of the clock.
/// Same row, same reference, any day, any machine, any operator — and
/// then one query answers "already imported".
library;

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'models/finance_models.dart';

/// A stable, short, human-quotable reference derived from a row's own
/// content.
///
/// FNV-1a over the normalised parts: tiny, dependency-free, and
/// deterministic across platforms — which `Object.hashCode` is NOT in
/// Dart (it varies per run on the VM and differs on the web), and a hash
/// that changes between runs would defeat the whole purpose.
///
/// Collisions are possible in principle at 2^32; in practice a clash
/// needs two rows differing in content while agreeing on the hash, and
/// the consequence is one skipped row reported as already-imported
/// rather than silent money movement. The old behaviour's consequence
/// was doubled revenue.
String stableImportRef(String prefix, Iterable<String> parts) {
  const offset = 0x811c9dc5;
  const prime = 0x01000193;
  var hash = offset;
  final joined = parts.map((p) => p.trim().toLowerCase()).join('|');
  for (final byte in utf8.encode(joined)) {
    hash = ((hash ^ byte) * prime) & 0xFFFFFFFF;
  }
  return '$prefix-${hash.toRadixString(36).toUpperCase().padLeft(7, '0')}';
}

/// The deterministic `finTxns` document id for an auto/imported
/// voucher — a function of the dedupe key itself, (voucher, refNo).
///
/// ── WHY THE ID, NOT JUST THE QUERY ──────────────────────────────────
///
/// [ledgerRefExists] + `add()` is check-then-add: two tabs, two
/// operators, or a double-tap that escapes a busy flag can both
/// observe "absent" and both post (audit P-02). Sequential retries
/// were safe; concurrent ones were not, and Firestore has no
/// uniqueness constraint to catch it. Writing to an id derived from
/// the key closes the race at the storage layer: both racers write
/// the SAME document, so the second write lands on the first
/// instead of beside it.
///
/// The readable part keeps the id quotable in the Firebase console;
/// the FNV-1a hash of the EXACT refNo (case and punctuation intact —
/// the dedupe query matches `refNo` exactly, so the id must too)
/// keeps refs that differ only by punctuation or case from
/// collapsing onto one document.
String autoVoucherDocId(String refNo, VoucherType voucher) {
  const offset = 0x811c9dc5;
  const prime = 0x01000193;
  var hash = offset;
  for (final byte in utf8.encode('${voucher.name}|$refNo')) {
    hash = ((hash ^ byte) * prime) & 0xFFFFFFFF;
  }
  final readable = refNo.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  final trimmed =
      readable.length > 40 ? readable.substring(0, 40) : readable;
  return 'auto_${voucher.name}_'
      '${hash.toRadixString(36).toUpperCase().padLeft(7, '0')}_$trimmed';
}

/// True when a voucher with this reference is already in the ledger.
///
/// Matches `AdminRepo.autoPost`'s dedupe exactly — (refNo, voucher) —
/// so an imported row and an auto-posted document cannot shadow each
/// other by accident.
///
/// NOTE (audit P-02): this query alone does not make a following
/// `add()` safe against a concurrent writer doing the same check.
/// New voucher writes should go to [autoVoucherDocId] with `set()`
/// so racing writers converge on one document; this check remains
/// the way to find (and re-sync) vouchers written before that.
Future<bool> ledgerRefExists(
    FirebaseFirestore db, String refNo, VoucherType voucher) async {
  if (refNo.isEmpty) return false;
  final found = await db
      .collection('finTxns')
      .where('refNo', isEqualTo: refNo)
      .where('voucher', isEqualTo: voucher.name)
      .limit(1)
      .get();
  return found.docs.isNotEmpty;
}

/// True when a document with this exact field value already exists.
/// Used for the booking file, which is keyed on the booking it came
/// from rather than on a timestamp.
Future<bool> docExists(FirebaseFirestore db, String collection,
    String field, String value) async {
  if (value.isEmpty) return false;
  final found = await db
      .collection(collection)
      .where(field, isEqualTo: value)
      .limit(1)
      .get();
  return found.docs.isNotEmpty;
}

/// What an import actually did, so the dialog can say it.
class ImportTally {
  int posted = 0;
  int alreadyIn = 0;
  final List<String> errors = [];

  /// The sentence an operator needs: what went in, what was already
  /// there, what could not be read. "400 imported" said nothing about
  /// whether it was the first time.
  String get summary => [
        '$posted posted',
        if (alreadyIn > 0) '$alreadyIn already imported (skipped)',
        if (errors.isNotEmpty) '${errors.length} skipped with errors',
      ].join(', ');
}
