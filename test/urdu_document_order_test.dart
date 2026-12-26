/// Word order of Urdu lines on the quotation and voucher PDFs.
///
/// Urdu is read from the right; the pdf package draws from the left. The
/// documents used to shape each word and leave the words in typing
/// order, so every sentence read backwards word by word. These tests pin
/// the order down without eyes:
///
///  * every line of test/fixtures/urdu_visual_order.json — every Urdu
///    label of the documents, the sample terms, and mixed lines — is
///    compared with an independent implementation of the Unicode
///    bidirectional algorithm (python-bidi; the fixture's first entry
///    says how it was made). Where the documents differ ON PURPOSE the
///    line is listed below with the reason;
///  * the special cases one by one;
///  * shaping twice does not turn the words back;
///  * English is untouched;
///  * a paragraph that runs over several lines starts each line at the
///    right, first words on the first line;
///  * the real documents, built with the real fonts and read back word
///    by word: every kind of place where Urdu can wrap, and the lines
///    built from several parts, read in the typed order from the right.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_pdf.dart';
import 'package:mavensfly/features/admin/quotation/document/document_pdf_fonts.dart';
import 'package:mavensfly/features/admin/quotation/document/document_samples.dart';
import 'package:mavensfly/features/admin/quotation/document/document_strings.dart';
import 'package:mavensfly/features/admin/quotation/document/quotation_summary.dart';
import 'package:mavensfly/features/admin/quotation/document/voucher_pdf.dart';
import 'package:pdf/pdf.dart';
// The reshaper the documents use (see document_strings.dart).
// ignore: implementation_imports
import 'package:pdf/src/pdf/font/arabic.dart' as arabic;
// A page's drawing commands, read back by the document tests below.
// ignore: implementation_imports
import 'package:pdf/src/pdf/obj/object_stream.dart';
import 'package:pdf/widgets.dart' as pw;

const _band = 'پیش نظارہ — یہ واؤچر جاری نہیں ہوا';

/// PKR 1,250,000 shared by five, at 76 to the riyal.
final _five =
    QuotationSummary.of(netPkr: 1250000, roe: 76, sharedBy: 5);

/// The reference orders the characters but leaves bracket mirroring to
/// the renderer. Folding each mirror pair to one character compares the
/// ORDER alone; the direction of the brackets has its own test below.
String _fold(String s) => s
    .replaceAll(')', '(')
    .replaceAll(']', '[')
    .replaceAll('}', '{')
    .replaceAll('>', '<')
    .replaceAll('»', '«');

/// Words of a drawn line, left to right.
List<String> _words(String drawn) => drawn.split(' ');

/// A drawn line "looks balanced" when, read left to right like any
/// printed line, every bracket that opens to the right comes before the
/// one that closes it: "(ںیم لایر)" does, ")ںیم لایر(" does not.
bool _looksBalanced(String drawn) {
  var depth = 0;
  for (final c in drawn.split('')) {
    if ('([{'.contains(c)) depth++;
    if (')]}'.contains(c) && --depth < 0) return false;
  }
  return depth == 0;
}

/// Lines where the documents print something else than the reference,
/// on purpose. Each was rendered and looked at (see the stream notes):
/// the reference gives what a web browser shows for Arabic text, which
/// is not what a Pakistani reader expects on a printed document.
const _printedOnPurpose = <String, (List<String>, String)>{
  'واٹس ایپ +92 325 7359610 پر بک کریں۔': (
    ['۔ںیرک', 'کب', 'رپ', '+92', '325', '7359610', 'پیا', 'سٹاو'],
    'a phone number stays whole: the reference prints 7359610 325 92+',
  ),
  'قیمتیں اندازاً ہیں — ہماری ٹیم سفر کی تاریخوں، ہوٹل کی دستیابی اور '
      'گروپ کے سائز کے حساب سے حتمی کرے گی۔ ہماری ویب سائٹ یا واٹس ایپ '
      '+92 325 7359610 پر بک کریں۔': (
    [
      '۔ںیرک', 'کب', 'رپ', '+92', '325', '7359610', 'پیا', 'سٹاو', 'ای',
      'ٹئاس', 'بیو', 'یرامہ', '۔یگ', 'ےرک', 'یمتح', 'ےس', 'باسح', 'ےک',
      'زئاس', 'ےک', 'پورگ', 'روا', 'یبایتسد', 'یک', 'لٹوہ', '،ںوخیرات',
      'یک', 'رفس', 'میٹ', 'یرامہ', '—', 'ںیہ', 'ًازادنا', 'ںیتمیق',
    ],
    'the same phone number inside the long default terms',
  ),
  'رابطہ: 0325-7359610': (
    ['0325-7359610', ':ہطبار'],
    'a dash-joined number stays whole: the reference prints 7359610-0325',
  ),
  'فون 042-35761234 یا 0300 1234567': (
    ['0300', '1234567', 'ای', '042-35761234', 'نوف'],
    'both phone numbers stay whole',
  ),
  'رعایت 10%': (
    ['10%', 'تیاعر'],
    'the percent sign stays after the number: the reference prints %10',
  ),
  'چیک اِن 4:00 PM اور چیک آؤٹ 12:00 PM': (
    ['12:00', 'PM', 'ٹؤآ', 'کیچ', 'روا', '4:00', 'PM', 'نِا', 'کیچ'],
    'a number stays with the Latin word after it: the reference prints '
        'PM 4:00',
  ),
  '5 Star ہوٹل': (
    ['لٹوہ', '5', 'Star'],
    'a number stays with the Latin word after it: the reference prints '
        'Star 5',
  ),
  '5-star ہوٹل': (
    ['لٹوہ', '5-star'],
    'a Latin word with a number joined to it stays whole: the reference '
        'prints star-5',
  ),
};

