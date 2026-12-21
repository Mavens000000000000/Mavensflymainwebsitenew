/// Settings, CEO only: download a full copy of the database before a
/// change, and see how many records each collection held so the file
/// can be checked. Read-only.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/csv_download_stub.dart'
    if (dart.library.js_interop) '../../core/utils/export/csv_download_web.dart';
import '../../data/api_base.dart';
import '../../data/models/cms_models.dart' show Department;
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';

/// The server said no; [status] is its answer.
class BackupRefused implements Exception {
  const BackupRefused(this.status);
  final int status;
}

/// Fetches the backup; returns the file's bytes.
typedef BackupFetch = Future<List<int>> Function();

final backupFetchProvider = Provider<BackupFetch>((ref) => () async {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken() ?? '';
      final r = await http.get(Uri.parse('$kApiBase/admin/backup'),
          headers: {'Authorization': 'Bearer $token'}).timeout(
          const Duration(minutes: 10));
      if (r.statusCode != 200) throw BackupRefused(r.statusCode);
      return r.bodyBytes;
    });

/// Saves the file to this computer.
final backupSaveProvider =
    Provider<Future<void> Function(String, Uint8List)>((ref) =>
        (name, bytes) => downloadBytesFile(name, bytes, 'application/json'));

/// The counts a backup file ends with, once they agree with what is in it.
/// Throws a [FormatException] for anything that is not a whole backup.
///
/// The counts are written last and every record has a line of its own
/// (functions/backup-file.js), so counting lines is enough. The file is not
/// taken apart: with every attachment in it, that is more than a phone can
/// hold.
Map<String, int> readBackupCounts(List<int> bytes) {
  const tail = 64 * 1024;
  final end = utf8.decode(
      bytes.sublist(bytes.length > tail ? bytes.length - tail : 0),
      allowMalformed: true);
  final at = end.lastIndexOf('},"counts":');
  if (at < 0) throw const FormatException('cut short');
  final counts = {
    for (final e in ((json.decode('{${end.substring(at + 2)}')
            as Map)['counts'] as Map)
        .entries)
      '${e.key}': (e.value as num).toInt(),
  };
  var lines = 0;
  for (final b in bytes) {
    if (b == 0x0a) lines++;
  }
  // Two for each collection, its first line and its last; one for the start.
  final records = counts.values.fold<int>(0, (a, b) => a + b);
  if (lines != records + 2 * counts.length + 1) {
    throw const FormatException('counts disagree');
  }
  return counts;
}

class BackupCard extends ConsumerStatefulWidget {
  const BackupCard({super.key});

  @override
  ConsumerState<BackupCard> createState() => _State();
}

class _State extends ConsumerState<BackupCard> {
  bool _busy = false;
  String? _error;
  Map<String, int>? _counts;
  String _file = '';

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await ref.read(backupFetchProvider)();
      // Read it back before saving: a file that was cut short, or whose
      // counts disagree with its contents, is not a backup.
      final counts = readBackupCounts(bytes);
      final name =
          'mavensfly-backup-${DateTime.now().toIso8601String().substring(0, 16).replaceAll(':', '')}.json';
      await ref.read(backupSaveProvider)(
          name, bytes is Uint8List ? bytes : Uint8List.fromList(bytes));
      if (!mounted) return;
      setState(() {
        _busy = false;
        _counts = counts;
        _file = name;
      });
    } catch (e) {
      if (!mounted) return;
      // Say which of the three it was, so the next step is clear.
      final why = e is BackupRefused
          ? (e.status == 401 || e.status == 403
              ? 'The server refused: only the CEO login can take a backup. '
                  'Sign out, sign in again as the CEO and retry.'
              : 'The server answered with an error (${e.status}).')
          : e is FormatException || e is TypeError
              ? 'The file arrived but did not check out.'
              : 'The server could not be reached or took too long.';
      setState(() {
        _busy = false;
        _error = 'The backup could not be made or did not check out. '
            '$why Nothing was saved; try again before changing anything.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(staffSelfProvider).value;
    if (me?.department != Department.superAdmin) {
      return const SizedBox.shrink();
    }
    final c = _counts;
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Full backup', style: AppType.h3().copyWith(fontSize: 18)),
          const SizedBox(height: AppSpace.sm),
          Text(
              'Downloads one file with every record: staff, agents and '
              'vendors, quotations, invoices, ledger entries, bookings, '
              'travellers and imports, with their notes and attachments. '
              'Take one before any large change and keep it somewhere safe. '
              'Nothing is changed by it. Passwords and keys are left out.',
              style: AppType.bodySmall(color: cc.textSecondary)),
          const SizedBox(height: AppSpace.md),
          FilledButton.icon(
            key: const ValueKey('backup-download'),
            icon: const Icon(Icons.cloud_download_outlined, size: 18),
            label: Text(_busy ? 'Preparing…' : 'Download full backup'),
            onPressed: _busy ? null : _run,
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpace.sm),
            Text(_error!,
                key: const ValueKey('backup-error'),
                style: AppType.bodySmall(color: cc.error)),
          ],
          if (c != null) ...[
            const SizedBox(height: AppSpace.sm),
            Text(
                'Saved and checked: $_file. '
                '${c.values.fold<int>(0, (a, b) => a + b)} records in '
                '${c.length} collections.',
                key: const ValueKey('backup-done'),
                style: AppType.bodySmall(color: cc.success)
                    .copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
                [
                  for (final e in c.entries)
                    if (e.value > 0) '${e.key} ${e.value}',
                ].join(' · '),
                style: AppType.bodySmall(color: cc.textSecondary)),
          ],
        ],
      ),
    );
  }
}
