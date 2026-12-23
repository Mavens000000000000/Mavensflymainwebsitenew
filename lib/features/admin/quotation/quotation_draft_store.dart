/// Draft autosave for the quotation builder (Console UX Phase 2, item 9).
///
/// B7 in the plan: all builder state was in-memory — a reload, an
/// accidental back, or a crashed tab lost a 20-minute quotation. This
/// store persists the working draft to `localStorage` (the existing
/// `local_store` seam — no new package) so the list can offer
/// "Continue where you left off" and the builder can restore.
///
/// Scope, deliberately narrow:
///   * ONE slot per staff user (the mock's single continue-card).
///   * Only NEW quotations (no MFLY number yet) are autosaved. A saved
///     quotation's record is the source of truth and reopening loads
///     it; autosaving edits of a saved record into the "new draft"
///     slot would let a stale local copy shadow the real record.
///   * The slot is cleared the moment a save succeeds — the draft
///     became a real quotation and the continue-card must not offer
///     to "continue" it.
///
/// Serialisation reuses the contract shape ([QuotationDraft.toJson] /
/// [QuotationDraft.fromJson]) so the autosaved draft is byte-for-byte
/// the payload a save would send. Three header fields the contract
/// payload does not carry (remarks, B2B agent fields, document title)
/// ride in a local-only `headerExtras` envelope key — they are merged
/// back on restore and never reach the server. Theme/language ride
/// the same way ([QuotationDraft.fromJson] takes them as parameters).
///
/// Every accessor is best-effort: a browser blocking site data must
/// never take the builder down (same rule as the brightness pref).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;

import '../../../core/storage/local_store_stub.dart'
    if (dart.library.js_interop) '../../../core/storage/local_store_web.dart';
import 'document/document_models.dart';
import 'quotation_adapter.dart';

/// One autosaved draft, as the list's continue-card and the builder's
/// restore path consume it.
class AutosavedQuotationDraft {
  const AutosavedQuotationDraft({
    required this.draft,
    required this.step,
    required this.savedAt,
    this.id = '',
  });

  /// Which of the person's unfinished quotations this is; '' is the one
  /// slot there was until 22 December.
  final String id;

  final QuotationDraft draft;

  /// Builder step index the user was on (0-based, clamped by the
  /// builder against its real step list on restore).
  final int step;

  final DateTime savedAt;
}

/// localStorage-backed autosave slot, one per staff user.
///
/// [read]/[write] default to the platform `local_store` functions;
/// tests inject an in-memory map through them.
class QuotationDraftStore {
  QuotationDraftStore({String? Function(String key)? read, void Function(String key, String value)? write})
      : _read = read ?? readLocal,
        _write = write ?? writeLocal;

  final String? Function(String key) _read;
  final void Function(String key, String value) _write;

  static String _key(String viewerName, [String id = '']) =>
      'mf.quotation.autosave.${viewerName.trim().toLowerCase()}'
      '${id.isEmpty ? '' : '.$id'}';

  /// The unfinished quotations kept for [viewerName].
  List<String> _ids(String viewerName) {
    try {
      final raw = _read('${_key(viewerName)}.ids') ?? '';
      return [
        '',
        if (raw.isNotEmpty) ...(jsonDecode(raw) as List).cast<String>(),
      ];
    } catch (_) {
      return const [''];
    }
  }

  void _writeIds(String viewerName, List<String> ids) => _write(
      '${_key(viewerName)}.ids',
      jsonEncode([for (final i in ids) if (i.isNotEmpty) i]));

  /// Every unfinished quotation of [viewerName], the newest first.
  List<AutosavedQuotationDraft> loadAll(String viewerName) => [
        for (final id in _ids(viewerName)) ?_load(viewerName, id),
      ]..sort((a, b) => b.savedAt.compareTo(a.savedAt));

