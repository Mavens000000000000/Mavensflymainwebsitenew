/// PDF download/share action tests (owner order 2026-11-28).
///
/// Pure tests: link resolution (stored URL → Drive view link →
/// null), share text (number + customer + link, never an amount),
/// WhatsApp/mailto URL building. Widget tests: actions enabled only
/// when a PDF is actually stored; disabled with the honest reason
/// otherwise; Copy link really writes the clipboard.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/quotation/quotation_pdf_actions.dart';

Widget _host(Widget child) => MaterialApp(
      home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: child)),
    );

void main() {
  group('quotationPdfShareLink', () {
    test('a link kept with the record is offered', () {
      expect(
        quotationPdfShareLink(
          pdfUrl: 'https://files.example/q.pdf',
          driveFileId: 'file-1',
        ),
        'https://files.example/q.pdf',
      );
    });

    test('a Google Drive or Sheet link is never offered', () {
      expect(quotationPdfShareLink(pdfUrl: '', driveFileId: 'file-1'), isNull);
      expect(
          quotationPdfShareLink(
              pdfUrl: 'https://drive.google.com/file/d/x/view'),
          isNull);
      expect(
          quotationPdfShareLink(
              pdfUrl: 'https://docs.google.com/spreadsheets/d/x'),
          isNull);
    });

    test('null when nothing is stored (never a made-up link)', () {
      expect(quotationPdfShareLink(), isNull);
      expect(quotationPdfShareLink(pdfUrl: '  ', driveFileId: ''), isNull);
    });
  });

  group('share text + URLs', () {
    test('share text carries number + customer + link, no amounts', () {
      final text = quotationShareText(
        kindLabel: 'Quotation',
        number: 'MFLY-UMR-2026-0352',
        customer: 'TEST WALKTHROUGH',
        link: 'https://drive.example/352.pdf',
      );
      expect(
        text,
        'Assalam-o-Alaikum TEST WALKTHROUGH, your Quotation '
        'MFLY-UMR-2026-0352 from MavensFLY Travel & Tours is ready: '
        'https://drive.example/352.pdf',
      );
      expect(text.contains('PKR'), isFalse);
      expect(text.contains('SAR'), isFalse);
    });

    test('share text without a link says the PDF is attached', () {
      // The share-sheet route (audit M6): the file rides along, so
      // the message must not dangle a missing link after a colon.
      final text = quotationShareText(
        kindLabel: 'Quotation',
        number: 'MFLY-UMR-2026-0352',
        customer: 'TEST WALKTHROUGH',
      );
      expect(
        text,
        'Assalam-o-Alaikum TEST WALKTHROUGH, your Quotation '
        'MFLY-UMR-2026-0352 from MavensFLY Travel & Tours is ready '
        '— attached as a PDF.',
      );
      expect(text.contains('PKR'), isFalse);
      expect(text.contains('SAR'), isFalse);
    });

    test('share text without a customer name stays clean', () {
      final text = quotationShareText(
        kindLabel: 'Voucher',
        number: 'MFLY-VCH-2026-0016',
        customer: '',
        link: 'https://drive.example/v.pdf',
      );
      expect(text, startsWith('Assalam-o-Alaikum, your Voucher'));
    });

    test('WhatsApp: local 03xx number becomes international 92xx', () {
      final url = quotationWhatsAppUrl(
        phone: '0324-4619805',
        text: 'Hello there',
      );
      expect(url, 'https://wa.me/923244619805?text=Hello%20there');
    });

    test('WhatsApp: already-international number passes through', () {
      final url = quotationWhatsAppUrl(
        phone: '+92 325 7359610',
        text: 'Hi',
      );
      expect(url, 'https://wa.me/923257359610?text=Hi');
    });

    test('WhatsApp: no phone opens the share picker', () {
      final url = quotationWhatsAppUrl(text: 'Hi there');
      expect(url, 'https://wa.me/?text=Hi%20there');
    });

    test('mailto carries subject + body, recipient optional', () {
      final url = quotationMailtoUrl(
        email: 'customer@example.com',
        subject: 'Quotation MFLY-UMR-2026-0352 — MavensFLY Travel & Tours',
        body: 'Your PDF: https://drive.example/352.pdf',
      );
      expect(url, startsWith('mailto:customer@example.com?subject='));
      expect(url, contains('body=Your%20PDF%3A'));
      final bare = quotationMailtoUrl(subject: 'S', body: 'B');
      expect(bare, 'mailto:?subject=S&body=B');
    });
  });

  group('QuotationPdfActions widget', () {
    testWidgets('panel: all four actions enabled with a stored PDF',
        (tester) async {
      await tester.pumpWidget(_host(const QuotationPdfActions(
        number: 'MFLY-UMR-2026-0352',
        customer: 'TEST WALKTHROUGH',
        pdfUrl: 'https://drive.example/352.pdf',
      )));
      for (final label in ['Download PDF', 'WhatsApp', 'Copy link', 'Email']) {
        final button = tester.widget<OutlinedButton>(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(OutlinedButton),
          ),
        );
        expect(button.onPressed, isNotNull, reason: label);
      }
      expect(find.textContaining('PDF not stored yet'), findsNothing);
    });

    testWidgets('panel: no stored PDF disables everything, with reason',
        (tester) async {
      await tester.pumpWidget(_host(const QuotationPdfActions(
        number: 'MFLY-UMR-2026-0352',
        customer: 'TEST WALKTHROUGH',
      )));
      for (final label in ['Download PDF', 'WhatsApp', 'Copy link', 'Email']) {
        final button = tester.widget<OutlinedButton>(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(OutlinedButton),
          ),
        );
        expect(button.onPressed, isNull, reason: label);
      }
      // The honest reason is visible (caption) and on the tooltips.
      expect(
        find.text('Open the quotation to download it'),
        findsOneWidget,
      );
      expect(find.byType(Tooltip), findsWidgets);
    });

    testWidgets('panel: an old Drive file id opens nothing',
        (tester) async {
      await tester.pumpWidget(_host(const QuotationPdfActions(
        number: 'MFLY-UMR-2026-0352',
        customer: 'TEST WALKTHROUGH',
        driveFileId: 'file-352',
      )));
      final button = tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.text('Download PDF'),
          matching: find.byType(OutlinedButton),
        ),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('copy link writes the link to the clipboard',
        (tester) async {
      String? copied;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.pumpWidget(_host(const QuotationPdfActions(
        number: 'MFLY-UMR-2026-0352',
        customer: 'TEST WALKTHROUGH',
        pdfUrl: 'https://drive.example/352.pdf',
      )));
      await tester.tap(find.text('Copy link'));
      await tester.pump();
      expect(copied, 'https://drive.example/352.pdf');
      expect(find.text('PDF link copied'), findsOneWidget);
    });

    testWidgets('compact: menu opens with the four actions',
        (tester) async {
      await tester.pumpWidget(_host(const QuotationPdfActions(
        number: 'MFLY-UMR-2026-0352',
        customer: 'TEST WALKTHROUGH',
        pdfUrl: 'https://drive.example/352.pdf',
        compact: true,
      )));
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      expect(find.text('Download PDF'), findsOneWidget);
      expect(find.text('Share on WhatsApp'), findsOneWidget);
      expect(find.text('Copy link'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
    });

    testWidgets('compact: disabled without a stored PDF', (tester) async {
      await tester.pumpWidget(_host(const QuotationPdfActions(
        number: 'MFLY-UMR-2026-0352',
        customer: 'TEST WALKTHROUGH',
        compact: true,
      )));
      final menu = tester.widget<PopupMenuButton<String>>(
        find.byType(PopupMenuButton<String>),
      );
      expect(menu.enabled, isFalse);
      expect(
        menu.tooltip,
        'Open the quotation to download it',
      );
    });

    testWidgets('panel: on-demand renderer enables file + share actions',
        (tester) async {
      await tester.pumpWidget(_host(QuotationPdfActions(
        number: 'MFLY-UMR-2026-0352',
        customer: 'TEST WALKTHROUGH',
        onDemandPdfBytes: () async => Uint8List.fromList([37, 80, 68, 70]),
      )));
      for (final label in ['Preview PDF', 'Print PDF', 'Download PDF']) {
        final button = tester.widget<OutlinedButton>(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(OutlinedButton),
          ),
        );
        expect(button.onPressed, isNotNull, reason: label);
      }
      // WhatsApp/Email share the rendered file (audit M6) — enabled
      // without a stored link. Copy link still needs a real URL.
      for (final label in ['WhatsApp', 'Email']) {
        final button = tester.widget<OutlinedButton>(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(OutlinedButton),
          ),
        );
        expect(button.onPressed, isNotNull, reason: label);
      }
      final copy = tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.text('Copy link'),
          matching: find.byType(OutlinedButton),
        ),
      );
      expect(copy.onPressed, isNull, reason: 'Copy link');
      expect(find.textContaining('PDF not available yet'), findsNothing);
    });

    testWidgets('compact: on-demand renderer enables the menu',
        (tester) async {
      await tester.pumpWidget(_host(QuotationPdfActions(
        number: 'MFLY-UMR-2026-0352',
        customer: 'TEST WALKTHROUGH',
        compact: true,
        onDemandPdfBytes: () async => Uint8List.fromList([37, 80, 68, 70]),
      )));
      final menu = tester.widget<PopupMenuButton<String>>(
        find.byType(PopupMenuButton<String>),
      );
      expect(menu.enabled, isTrue);
      expect(menu.tooltip, 'PDF actions');
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      final items = tester
          .widgetList<PopupMenuItem<String>>(
              find.byType(PopupMenuItem<String>))
          .toList();
      final byValue = {for (final i in items) i.value: i.enabled};
      expect(byValue['download'], isTrue);
      expect(byValue['preview'], isTrue);
      expect(byValue['print'], isTrue);
      // Share-sheet route (audit M6): WhatsApp/Email share the
      // rendered file; Copy link still needs a stored URL.
      expect(byValue['whatsapp'], isTrue);
      expect(byValue['copy'], isFalse);
      expect(byValue['email'], isTrue);
    });
  });
}
