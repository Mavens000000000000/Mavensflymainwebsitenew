import 'package:flutter_test/flutter_test.dart';
import 'dart:io';

/// Source pins: the row actions an owner asked for must not quietly go.
void main() {
  final finance =
      File('lib/features/admin/admin_finance.dart').readAsStringSync();
  final marketing =
      File('lib/features/admin/admin_marketing.dart').readAsStringSync();

  test('customers, vendors and agents can be edited, disabled, deleted', () {
    for (final k in ['party-edit-', 'party-toggle-', 'party-delete-',
        'parties-show-disabled']) {
      expect(finance.contains(k), isTrue, reason: k);
    }
    // A party with ledger entries is never deleted.
    expect(finance.contains('cannot be deleted'), isTrue);
  });

  test('accounts can be edited, disabled, deleted and enabled again', () {
    for (final k in ['account-edit-', 'account-disable-', 'account-delete-',
        'account-disabled-']) {
      expect(finance.contains(k), isTrue, reason: k);
    }
    expect(finance.contains('kDefaultAccounts.containsKey(a.id)'), isTrue);
  });

  test('a marketing page that is not live can be deleted by the owner', () {
    expect(marketing.contains('marketing-delete-'), isTrue);
    expect(marketing.contains("_isOwner && p.status != 'published'"), isTrue);
  });
}
