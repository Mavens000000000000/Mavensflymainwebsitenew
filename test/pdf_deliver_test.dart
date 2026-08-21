import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/pdf_deliver.dart';

void main() {
  group('pdfFileName', () {
    test('always ends in exactly one .pdf', () {
      expect(pdfFileName('Quotation-MF-REQ-20260821-0001'),
          'Quotation-MF-REQ-20260821-0001.pdf');
      expect(pdfFileName('report.pdf'), 'report.pdf');
      expect(pdfFileName('report.PDF'), 'report.pdf');
    });

    test('strips the characters a filesystem refuses', () {
      // Windows rejects \ / : * ? " < > | outright; Chrome silently rewrites
      // a slash, which is how a document lands somewhere nobody looks.
      expect(pdfFileName(r'Umrah Feb/Mar'), 'Umrah-Feb-Mar.pdf');
      expect(pdfFileName(r'a\b:c*d?e"f<g>h|i'), 'a-b-c-d-e-f-g-h-i.pdf');
    });

    test('em and en dashes become hyphens, not mojibake', () {
      expect(pdfFileName('Booking MF-REQ-1 — MavensFly'),
          'Booking-MF-REQ-1-MavensFly.pdf');
      expect(pdfFileName('Karachi – Jeddah'), 'Karachi-Jeddah.pdf');
    });

    test('collapses runs of whitespace and hyphens', () {
      expect(pdfFileName('group-fare-  KHI   JED'), 'group-fare-KHI-JED.pdf');
      expect(pdfFileName('a---b'), 'a-b.pdf');
    });

    test('never starts or ends with a hyphen', () {
      expect(pdfFileName('  — leading and trailing —  '),
          'leading-and-trailing.pdf');
    });

    test('a title that reduces to nothing still names a file', () {
      // A party with a blank name, a package with an empty title: the
      // download must not be called ".pdf".
      expect(pdfFileName(''), 'MavensFly-document.pdf');
      expect(pdfFileName('///'), 'MavensFly-document.pdf');
      expect(pdfFileName('   '), 'MavensFly-document.pdf');
    });

    test('caps the length every filesystem agrees on', () {
      final long = pdfFileName('x' * 400);
      expect(long.length, 124);
      expect(long.endsWith('.pdf'), isTrue);
    });

    test('keeps non-latin customer names rather than blanking them', () {
      // Urdu and Arabic names are legal in a filename; only the reserved
      // punctuation above is not.
      expect(pdfFileName('statement-محمد مختار'),
          'statement-محمد-مختار.pdf');
    });
  });
}
