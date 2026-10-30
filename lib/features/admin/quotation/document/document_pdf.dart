/// Theme dispatch for the MavensFLY document PDF renderers (Phase 6).
///
/// The renderer is picked from `doc.theme` - the admin-selected proforma
/// theme (`DocumentTheme.premium` / `DocumentTheme.simple`,
/// [DocumentTheme.fromCode] for stored codes). Vouchers dispatch on their
/// own theme the same way; the voucher guard ([VoucherDocument.issue])
/// still refuses any amount before a number is issued.
library;

import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;

import 'document_models.dart';
import 'quotation_pdf_premium.dart';
import 'quotation_pdf_simple.dart';
import 'voucher_pdf.dart';

/// Renders a quotation proforma in the document's own theme.
Future<Uint8List> renderQuotationPdf(QuotationDocument doc) {
  switch (doc.theme) {
    case DocumentTheme.premium:
      return buildQuotationPdfPremium(doc);
    case DocumentTheme.simple:
      return buildQuotationPdfSimple(doc);
  }
}

/// Builds the quotation [pw.Document] without saving (test hook).
pw.Document buildQuotationDocument(QuotationDocument doc) {
  switch (doc.theme) {
    case DocumentTheme.premium:
      return buildPremiumQuotationDocument(doc);
    case DocumentTheme.simple:
      return buildSimpleQuotationDocument(doc);
  }
}

/// Renders a price-free voucher in the document's own theme shell.
Future<Uint8List> renderVoucherPdf(VoucherDocument doc) =>
    buildVoucherPdf(doc);
