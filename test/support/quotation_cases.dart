/// The saved quotations of tool/rules/fixtures/quotation-summary.json, the
/// one table that holds the console and the page behind Copy link together,
/// opened as the console opens them. Made-up people and hotels only.
library;

import 'dart:convert';
import 'dart:io';

import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart'
    show QuotationRow;
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';

const caseNumber = 'MFLY-UMR-2026-8801';

/// The plain case: PKR 1,250,000 agreed for five adults, everything priced
/// in riyals, 1 SAR = PKR 76.
const agreedCase = 'Five adults, priced in riyals, an agreed total';

/// The everyday family: one visa line for the adults, one for the children,
/// both at one price.
const familyCase =
    'Adults and children pay the same visa: one price per person';

final quotationCases = [
  for (final c
      in (json.decode(
                File(
                  'tool/rules/fixtures/quotation-summary.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>)['cases']
          as List)
    c as Map<String, dynamic>,
];

Map<String, dynamic> quotationCase(String about) =>
    quotationCases.singleWhere((c) => c['about'] == about);

/// The bars the table wants for the case [about], as (label, amount).
List<(String, String)> barsOf(String about) => [
  for (final b in quotationCase(about)['bars'] as List) ('${b[0]}', '${b[1]}'),
];

/// The saved quotation of the case [about].
QuotationDraft quotationOf(
  String about, {
  DocumentLanguage language = DocumentLanguage.english,
  DocumentTheme? theme,
}) => openCase(quotationCase(about), language: language, theme: theme);

/// The saved quotation of one row of the table.
QuotationDraft openCase(
  Map<String, dynamic> c, {
  DocumentLanguage language = DocumentLanguage.english,
  DocumentTheme? theme,
}) {
  final doc = c['doc'] as Map<String, dynamic>;
  return QuotationDraft.fromJson(
    doc['quotation'] as Map<String, dynamic>,
    quotationNo: caseNumber,
    language: language,
    theme: theme ?? DocumentTheme.fromCode(doc['theme'] as String),
  );
}

/// Its total, as the server stored it.
num storedTotal(String about) =>
    (quotationCase(about)['doc'] as Map)['netTotalPkr'] as num;

/// An adapter that has one saved quotation, [draft], and lists it.
class OneQuotation extends UnconnectedQuotationAdapter {
  const OneQuotation(this.draft, {this.rows = const []});
  final QuotationDraft? draft;
  final List<QuotationRow> rows;

  @override
  Future<List<QuotationRow>> listQuotations() async => rows;

  @override
  Future<SavedQuotation?> getQuotation(String number) async => SavedQuotation(
    number: number,
    draft: draft,
    status: QuotationStatus.sent,
    customer: draft?.header.customer ?? '',
    preparedBy: draft?.preparedBy ?? '',
    theme: draft?.theme ?? DocumentTheme.premium,
    pdfUrl: '',
    driveFileId: '',
  );
}