  /// Persists [draft] for [viewerName]. Returns false when storage is
  /// unavailable (blocked site data) — the builder keeps working and
  /// simply shows no autosaved indicator.
  bool save(String viewerName, QuotationDraft draft,
      {required int step, DateTime? now, String id = ''}) {
    try {
      final h = draft.header;
      final ids = _ids(viewerName);
      if (!ids.contains(id)) _writeIds(viewerName, [...ids, id]);
      _write(
        _key(viewerName, id),
        jsonEncode({
          'v': 1,
          'savedAt': (now ?? DateTime.now()).toIso8601String(),
          'step': step,
          'theme': draft.theme.code,
          'language': draft.language.code,
          'headerExtras': {
            'remarks': h.remarks,
            'agentOrAgency': h.agentOrAgency,
            'agentCode': h.agentCode,
            'agentId': h.agentId,
            'documentTitle': h.documentTitle,
          },
          'draft': draft.toJson(),
        }),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The autosaved draft for [viewerName], or null when there is none
  /// (or it cannot be parsed — a corrupt slot reads as no slot, never
  /// as a crash).
  AutosavedQuotationDraft? load(String viewerName) =>
      loadAll(viewerName).firstOrNull;

  AutosavedQuotationDraft? _load(String viewerName, String id) {
    try {
      final raw = _read(_key(viewerName, id));
      if (raw == null || raw.isEmpty) return null;
      final env = jsonDecode(raw);
      if (env is! Map<String, dynamic>) return null;
      final payload = env['draft'];
      if (payload is! Map<String, dynamic>) return null;
      final extras = env['headerExtras'];
      final theme = DocumentTheme.values.firstWhere(
        (t) => t.code == '${env['theme'] ?? ''}',
        orElse: () => DocumentTheme.premium,
      );
      final language = DocumentLanguage.values.firstWhere(
        (l) => l.code == '${env['language'] ?? ''}',
        orElse: () => DocumentLanguage.english,
      );
      var draft = QuotationDraft.fromJson(
        payload,
        quotationNo: '',
        theme: theme,
        language: language,
        preparedByFallback: viewerName,
      );
      if (extras is Map<String, dynamic>) {
        draft = QuotationDraft(
          type: draft.type,
          clientType: draft.clientType,
          header: draft.header.copyWith(
            remarks: '${extras['remarks'] ?? ''}',
            agentOrAgency: '${extras['agentOrAgency'] ?? ''}',
            agentCode: '${extras['agentCode'] ?? ''}',
            agentId: '${extras['agentId'] ?? ''}',
            documentTitle: '${extras['documentTitle'] ?? ''}',
          ),
          hotels: draft.hotels,
          visas: draft.visas,
          transport: draft.transport,
          services: draft.services,
          payments: draft.payments,
          roe: draft.roe,
          discountType: draft.discountType,
          discountValue: draft.discountValue,
          theme: draft.theme,
          language: draft.language,
          preparedBy: draft.preparedBy,
          status: draft.status,
        );
      }
      final savedAt = DateTime.tryParse('${env['savedAt'] ?? ''}');
      if (savedAt == null) return null;
      final step = env['step'] is int ? env['step'] as int : 0;
      return AutosavedQuotationDraft(
          draft: draft, step: step, savedAt: savedAt, id: id);
    } catch (_) {
      return null;
    }
  }

  /// Drops the slot (draft saved for real, or user discarded it).
  /// Writing an empty string is the seam's delete: [load] treats
  /// empty as absent.
  void clear(String viewerName, {String id = ''}) {
    try {
      _write(_key(viewerName, id), '');
      if (id.isNotEmpty) {
        _writeIds(viewerName, _ids(viewerName)..remove(id));
      }
    } catch (e) {
      // Best-effort by design (blocked site data must never take
      // the builder down), but no longer invisible: a slot that
      // cannot be cleared would resurrect as a stale restore offer.
      debugPrint('quotation draft store: clear failed: $e');
    }
  }
}

/// "2 minutes ago" / "just now" / "3 hours ago" — the continue-card's
/// autosaved stamp. Pure so tests can pin it.
String autosaveAgeLabel(DateTime savedAt, DateTime now) {
  final d = now.difference(savedAt);
  if (d.isNegative || d.inSeconds < 45) return 'just now';
  if (d.inMinutes < 60) {
    final m = d.inMinutes;
    return m == 1 ? '1 minute ago' : '$m minutes ago';
  }
  if (d.inHours < 24) {
    final h = d.inHours;
    return h == 1 ? '1 hour ago' : '$h hours ago';
  }
  final days = d.inDays;
  return days == 1 ? '1 day ago' : '$days days ago';
}
