/// Console UX Phase 1 — golden renders of the changed surfaces for
/// owner approval (desktop width 1440×900).
///
/// Same philosophy as golden_console_test.dart: rendered with
/// `--update-goldens` and read by a human. Real app theme, real
/// vendored fonts + MaterialIcons, so the pictures show the actual
/// typography and icons. A live-browser screenshot route is not
/// possible for these screens (the console needs a signed-in admin
/// session), so these widget renders are the honest stand-in.
///
/// Also writes the numberless-voucher preview PDF (item 17's band)
/// to ../phase1-screenshots/ so it can be opened and looked at.
@Tags(['golden'])
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_bookings.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_builder.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_pdf.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_pdf_actions.dart';

class _GoldenFake implements QuotationAdapter {
  Completer<List<QuotationRow>>? listGate;
  List<QuotationRow> rows = const [];

  @override
  Future<List<QuotationRow>> listQuotations() =>
      listGate?.future ?? Future.value(rows);
  @override
  Future<SavedQuotation?> getQuotation(String number) async => null;
  @override
  Future<List<MasterRow>> getMasters(MasterKind kind) async => const [];
  @override
  Future<List<AdminBooking>> listBookings() async => const [];
  @override
  Future<QuotationSaveResult> saveQuotation(QuotationDraft draft,
          {String? retryQuotationNo,
          void Function(QuotationSaveStage stage)? onStage}) async =>
      const QuotationSaveResult(
        quotationNo: 'MFLY-UMR-2026-0001',
        pdfUrl: 'https://drive.example/MFLY-UMR-2026-0001.pdf',
      );
  @override
  Future<QuotationSaveResult> saveQuotationJson(
          Map<String, dynamic> quotationJson,
          {DocumentTheme theme = DocumentTheme.premium,
          String? retryQuotationNo}) async =>
      const QuotationSaveResult(quotationNo: 'MFLY-UMR-2026-0001');
  @override
  Future<QuotationPdfResult> savePdfToDrive(
          {required String quotationNo,
          required DocumentTheme theme,
          required QuotationDraft draft,
          void Function(QuotationSaveStage stage)? onStage}) async =>
      const QuotationPdfResult(
          pdfUrl: 'https://drive.example/pdf', driveFileId: 'file-1');
  @override
  Future<QuotationVoucherResult> issueVoucher(
          {required String quotationNo,
          required VoucherScope scope,
          required bool carriesAmounts}) async =>
      QuotationVoucherResult(
          quotationNo: quotationNo,
          voucherNo: 'MFLY-VCH-2026-0001',
          scope: scope,
          pdfUrl: 'https://drive.example/voucher.pdf');
  @override
  Future<QuotationStatusResult> changeStatus(
          {required String quotationNo,
          required QuotationStatus status}) async =>
      QuotationStatusResult(
          quotationNo: quotationNo,
          status: status,
          bookingNo: 'MFLY-BKG-2026-0001');
  @override
  bool get mastersIsMock => true;
  @override
  int get lastListSkipped => 0;
  @override
  int get lastBookingsSkipped => 0;
}

const _staff = StaffMember(
  email: 'test@example.com',
  name: 'Test User',
  department: Department.superAdmin,
);

final _header = QuotationHeader(
  customer: 'Test Customer',
  contact: '0300-0000000',
  adults: 2,
  takeOff: DateTime(2026, 12, 1),
  returnDate: DateTime(2026, 12, 15),
  preparedBy: 'Test User',
);

ThemeData _theme() {
  final t = AppTheme.light;
  return t.copyWith(textTheme: t.textTheme.apply(fontFamily: 'Nunito_400'));
}