final List<Map<String, dynamic>> _fixture = ((jsonDecode(
            File('test/fixtures/urdu_visual_order.json').readAsStringSync())
        as Map<String, dynamic>)['lines'] as List)
    .cast<Map<String, dynamic>>();

/// One word as a page draws it: where its left end sits, and its
/// characters in drawing order.
class _Drawn {
  _Drawn(this.page, this.x, this.y, this.text);
  final int page;
  final double x;
  final double y;
  final String text;
}

/// Builds the pages of [doc] and reads back every word they draw.
///
/// The pdf package draws each word of a Text on its own ("x y Td
/// [<glyphs>]TJ"), as an index into the font's own character list. So
/// the words, their places and their characters can be read back from
/// the drawing commands without any outside tool.
Future<List<_Drawn>> _drawnWords(pw.Document doc) async {
  await doc.save();
  final chars = <String, List<int>>{
    for (final f in doc.document.fonts)
      if (f is PdfTtfFont) f.name: f.unicodeCMap.cmap,
  };
  final out = <_Drawn>[];
  final pages = doc.document.pdfPageList.pages;
  // In stream order: save (q), restore (Q), a transform (cm), or one
  // drawn word (BT ... ET). The transforms matter: the rotated sample
  // watermark is drawn in its own coordinates, and only the transform
  // puts it where it really is on the page.
  final op = RegExp(r'(?<=^|\s)([qQ])(?=\s)|((?:\S+ ){6})cm(?=\s)|'
      r'BT (.*?) ET',
      dotAll: true);
  final font = RegExp(r'(/F\d+) \S+ Tf');
  final word = RegExp(r'(\S+) (\S+) Td \[<([0-9A-Fa-f]*)>\]TJ');
  for (var p = 0; p < pages.length; p++) {
    for (final content in pages[p].contents) {
      if (content is! PdfObjectStream) continue;
      final ops = latin1.decode(content.buf.output());
      var ctm = [1.0, 0.0, 0.0, 1.0, 0.0, 0.0];
      final saved = <List<double>>[];
      for (final m in op.allMatches(ops)) {
        if (m.group(1) == 'q') {
          saved.add(ctm);
        } else if (m.group(1) == 'Q') {
          ctm = saved.removeLast();
        } else if (m.group(2) != null) {
          final n = m.group(2)!.trim().split(' ').map(double.parse).toList();
          // The new transform applies first, then the current one.
          ctm = [
            n[0] * ctm[0] + n[1] * ctm[2],
            n[0] * ctm[1] + n[1] * ctm[3],
            n[2] * ctm[0] + n[3] * ctm[2],
            n[2] * ctm[1] + n[3] * ctm[3],
            n[4] * ctm[0] + n[5] * ctm[2] + ctm[4],
            n[4] * ctm[1] + n[5] * ctm[3] + ctm[5],
          ];
        } else {
          final f = font.firstMatch(m.group(3)!);
          final w = word.firstMatch(m.group(3)!);
          final list = f == null ? null : chars[f.group(1)];
          if (w == null || list == null) continue;
          final x = double.parse(w.group(1)!);
          final y = double.parse(w.group(2)!);
          final hex = w.group(3)!;
          out.add(_Drawn(
            p,
            x * ctm[0] + y * ctm[2] + ctm[4],
            x * ctm[1] + y * ctm[3] + ctm[5],
            String.fromCharCodes([
              for (var i = 0; i + 4 <= hex.length; i += 4)
                list[int.parse(hex.substring(i, i + 4), radix: 16)],
            ]),
          ));
        }
      }
    }
  }
  return out;
}

/// The words of one printed line in the order a reader meets them:
/// from the right.
List<String> _readLine(List<_Drawn> all, _Drawn anyWordOfIt) {
  final line = all
      .where((w) => w.page == anyWordOfIt.page && w.y == anyWordOfIt.y)
      .toList()
    ..sort((a, b) => b.x.compareTo(a.x));
  return [for (final w in line) w.text];
}

/// How one typed word looks once drawn.
String _drawnWord(String typed) => urduDrawOrder(typed, shape: arabic.convert);

/// Checks that the typed Urdu paragraph [typed] reads, on the page, from
/// the top line down and each line from the right, in the order it was
/// typed — and that it really ran over more than one line, so that a
/// call site printing it as one reversed string would fail here.
///
/// Common words ("کے", "میں") turn up elsewhere on the page, so only the
/// words drawn exactly once in the whole document are followed; the
/// first typed word must be one of them.
void _expectParagraph(List<_Drawn> all, String typed, String where) {
  final expected = [
    for (final w in typed.split(' '))
      if (isTypedUrdu(w)) _drawnWord(w),
  ];
  final onPage = <String, int>{};
  for (final w in all) {
    onPage[w.text] = (onPage[w.text] ?? 0) + 1;
  }
  final inText = <String, int>{};
  for (final w in expected) {
    inText[w] = (inText[w] ?? 0) + 1;
  }
  final unique = [
    for (final w in expected)
      if (onPage[w] == 1 && inText[w] == 1) w,
  ];
  expect(unique, isNotEmpty, reason: '$where: none of its words is drawn');
  expect(unique.first, expected.first,
      reason: '$where: its first word must be drawn, once');
  expect(unique.length, greaterThanOrEqualTo(5), reason: where);

  final drawn = all.where((w) => unique.contains(w.text)).toList()
    ..sort((a, b) => a.page != b.page
        ? a.page - b.page
        : a.y != b.y
            ? b.y.compareTo(a.y) // top line first (y grows upwards)
            : b.x.compareTo(a.x)); // then from the right
  expect([for (final w in drawn) w.text], unique,
      reason: '$where: read from the right, line by line, it must be the '
          'typed order');
  expect({for (final w in drawn) '${w.page}/${w.y}'}.length, greaterThan(1),
      reason: '$where: the test text must run over more than one line');
}

