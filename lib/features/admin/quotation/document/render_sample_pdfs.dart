/// Sample render script for the Phase 6 PDF renderers.
///
/// Run from the phase6-build sandbox (never inside `repo/`):
///   dart run lib/features/admin/quotation/document/render_sample_pdfs.dart [outDir]
///
/// Writes EIGHT sample PDFs: premium + simple quotations and premium +
/// simple vouchers, each in English and Urdu. Every page is bannered
/// "SAMPLE - not a real quotation". No network, no email, nothing leaves
/// the machine.
library;

import 'dart:io';

import 'document_models.dart';
import 'document_pdf.dart';
import 'document_pdf_fonts.dart';
import 'document_samples.dart';

Future<void> main(List<String> args) async {
  // Load the real brand fonts + logo images (assets/pdf/). Without this,
  // renderers fall back to built-in fonts and styled-text logos.
  await DocPdfFonts.init(
      (name) => File(name.startsWith('google:')
              ? 'assets/google_fonts/${name.substring(7)}'
              : 'assets/pdf/$name')
          .readAsBytes());

  final outDir = Directory(args.isNotEmpty ? args[0] : 'out');
  await outDir.create(recursive: true);

  final jobs = <String, Future<List<int>>>{
    'sample-quotation-premium-en.pdf': renderQuotationPdf(
        samplePremiumQuotation(language: DocumentLanguage.english)),
    'sample-quotation-premium-ur.pdf': renderQuotationPdf(
        samplePremiumQuotation(language: DocumentLanguage.urdu)),
    'sample-quotation-simple-en.pdf': renderQuotationPdf(
        sampleSimpleQuotation(language: DocumentLanguage.english)),
    'sample-quotation-simple-ur.pdf': renderQuotationPdf(
        sampleSimpleQuotation(language: DocumentLanguage.urdu)),
    'sample-voucher-premium-en.pdf': renderVoucherPdf(
        samplePremiumVoucher(language: DocumentLanguage.english)),
    'sample-voucher-premium-ur.pdf': renderVoucherPdf(
        samplePremiumVoucher(language: DocumentLanguage.urdu)),
    'sample-voucher-simple-en.pdf': renderVoucherPdf(
        sampleSimpleVoucher(language: DocumentLanguage.english)),
    'sample-voucher-simple-ur.pdf': renderVoucherPdf(
        sampleSimpleVoucher(language: DocumentLanguage.urdu)),
  };

  for (final entry in jobs.entries) {
    final bytes = await entry.value;
    final file = File('${outDir.path}/${entry.key}');
    await file.writeAsBytes(bytes);
    // ignore: avoid_print
    print('wrote ${file.path} (${bytes.length} bytes)');
  }
}