Widget _host(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: Scaffold(backgroundColor: cc.paper, body: child),
    );

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    Future<void> load(String family, Map<int, String> byWeight) async {
      for (final e in byWeight.entries) {
        final loader = FontLoader('${family}_${e.key}');
        final bytes =
            await File('assets/google_fonts/${e.value}').readAsBytes();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
        await loader.load();
      }
    }

    await load('Montserrat', {
      400: 'Montserrat-Regular.ttf',
      500: 'Montserrat-Medium.ttf',
      600: 'Montserrat-SemiBold.ttf',
      700: 'Montserrat-Bold.ttf',
      800: 'Montserrat-ExtraBold.ttf',
    });
    await load('Nunito', {
      400: 'Nunito-Regular.ttf',
      500: 'Nunito-Medium.ttf',
      600: 'Nunito-SemiBold.ttf',
      700: 'Nunito-Bold.ttf',
      800: 'Nunito-ExtraBold.ttf',
    });
    for (final dir in [
      '${Platform.environment['FLUTTER_ROOT'] ?? ''}'
          '/bin/cache/artifacts/material_fonts',
      '${Platform.environment['HOME'] ?? ''}'
          '/flutter-sdk/flutter/bin/cache/artifacts/material_fonts',
    ]) {
      final f = File('$dir/MaterialIcons-Regular.otf');
      if (!f.existsSync()) continue;
      final loader = FontLoader('MaterialIcons');
      loader.addFont(
          Future.value(ByteData.sublistView(await f.readAsBytes())));
      await loader.load();
      break;
    }
  });

  void desktop(WidgetTester tester) {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('builder Step 7 — action bar with Preview/Print',
      (tester) async {
    desktop(tester);
    final fake = _GoldenFake();
    await tester.pumpWidget(_host(AdminQuotationBuilder(
      viewer: _staff,
      header: _header,
      adapter: fake,
    )));
    await tester.pumpAndSettle();
    // One priced visa line so the wizard is ready.
    await tester.ensureVisible(find.text('Visas'));
    await tester.tap(find.text('Visas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Adult line'));
    await tester.pumpAndSettle();
    final type = find.byWidgetPredicate(
      (w) =>
          w is TextFormField &&
          (w.key as ValueKey<String>?)?.value.startsWith('visa-') == true &&
          (w.key as ValueKey<String>?)?.value.endsWith('-type') == true,
    );
    final pax = find.byWidgetPredicate(
      (w) =>
          w is TextFormField &&
          (w.key as ValueKey<String>?)?.value.endsWith('-pax') == true,
    );
    final rate = find.byWidgetPredicate(
      (w) =>
          w is TextFormField &&
          (w.key as ValueKey<String>?)?.value.endsWith('-rate') == true,
    );
    await tester.enterText(type, 'Umrah Visa');
    await tester.enterText(pax, '2');
    await tester.enterText(rate, '100');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Payments & review'));
    await tester.tap(find.text('Payments & review'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AdminQuotationBuilder),
      matchesGoldenFile('goldens/phase1-builder-step7.png'),
    );
  });

  testWidgets('quotation list — loading skeleton', (tester) async {
    desktop(tester);
    final fake = _GoldenFake()..listGate = Completer<List<QuotationRow>>();
    await tester.pumpWidget(_host(AdminQuotationList(
      viewer: _staff,
      adapter: fake,
    )));
    await tester.pump(const Duration(milliseconds: 350));
    await expectLater(
      find.byType(AdminQuotationList),
      matchesGoldenFile('goldens/phase1-list-skeleton.png'),
    );
    fake.listGate!.complete(const <QuotationRow>[]);
    await tester.pumpAndSettle();
  });

  testWidgets('quotation list — rows with PDF actions', (tester) async {
    desktop(tester);
    final fake = _GoldenFake()
      ..rows = [
        QuotationRow(
          number: 'MFLY-UMR-2026-0353',
          customer: 'TEST WALKTHROUGH 2',
          type: QuotationType.umrahFullPackage,
          clientType: QuotationClientType.b2c,
          totalPax: 2,
          status: QuotationStatus.confirmed,
          netTotalPkr: 336105,
          date: DateTime(2026, 11, 28),
          preparedBy: 'Test User',
          pdfUrl: 'https://drive.example/0353.pdf',
        ),
        QuotationRow(
          number: 'MFLY-UMR-2026-0352',
          customer: 'TEST WALKTHROUGH',
          type: QuotationType.umrahFullPackage,
          clientType: QuotationClientType.b2c,
          totalPax: 2,
          status: QuotationStatus.draft,
          netTotalPkr: 373450,
          date: DateTime(2026, 11, 28),
          preparedBy: 'Test User',
        ),
      ];
    await tester.pumpWidget(_host(AdminQuotationList(
      viewer: _staff,
      adapter: fake,
    )));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AdminQuotationList),
      matchesGoldenFile('goldens/phase1-list-rows.png'),
    );
  });

  testWidgets('vouchers tab', (tester) async {
    desktop(tester);
    final fake = _GoldenFake();
    await tester.pumpWidget(_host(AdminQuotationBookings(
      viewer: _staff,
      adapter: fake,
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('VOUCHERS'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AdminQuotationBookings),
      matchesGoldenFile('goldens/phase1-vouchers-tab.png'),
    );
  });

  testWidgets('stored-PDF actions panel — Preview/Print first',
      (tester) async {
    desktop(tester);
    await tester.pumpWidget(_host(const Padding(
      padding: EdgeInsets.all(24),
      child: QuotationPdfActions(
        number: 'MFLY-UMR-2026-0353',
        customer: 'TEST WALKTHROUGH 2',
        pdfUrl: 'https://drive.example/0353.pdf',
      ),
    )));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(QuotationPdfActions),
      matchesGoldenFile('goldens/phase1-pdf-actions-panel.png'),
    );
  });

  test('numberless voucher preview PDF carries the PREVIEW band', () async {
    final doc = VoucherDocument.issue(
      theme: DocumentTheme.premium,
      company: const DocumentCompany(),
      voucherNo: '',
      scope: VoucherScope.full,
      customer: 'Test Customer',
      adults: 2,
      children: 0,
      infants: 0,
      takeOff: DateTime(2026, 12, 1),
      returnDate: DateTime(2026, 12, 15),
      preparedBy: 'Test User',
      sections: const [
        DocumentSection(
          number: '01',
          kicker: 'ACCOMMODATION',
          title: 'Hotels',
          columns: ['Hotel', 'Stay'],
          lines: [
            DocumentLine(
              title: 'Test Hotel Makkah',
              subtitle: '5 nights',
              columns: ['Test Hotel Makkah', '5 nights'],
            ),
          ],
        ),
        DocumentSection(
          number: '02',
          kicker: 'VISA',
          title: 'Visas',
          columns: ['Visa', 'Travellers'],
          lines: [
            DocumentLine(
              title: 'Umrah Visa',
              subtitle: '2 travellers',
              columns: ['Umrah Visa', '2'],
            ),
          ],
        ),
      ],
    );
    expect(doc.isPreview, isTrue);
    final bytes = await renderVoucherPdf(doc);
    final dir = Directory('../phase1-screenshots')..createSync(recursive: true);
    File('${dir.path}/preview-voucher.pdf').writeAsBytesSync(bytes);
    // ignore: avoid_print
    print('preview voucher PDF written: ${bytes.length} bytes');
  });
}