// Long texts for every kind of place where Urdu can wrap. Each starts
// with a word found nowhere else on the documents.
const _longName = 'محمد عبدالرحمن صدیقی ولد حاجی عبدالغفور خان';
const _longTerm = 'بالفرض منسوخی کی صورت میں ایئرلائن، ہوٹل اور سفارتخانے کی پالیسی '
    'کے مطابق کٹوتی ہوگی اور باقی رقم پندرہ دن کے اندر واپس کی جائے گی '
    'جبکہ بینک چارجز مسافر خود اٹھائیں۔';
const _longIncluded = 'آرام دہ رہائش مدینہ منورہ میں مسجد نبوی کے قریب چار '
    'راتیں اور مکہ مکرمہ میں حرم کے قریب تین راتیں بمعہ ناشتہ';
const _longExcluded = 'بالخصوص ذاتی نوعیت کے تمام اخراجات مثلاً لانڈری، ٹیلیفون، منی '
    'بار اور اضافی سامان کے چارجز اس پیکج میں شامل نہیں';
const _longTitle = 'شاندار ہوٹل جو حرم کے بالکل سامنے واقع ہے اور جس کے '
    'کمروں سے کعبہ شریف کا نظارہ ہوتا ہے';
const _longNote = 'گزارش ہے کہ ادائیگی بینک ٹرانسفر، جاز کیش یا ایزی پیسہ سے '
    'کی جائے اور اکاؤنٹ کی تفصیل درخواست پر دی جائے گی؛ بکنگ صرف ایڈوانس '
    'موصول ہونے کے بعد پکی ہوگی اور باقی رقم روانگی سے کم از کم پندرہ دن '
    'پہلے ادا کرنی ہوگی، ورنہ نشستیں اور کمرے کسی پیشگی اطلاع کے بغیر '
    'منسوخ کیے جا سکتے ہیں اور اس سلسلے میں کمپنی کسی نقصان کی ذمہ دار '
    'نہیں ہوگی۔';

/// The Urdu sample quotation with the long texts above in place.
QuotationDocument _longQuotation(QuotationDocument d) => QuotationDocument(
      theme: d.theme,
      language: d.language,
      company: const DocumentCompany(paymentNote: _longNote),
      isSample: d.isSample,
      quotationNo: d.quotationNo,
      clientType: d.clientType,
      status: d.status,
      documentTitle: d.documentTitle,
      customer: _longName,
      contact: d.contact,
      whatsapp: d.whatsapp,
      email: d.email,
      nationality: d.nationality,
      city: d.city,
      adults: d.adults,
      children: d.children,
      infants: d.infants,
      takeOff: d.takeOff,
      returnDate: d.returnDate,
      preparedBy: d.preparedBy,
      generatedDate: d.generatedDate,
      validUntil: d.validUntil,
      remarks: d.remarks,
      agentOrAgency: d.agentOrAgency,
      agentCode: d.agentCode,
      quotationType: d.quotationType,
      sections: [
        for (var n = 0; n < d.sections.length; n++)
          _withTitle(d.sections[n], n == 0 ? _longTitle : null),
      ],
      pricing: d.pricing,
      terms: [_longTerm, ...d.terms],
      included: [_longIncluded, ...d.included],
      excluded: [_longExcluded, ...d.excluded],
      journeyTitle: d.journeyTitle,
      journeyRoute: d.journeyRoute,
    );

/// [s] with its first line titled [title] (left as it is when null).
DocumentSection _withTitle(DocumentSection s, String? title) =>
    DocumentSection(
      number: s.number,
      kicker: s.kicker,
      title: s.title,
      columns: s.columns,
      lines: [
        for (var i = 0; i < s.lines.length; i++)
          DocumentLine(
            title: i == 0 && title != null ? title : s.lines[i].title,
            subtitle: s.lines[i].subtitle,
            detail: s.lines[i].detail,
            columns: s.lines[i].columns,
            amountSar: s.lines[i].amountSar,
            rateLabel: s.lines[i].rateLabel,
            amountNote: s.lines[i].amountNote,
          ),
      ],
      subtotalSar: s.subtotalSar,
      subtotalLabel: s.subtotalLabel,
      footnotes: s.footnotes,
    );

/// The Urdu sample voucher with a long customer (or preparer) name and
/// a long first line title.
VoucherDocument _longVoucher(VoucherDocument d,
        {String? customer, String? preparedBy}) =>
    VoucherDocument.issue(
      theme: d.theme,
      language: d.language,
      company: d.company,
      voucherNo: d.voucherNo,
      scope: d.scope,
      customer: customer ?? d.customer,
      adults: d.adults,
      children: d.children,
      infants: d.infants,
      takeOff: d.takeOff,
      returnDate: d.returnDate,
      preparedBy: preparedBy ?? d.preparedBy,
      generatedDate: d.generatedDate,
      sections: [
        for (var n = 0; n < d.sections.length; n++)
          _withTitle(d.sections[n], n == 0 ? _longTitle : null),
      ],
    );

