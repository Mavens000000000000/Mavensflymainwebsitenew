// One payment to a vendor is one line of his statement, the same in the two
// places that show it: `payments` of
// tool/rules/fixtures/vendor-statement.json. This test holds Accounts' own
// window to it, as it stands on the screen; the server's side
// (functions/vendor-statement.js, for whoever the CEO gave vendor statements)
// reads the same file in tool/rules/vendorstatement.test.mjs.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/models/cms_models.dart'
    show serviceCategoryLabel;
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';

import 'support/statement_bench.dart';

final _cases =
    ((json.decode(
                  File(
                    'tool/rules/fixtures/vendor-statement.json',
                  ).readAsStringSync(),
                )
                as Map<String, dynamic>)['payments']
            as List)
        .cast<Map<String, dynamic>>();

Map<String, Object> _asInTable(StatementLine l, {required bool foreign}) => {
  'ref': l.ref,
  'debit': l.debit,
  'credit': l.credit,
  'balance': l.balance,
  if (l.tags.isNotEmpty)
    'parts': [
      for (final (i, t) in l.tags.indexed)
        {
          'bill': t.number,
          'amount': t.amountPkr,
          if (l.tagsFx.isNotEmpty) 'fx': l.tagsFx[i],
        },
    ],
  if (l.wholePkr != 0) 'partOf': l.wholePkr,
  if (l.fx != null) 'fx': l.fx!,
  if (foreign) 'fxBalance': l.fxBalance ?? 0,
};

void main() {
  test('the table has the payments there are', () {
    expect(_cases.length, greaterThanOrEqualTo(8));
  });

  for (final c in _cases) {
    testWidgets('${c['about']}', (t) async {
      await pumpStatement(t, zzDesk, [
        for (final e in (c['entries'] as List).cast<Map<String, dynamic>>())
          FinTxn.fromMap('${e['id']}', e),
      ]);
      final service = '${c['service'] ?? ''}';
      if (service.isNotEmpty) {
        final box = find.byKey(const ValueKey('statement-service'));
        await t.tap(box);
        await t.pumpAndSettle();
        await t.tap(find.text(serviceCategoryLabel(service)).last);
        await t.pumpAndSettle();
      }
      final fx = c['fx'] as Map<String, dynamic>?;
      final lines = t
          .widget<AppTable<StatementLine>>(find.byType(AppTable<StatementLine>))
          .rows;
      final want = (c['lines'] as List).cast<Map<String, dynamic>>();
      expect(
        [for (final l in lines) _asInTable(l, foreign: fx != null)],
        [
          for (final w in want)
            {
              for (final e in w.entries)
                if (e.key != 'fxRate') e.key: e.value,
            },
        ],
      );
      for (final w in want) {
        if (w['fxRate'] == null) continue;
        expect(
          lines.firstWhere((l) => l.ref == w['ref']).fxRate,
          w['fxRate'],
          reason: 'at the rate of the whole',
        );
      }
      if (fx == null) return;
      // The foot of the window, and what it says of the entries that are not
      // in his currency.
      expect(footer(t, 'BILLED IN SAR'), 'SAR ${_n(fx['billed'])}');
      expect(footer(t, 'PAID IN SAR'), 'SAR ${_n(fx['paid'])}');
      expect(footer(t, 'CLOSING IN SAR'), 'SAR ${_n(fx['balance'])}');
      final why = find.byKey(const ValueKey('statement-print-why'));
      if (fx['others'] == 0) {
        expect(why, findsNothing);
      } else {
        expect(
          t.widget<Text>(why).data,
          contains('${fx['others']} entries up to '),
        );
      }
    });
  }
}

String _n(Object? v) => '$v'.replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+$)'),
  (m) => '${m[1]},',
);