void main() {
  final ur = DocStrings(DocumentLanguage.urdu);
  final en = DocStrings(DocumentLanguage.english);

  group('against the reference (test/fixtures/urdu_visual_order.json)', () {
    test('the fixture holds every label, the sample terms and 40+ mixed lines',
        () {
      int from(String source) =>
          _fixture.where((e) => e['source'] == source).length;
      expect(from('document_strings.dart'), greaterThan(200));
      expect(from('document_samples.dart'), greaterThan(10));
      expect(
          _fixture
              .where((e) => (e['source'] as String).startsWith('mixed line'))
              .length,
          greaterThanOrEqualTo(40));
    });

    test('every typed Urdu line is drawn in the reference order', () {
      final wrong = <String>[];
      var compared = 0;
      for (final e in _fixture) {
        final logical = e['logical'] as String;
        if (!isTypedUrdu(logical)) continue; // next test
        if (_printedOnPurpose.containsKey(logical)) continue; // test after
        compared++;
        final reference = (e['reference'] as List).cast<String>();
        final drawn = _words(urduDrawOrder(logical));
        if (_fold(drawn.join(' ')) != _fold(reference.join(' '))) {
          wrong.add('$logical\n  reference: $reference\n  drawn:     $drawn');
        }
      }
      expect(wrong, isEmpty, reason: wrong.join('\n'));
      expect(compared, greaterThan(280));
    });

    test('a line with no Urdu letter is left exactly as typed', () {
      final plain = _fixture
          .map((e) => e['logical'] as String)
          .where((l) => !isTypedUrdu(l))
          .toList();
      expect(plain, containsAll(['Test Customer', '0300 0000000', '15,400']));
      for (final line in plain) {
        expect(urduDrawOrder(line), line);
        expect(urduDrawOrder(line, shape: arabic.convert), line);
        expect(ur.rs(line), line);
      }
    });

    test('the lines printed differently on purpose: as listed, and still '
        'different from the reference', () {
      for (final entry in _printedOnPurpose.entries) {
        final e = _fixture.firstWhere((e) => e['logical'] == entry.key,
            orElse: () => fail('not in the fixture: ${entry.key}'));
        final drawn = _words(urduDrawOrder(entry.key));
        expect(drawn, entry.value.$1, reason: entry.value.$2);
        expect(_fold(drawn.join(' ')),
            isNot(_fold((e['reference'] as List).join(' '))),
            reason: 'now agrees with the reference: take it off the list');
      }
    });

    test('brackets open and close the right way round on every line', () {
      for (final e in _fixture) {
        final logical = e['logical'] as String;
        if (!_looksBalanced(logical)) continue;
        expect(_looksBalanced(urduDrawOrder(logical)), isTrue,
            reason: '$logical › ${urduDrawOrder(logical)}');
      }
    });
  });

  group('the rule, case by case', () {
    test('no Arabic-script letter: untouched', () {
      expect(urduDrawOrder('Test Customer'), 'Test Customer');
      expect(urduDrawOrder('MFLY-UMR-2026-0312'), 'MFLY-UMR-2026-0312');
      expect(urduDrawOrder('16 - 20 Jan 2027'), '16 - 20 Jan 2027');
      expect(ur.rs('Test Customer'), 'Test Customer');
      expect(ur.rsAuto('Test Customer'), 'Test Customer');
      expect(ur.pick('x', 'MavensFLY Travel & Tours · Lahore, Pakistan'),
          'MavensFLY Travel & Tours · Lahore, Pakistan');
    });

    test('Urdu words reverse their order', () {
      expect(_words(urduDrawOrder('تیار کردہ')), ['ہدرک', 'رایت']);
      expect(_words(urduDrawOrder(_band)),
          ['اوہ', 'ںیہن', 'یراج', 'رچؤاو', 'ہی', '—', 'ہراظن', 'شیپ']);
    });

    test('a run of Latin words stays one readable block', () {
      expect(urduDrawOrder('MavensFLY Travel & Tours کا شکریہ'),
          'ہیرکش اک MavensFLY Travel & Tours');
      expect(urduDrawOrder('ہوٹل Swissotel Al Maqam میں 5 راتیں'),
          'ںیتار 5 ںیم Swissotel Al Maqam لٹوہ');
      expect(urduDrawOrder('پرواز SV 734 · 16 Jan 2027 · 2 مسافر'),
          'رفاسم SV 734 · 16 Jan 2027 · 2 زاورپ');
    });

    test('a dash, dot, bullet, colon or slash between Urdu words follows '
        'the Urdu order', () {
      expect(urduDrawOrder('عمرہ • ویزے'), 'ےزیو • ہرمع');
      expect(urduDrawOrder('مدینہ · مکہ'), 'ہکم · ہنیدم');
      expect(urduDrawOrder('بڑے / بچے'), 'ےچب / ےڑب');
      expect(urduDrawOrder('نمونہ — اصل'), 'لصا — ہنومن');
      expect(urduDrawOrder('کسٹمر: محمد'), 'دمحم :رمٹسک');
      // An Urdu comma and full stop end up on the LEFT of their word.
      expect(urduDrawOrder('ایئرلائن، ہوٹل'), 'لٹوہ ،نئالرئیا');
      expect(urduDrawOrder('شکریہ۔'), '۔ہیرکش');
    });

    test('the same marks between Latin words stay inside the block', () {
      expect(urduDrawOrder('کمپنی MavensFLY · Lahore / Pakistan ہے'),
          'ےہ MavensFLY · Lahore / Pakistan ینپمک');
    });

    test('brackets and quotes still open and close the right way', () {
      expect(urduDrawOrder('تمام سروسز (ریال میں)'), '(ںیم لایر) زسورس مامت');
      expect(urduDrawOrder('(10,727.14 ریال کے برابر)'),
          '(ربارب ےک لایر 10,727.14)');
      expect(urduDrawOrder('رعایت (PKR Amount)'), '(PKR Amount) تیاعر');
      expect(urduDrawOrder('کمرہ [2]'), '[2] ہرمک');
      expect(urduDrawOrder('ہوٹل "Swissotel" مکہ'), 'ہکم "Swissotel" لٹوہ');
      expect(urduDrawOrder('لاہور -> جدہ'), 'ہدج <- روہال');
      // The shaped form has the same brackets in the same places.
      final shaped = ur.rs('تمام سروسز (ریال میں)');
      expect(shaped.startsWith('('), isTrue);
      expect(shaped.contains(') '), isTrue);
    });

    test('numbers keep their unit, and stay whole and readable', () {
      expect(urduDrawOrder('15,400 روپے'), 'ےپور 15,400');
      expect(urduDrawOrder('2 بڑے'), 'ےڑب 2');
      expect(urduDrawOrder('5 راتیں'), 'ںیتار 5');
      expect(urduDrawOrder('10 دسمبر 2026'), '2026 ربمسد 10');
      // A range: the first date is at the right, where reading starts.
      expect(urduDrawOrder('10 دسمبر 2026 – 15 دسمبر 2026'),
          '2026 ربمسد 15 – 2026 ربمسد 10');
      expect(urduDrawOrder('روانگی 16/01/2027'), '16/01/2027 یگناور');
      expect(urduDrawOrder('رابطہ 0325-7359610'), '0325-7359610 ہطبار');
      expect(urduDrawOrder('واٹس ایپ +92 325 7359610 پر'),
          'رپ +92 325 7359610 پیا سٹاو');
      expect(urduDrawOrder('ایکسچینج ریٹ: 1 ریال = 76 روپے'),
          'ےپور 76 = لایر 1 :ٹیر جنیچسکیا');
      expect(urduDrawOrder('- 680 روپے'), 'ےپور 680 -');
    });

    test('spaces, an empty string, a single word', () {
      expect(urduDrawOrder(''), '');
      expect(urduDrawOrder('مکہ'), 'ہکم');
      expect(urduDrawOrder('دو  راتیں'), 'ںیتار  ود');
      expect(urduDrawOrder(' مکہ '), ' ہکم ');
      expect(ur.rs(''), '');
    });

    test('line breaks: each line on its own, the lines keep their order', () {
      final shaped = ur.rs('پہلی سطر\nدوسری سطر');
      expect(shaped.split('\n'), [ur.rs('پہلی سطر'), ur.rs('دوسری سطر')]);
      expect(shaped.split('\n').first.split(' ').last,
          arabic.convert('پہلی'));
    });

    test('each Urdu word is shaped exactly as the reshaper shapes it', () {
      // Console Phase 1 band test (another file) expects exactly this.
      expect(ur.previewBandText.split(' ').reversed.toList(),
          arabic.convert(_band).split(' '));
      expect(ur.preparedBy.split(' ').reversed.toList(),
          arabic.convert('تیار کردہ').split(' '));
    });
  });

  group('shaping twice', () {
    test('a shaped line is not typed Urdu any more', () {
      expect(isTypedUrdu(_band), isTrue);
      expect(isTypedUrdu(ur.rs(_band)), isFalse);
      expect(isTypedUrdu('Test Customer'), isFalse);
      expect(isTypedUrdu('15,400'), isFalse);
    });

    test('every fixture line: a second and third pass change nothing', () {
      for (final e in _fixture) {
        final logical = e['logical'] as String;
        final l = DocStrings(DocumentLanguage.urdu);
        final once = l.rs(logical);
        expect(l.rs(once), once, reason: logical);
        expect(l.rsAuto(once), once, reason: logical);
        expect(l.pick('x', once), once, reason: logical);
        expect(l.rs(l.rs(once)), once, reason: logical);
      }
    });

    test('the function alone: any line with a joined letter comes back '
        'unchanged', () {
      var checked = 0;
      for (final e in _fixture) {
        final logical = e['logical'] as String;
        final once = urduDrawOrder(logical, shape: arabic.convert);
        if (isTypedUrdu(once)) continue; // no joined letter: next test
        checked++;
        expect(urduDrawOrder(once, shape: arabic.convert), once,
            reason: logical);
      }
      expect(checked, greaterThan(280));
    });

    test('the blind spot: a word whose letters join nothing looks typed '
        'after shaping, so DocStrings remembers what it shaped', () {
      // alef, waw, reh: none joins the next letter, so the reshaper
      // leaves the plain letters. Nothing in the string says "shaped".
      final once = urduDrawOrder('اور', shape: arabic.convert);
      expect(once, 'روا');
      expect(isTypedUrdu(once), isTrue);
      final l = DocStrings(DocumentLanguage.urdu);
      expect(l.rs(l.rs('اور')), 'روا');
      expect(l.rsAuto(l.pick('and', 'اور')), 'روا');
    });

    test('the document strings that used to be shaped twice', () {
      const adults = 2, children = 1, infants = 1;
      expect(ur.paxLine(adults, children, infants),
          ur.rs('2 بڑے / 1 بچے / 1 شیر خوار (4 مسافر)'));
      expect(ur.paxBadge(adults, children, 0), ur.rs('2 بڑے · 1 بچہ'));
      expect(ur.dateRange(DateTime(2027, 1, 16), DateTime(2027, 1, 23)),
          ur.rs('16 جنوری 2027 – 23 جنوری 2027'));
      expect(ur.printedLabel(DateTime(2027, 1, 16)),
          ur.rs('پرنٹ کی تاریخ: 16 جنوری 2027'));
      expect(ur.discountLine(ur.discountTypeLabel(DiscountType.pkrAmount)),
          ur.rs('رعایت (روپے میں رقم)'));
      expect(
          ur.whatYouPay(
              ur.moneyPkr(918000), ur.moneyPkr(0), ur.moneyPkr(918000)),
          ur.rs('آپ کو کل 918,000 روپے دینے ہیں — بکنگ پکی کرنے کے لیے '
              '0 روپے ابھی، 918,000 روپے بعد میں۔'));
      // The Summary: the names of its bars and the rate under them.
      expect(ur.summary, ur.rs('خلاصہ'));
      expect([
        for (final f in SummaryFigure.values) ur.summaryLabelText(_five, f),
      ], [
        'کل رقم',
        'فی شخص رقم (5 مسافر)',
        'کل رقم ریال میں',
        'فی شخص رقم ریال میں',
      ]);
      expect(
          ur.summaryLabelText(
              QuotationSummary.of(
                  netPkr: 154000,
                  roe: 77,
                  sharedBy: 2,
                  infantsNotCounted: true),
              SummaryFigure.perPerson),
          'فی شخص رقم (2 مسافر، شیر خوار شامل نہیں)');
      // Rooms of different sizes: the share of one person is an average.
      final average = QuotationSummary.of(
          netPkr: 1250000, roe: 76, sharedBy: 5, average: true);
      expect([
        for (final f in SummaryFigure.values) ur.summaryLabelText(average, f),
      ], [
        'کل رقم',
        'فی شخص اوسط رقم (5 مسافر)',
        'کل رقم ریال میں',
        'فی شخص اوسط رقم ریال میں',
      ]);
      expect([
        for (final f in SummaryFigure.values) ur.summaryAmount(_five, f),
      ], [
        ur.rs('1,250,000 روپے'),
        ur.rs('250,000 روپے'),
        ur.rs('16,447 ریال'),
        ur.rs('3,289 ریال'),
      ]);
      expect(ur.summaryRate(76.35),
          ur.rs('ایکسچینج ریٹ: 1 ریال = 76.35 روپے'));
      expect(ur.contactLine('03115166057', '03700752804'),
          ur.rs('عمرہ مینیجر 03115166057 · عمرہ سپورٹ 03700752804'));
      expect(ur.moneySar(1080), ur.rs('1,080.00 ریال'));
      expect(ur.moneySarText(1080), '1,080.00 ریال');
    });

    test('seq sets ready parts in reading order', () {
      expect(en.seq(['A', '·', 'B']), 'A · B');
      expect(ur.seq(['A', '·', 'B']), 'B · A');
      expect(en.seq(['LABEL', 'SAR 5,460'], gap: '   '), 'LABEL   SAR 5,460');
      // Label first for the reader = label at the right in Urdu.
      expect(ur.seq([ur.subtotal, '·', ur.moneySar(5460)]),
          ur.rs('ذیلی مجموعہ · 5,460.00 ریال'));
    });
  });

  group('English is untouched', () {
    test('pick, rs, rsAuto and the composed strings', () {
      expect(en.pick('PREVIEW — NOT ISSUED', _band), 'PREVIEW — NOT ISSUED');
      expect(en.rs(_band), _band);
      expect(en.rsAuto(_band), _band);
      expect(en.previewBandText, 'PREVIEW — NOT ISSUED');
      expect(en.paxLine(2, 1, 0), '2 A / 1 C / 0 I (3 travellers)');
      expect(en.paxLineText(2, 1, 0), '2 A / 1 C / 0 I (3 travellers)');
      expect(en.paxBadge(2, 1, 1), '2 ADULTS · 1 CHILD · 1 INFANT');
      expect(en.paxBadge(2, 0, 0), '2 ADULTS');
      expect(en.dateRange(DateTime(2027, 1, 16), DateTime(2027, 1, 23)),
          '16 Jan 2027 – 23 Jan 2027');
      expect(en.dateRange(null, DateTime(2027, 1, 23)), '—');
      expect(en.discountLine('PKR Amount'), 'Discount (PKR Amount)');
      expect(en.whatYouPay('PKR 918,000', 'PKR 0', 'PKR 918,000'),
          'You pay PKR 918,000 in total — PKR 0 now to confirm, '
          'PKR 918,000 later.');
      expect(en.summary, 'Summary');
      expect([
        for (final f in SummaryFigure.values)
          '${en.summaryLabelText(_five, f)}: ${en.summaryAmount(_five, f)}',
      ], [
        for (final (label, amount) in _five.bars) '$label: $amount',
      ]);
      expect(en.summaryRate(76), 'Exchange rate: 1 SAR = PKR 76');
      expect(en.contactLine('0311', '0370'),
          'Umrah Manager 0311 · Umrah Support 0370');
      expect(en.printedLabel(DateTime(2027, 1, 16)), 'printed 16 Jan 2027');
      expect(en.moneySar(1080), 'SAR 1,080.00');
      expect(en.moneySarText(1080), 'SAR 1,080.00');
    });

    test('para is the plain Text it was', () {
      final style = en.h(8, PdfColors.black);
      final w = en.para('Booking is confirmed only after the advance.',
          style: style, textAlign: pw.TextAlign.left);
      expect(w, isA<pw.Text>());
      expect((w as pw.Text).text.toPlainText(),
          'Booking is confirmed only after the advance.');
      // An Urdu document with a Latin line: the plain Text as well.
      expect(ur.para('Sample remarks line.', style: ur.h(8, PdfColors.black)),
          isA<pw.Text>());
    });
  });

  group('a paragraph over more than one line', () {
    // One unit per character: wide enough for one line, or for three.
    bool Function(String) fitsIn(int width) => (line) => line.length <= width;

    test('one line: the first word is at the right, the last at the left',
        () {
      final lines = urduLines(_band, fitsIn(200));
      expect(lines, hasLength(1));
      expect(_words(lines.single).last, 'شیپ'); // پیش, typed first
      expect(_words(lines.single).first, 'اوہ'); // ہوا, typed last
    });

    test('three lines: the first words fill the first line', () {
      final lines = urduLines(_band, fitsIn(14));
      expect(lines, hasLength(3));
      // Rightmost word of the first line = first word typed.
      expect(_words(lines.first).last, 'شیپ');
      // Leftmost word of the last line = last word typed.
      expect(_words(lines.last).first, 'اوہ');
      // Read each line from the right, top to bottom: the sentence.
      final read = [
        for (final line in lines) ..._words(line).reversed,
      ].map((w) => String.fromCharCodes(w.runes.toList().reversed));
      expect(read.join(' '), _band);
      for (final line in lines) {
        expect(line.length, lessThanOrEqualTo(14));
      }
    });

    test('typed line breaks are kept, and a Latin block may break inside',
        () {
      expect(urduLines('پہلی سطر\nدوسری سطر', fitsIn(200)),
          ['رطس یلہپ', 'رطس یرسود']);
      final lines =
          urduLines('ہوٹل Swissotel Al Maqam میں قیام', fitsIn(18));
      expect(lines, ['Swissotel Al لٹوہ', 'مایق ںیم Maqam']);
    });

    test('a phone number typed with spaces is never cut in two', () {
      // Width 20 would take "+92" and "325" on the first line.
      final lines = urduLines('واٹس ایپ +92 325 7359610 پر', fitsIn(20));
      expect(lines, ['پیا سٹاو', 'رپ +92 325 7359610']);
    });

    test('on the page: real font, the real width of a terms column',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      await DocPdfFonts.init((name) async =>
          (await rootBundle.load('assets/pdf/$name')).buffer.asUint8List());
      expect(DocPdfFonts.ready, isTrue, reason: '${DocPdfFonts.initError}');

      final l = DocStrings(DocumentLanguage.urdu);
      final style = l.h(8, PdfColors.black, height: 1.35);
      final context = pw.Context(document: pw.Document().document);

      List<String> linesAt(String text, double width) {
        final widget = l.para(text, style: style, textAlign: pw.TextAlign.right);
        expect(widget, isA<pw.LayoutBuilder>());
        final built = (widget as pw.LayoutBuilder)
            .builder(context, pw.BoxConstraints(maxWidth: width));
        return (built as pw.Text).text.toPlainText().split('\n');
      }

      // The band on one line, then squeezed until it takes three.
      final one = linesAt(_band, 2000);
      expect(one, [l.rs(_band)]);
      expect(_words(one.single).last, arabic.convert('پیش'));
      expect(_words(one.single).first, arabic.convert('ہوا'));

      var width = 200.0;
      while (linesAt(_band, width).length < 3) {
        width -= 2;
      }
      final three = linesAt(_band, width);
      expect(three, hasLength(3));
      expect(_words(three.first).last, arabic.convert('پیش'));
      expect(_words(three.last).first, arabic.convert('ہوا'));

      // A sample term at the width of a premium terms column
      // (A4 595 - 2 x 20 margin - 18 gutter, halved, less the number).
      const term = 'یہ کوٹیشن اوپر درج تاریخ تک کارآمد ہے؛ میعاد ختم ہونے '
          'کے بعد قیمتیں تبدیل ہو سکتی ہیں۔';
      final wrapped = linesAt(term, 250);
      expect(wrapped.length, greaterThan(1));
      expect(_words(wrapped.first).last, arabic.convert('یہ'));
      expect(wrapped.last.startsWith('۔'), isTrue,
          reason: 'the full stop ends the paragraph: leftmost on the last line');
      // The same words as the single line, only broken differently.
      expect(
          [for (final line in wrapped) ..._words(line).reversed],
          _words(l.rs(term)).reversed.toList());

      // And it draws: one page, nothing thrown.
      final pdf = pw.Document()
        ..addPage(pw.Page(
            build: (_) => pw.SizedBox(
                width: 250,
                child: l.para(term,
                    style: style, textAlign: pw.TextAlign.right))));
      expect((await pdf.save()).length, greaterThan(1000));
    });
  });

  group('on the documents: every place where Urdu can wrap', () {
    // The pages themselves, built with the real fonts, and read back
    // word by word. A call site that went back to one reversed string
    // (pw.Text(l.rsAuto(...))) or glued shaped parts together again
    // fails here.
    const ur = DocumentLanguage.urdu;
    final l = DocStrings(ur);

    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      await DocPdfFonts.init((name) async =>
          (await rootBundle.load('assets/pdf/$name')).buffer.asUint8List());
      expect(DocPdfFonts.ready, isTrue, reason: '${DocPdfFonts.initError}');
    });

    test('a long name in a quarter-width meta cell (124 pt)', () {
      final style = l.h(9.5, PdfColors.black, bold: true);
      final widget = l.para(_longName, style: style);
      expect(widget, isA<pw.LayoutBuilder>());
      final built = (widget as pw.LayoutBuilder).builder(
          pw.Context(document: pw.Document().document),
          const pw.BoxConstraints(maxWidth: 124));
      final lines = (built as pw.Text).text.toPlainText().split('\n');
      expect(lines.length, greaterThan(1));
      expect(_words(lines.first).last, arabic.convert('محمد'));
      expect(_words(lines.last).first, arabic.convert('خان'));
    });

    test('premium quotation: name, terms, check lists, table, contact line',
        () async {
      final doc = _longQuotation(samplePremiumQuotation(language: ur));
      final all = await _drawnWords(buildQuotationDocument(doc));
      _expectParagraph(all, _longName, 'meta strip: prepared for');
      _expectParagraph(all, _longTerm, 'terms');
      _expectParagraph(all, _longIncluded, 'inclusions');
      _expectParagraph(all, _longExcluded, 'exclusions');
      _expectParagraph(all, _longTitle, 'service table: lead cell');

      // "عمرہ مینیجر 03115166057 · عمرہ سپورٹ 03700752804", wherever it
      // is printed: the label at the right, then its number.
      final phone = doc.company.managerPhone;
      final contact = all.where((w) => w.text == phone).toList();
      expect(contact, isNotEmpty);
      final typed = 'عمرہ مینیجر $phone · عمرہ سپورٹ '
          '${doc.company.supportPhone}';
      expect(l.rs(typed),
          l.contactLine(doc.company.managerPhone, doc.company.supportPhone));
      final reading = _words(_drawnWord(typed)).reversed.toList();
      for (final w in contact) {
        final line = _readLine(all, w);
        final at = line.indexOf(reading.first);
        expect(at, isNot(-1), reason: 'contact line: $line');
        expect(line.sublist(at, at + reading.length), reading);
      }

      // The number is printed in the header box and in every footer.
      final no = doc.quotationNo;
      expect(no, isNotEmpty);
      expect(all.where((w) => w.text == no).length, greaterThan(1));
    });

    test('simple quotation: customer grid, terms, payment note, table, '
        'footer', () async {
      final doc = _longQuotation(sampleSimpleQuotation(language: ur));
      final all = await _drawnWords(buildQuotationDocument(doc));
      _expectParagraph(all, _longName, 'customer grid');
      _expectParagraph(all, _longTerm, 'terms');
      _expectParagraph(all, _longNote, 'payment note');
      _expectParagraph(all, _longTitle, 'service table: lead cell');

      // Footer, on every page: "تیار کردہ <name> · کوٹیشن نمبر <no> ·
      // ..." — the label at the right.
      final footers = all
          .where((w) => w.text == doc.quotationNo)
          .map((w) => _readLine(all, w))
          .where((line) => line.contains(arabic.convert('تیار')))
          .toList();
      expect(footers, hasLength({for (final w in all) w.page}.length));
      for (final footer in footers) {
        expect(footer.take(2).toList(),
            [arabic.convert('تیار'), arabic.convert('کردہ')]);
      }
    });

    test('vouchers: name in the meta strip or the preparer cell, table, '
        'footer with its number', () async {
      const note = 'یہ بغیر قیمت کا سروس واؤچر ہے — اس پر کوئی رقم درج '
          'نہیں۔';
      expect(l.rs(note), l.voucherPriceFreeNote);
      final premium = _longVoucher(samplePremiumVoucher(language: ur),
          customer: _longName);
      final simple = _longVoucher(sampleSimpleVoucher(language: ur),
          preparedBy: _longName);
      for (final doc in [premium, simple]) {
        final where = doc.theme.name;
        final all = await _drawnWords(buildVoucherDocument(doc));
        _expectParagraph(
            [
              for (final w in all)
                if (w.page == 0) w,
            ],
            _longName,
            doc.theme == DocumentTheme.premium
                ? 'meta strip: prepared for'
                : 'prepared by');
        // The customer stands again over every page after the first.
        final name = [for (final w in _longName.split(' ')) _drawnWord(w)];
        final again =
            all.where((w) => w.page > 0 && w.text == name.first).toList();
        expect(
            again,
            hasLength(
                doc.theme == DocumentTheme.premium ? all.last.page : 0));
        for (final w in again) {
          expect(_readLine(all, w).take(name.length), name);
        }
        _expectParagraph(all, _longTitle, '$where: service table');

        // The price-free footer ends "... واؤچر نمبر <no>۔": label, then
        // the number, then the full stop at its left.
        final end = '۔${doc.voucherNo}';
        // Printed at the foot of every page.
        final footer = all.where((w) => w.text == end).toList();
        expect(footer, isNotEmpty, reason: '$where footer');
        for (final w in footer) {
          expect(_readLine(all, w), [
            ..._words(_drawnWord(note)).reversed,
            arabic.convert('واؤچر'),
            arabic.convert('نمبر'),
            end,
          ]);
        }
      }
    });
  });
}
