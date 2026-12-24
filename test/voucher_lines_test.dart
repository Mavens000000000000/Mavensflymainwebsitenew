// The service voucher of a quotation: the paper a traveller shows at the
// hotel and to the driver. Found live on 24 December 2026: its pages were
// fixed, and a list that outgrew its page was not printed at all, nor the
// footer under it. An ordinary package lost its last service that way, a
// group every line.
//
// Read back from what the paper draws (support/paper_words.dart), in both
// looks and both languages. Made-up people, hotels and flights only.
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_pdf_fonts.dart';
import 'package:mavensfly/features/admin/quotation/document/document_pdf_theme.dart'
    show pdfMoney;
import 'package:mavensfly/features/admin/quotation/document/document_strings.dart';
import 'package:mavensfly/features/admin/quotation/document/document_wiring.dart';
import 'package:mavensfly/features/admin/quotation/document/voucher_pdf.dart';

import 'support/paper_words.dart';

const _number = 'MFLY-VCH-2026-8801';

/// The word that names line [i] of a list: H01, H02 …
String _key(String letter, int i) =>
    '$letter${(i + 1).toString().padLeft(2, '0')}';

typedef _Look = ({DocumentTheme theme, DocumentLanguage language});

final _looks = <_Look>[
  for (final theme in DocumentTheme.values)
    for (final language in DocumentLanguage.values)
      (theme: theme, language: language),
];

extension on _Look {
  bool get urdu => language == DocumentLanguage.urdu;
  String get name => '${theme.label}, ${language.label}';
  String pick(String english, String urdu) => this.urdu ? urdu : english;
}

VoucherDocument _voucher(
  _Look look, {
  List<HotelLine> hotels = const [],
  List<VisaLine> visas = const [],
  List<TransportLine> transport = const [],
  List<ServiceLine> services = const [],
  int adults = 5,
  int children = 2,
  int infants = 1,
  String number = _number,
  String? customer,
}) => VoucherDocument.issue(
  theme: look.theme,
  language: look.language,
  company: const DocumentCompany(),
  voucherNo: number,
  scope: VoucherScope.full,
  customer:
      customer ?? look.pick('Imaginary Traveller', 'Imaginary فرضی مسافر'),
  adults: adults,
  children: children,
  infants: infants,
  takeOff: DateTime(2027, 2, 10),
  returnDate: DateTime(2027, 2, 24),
  preparedBy: 'Imaginary Rep',
  generatedDate: DateTime(2026, 12, 24),
  sections: buildVoucherSections(
    hotels: hotels,
    visas: visas,
    transport: transport,
    services: services,
  ),
);

List<HotelLine> _hotels(_Look look, int n) => [
  for (var i = 0; i < n; i++)
    HotelLine(
      city: look.pick('Makkah', 'مکہ'),
      hotel: '${look.pick('Imaginary Palace', 'فرضی ہوٹل')} ${_key('H', i)}',
      stars: '5 Star',
      metersFromHaram: '300m',
      mealPlan: 'Breakfast',
      roomType: 'Quad',
      rooms: 1 + i % 3,
      pax: 4,
      checkIn: DateTime(2027, 2, 10 + i),
      checkOut: DateTime(2027, 2, 15 + i),
      rateSar: 3101.0 + i,
      extraBeds: i % 2,
      extraBedRatePerNightSar: 3201,
      confirmationNo: 'HC-${1001 + i}',
    ),
];

List<TransportLine> _rides(_Look look, int n) => [
  for (var i = 0; i < n; i++)
    TransportLine(
      service: '${look.pick('Private car', 'نجی گاڑی')} ${_key('R', i)}',
      route:
          '${look.pick('Jeddah airport, 14:30, to', 'جدہ ایئرپورٹ سے 14:30')} '
          'Stop-${i + 1}',
      vehicle: '${look.pick('Van', 'گاڑی')} LES-${2001 + i}',
      date: DateTime(2027, 2, 10 + i),
      qty: 1 + i % 2,
      rate: 3301.0 + i,
    ),
];

List<ServiceLine> _flights(_Look look, int n) => [
  for (var i = 0; i < n; i++)
    ServiceLine(
      service: '${look.pick('Imaginary Air', 'فرضی ایئر')} ${_key('F', i)}',
      route: 'LHE - JED',
      details: 'IM-${301 + i} 08:30',
      travelClass: 'Economy',
      type: 'Flight',
      date: DateTime(2027, 2, 10 + i),
      basis: RateBasis.perTicket,
      qty: 5,
      rate: 31500.0 + i,
      currency: 'PKR',
    ),
];

List<VisaLine> _visas(_Look look, int n) => [
  for (var i = 0; i < n; i++)
    VisaLine(
      visaType: '${look.pick('Umrah visa', 'عمرہ ویزا')} ${_key('V', i)}',
      duration: look.pick('30 days', '30 دن'),
      pax: 1 + i % 4,
      rateSar: 3401.0 + i,
    ),
];

List<ServiceLine> _others(_Look look, int n) => [
  for (var i = 0; i < n; i++)
    ServiceLine(
      service: '${look.pick('Ziyarat', 'زیارت')} ${_key('S', i)}',
      details: '${look.pick('Guide', 'گائیڈ')} G-${401 + i}',
      type: 'Tour',
      date: DateTime(2027, 2, 10 + i),
      qty: 8,
      rate: 3501.0 + i,
    ),
];

/// A visa for every traveller: two adults, then a child, then an infant.
List<VisaLine> _travellers(_Look look, int n) => [
  for (var i = 0; i < n; i++)
    VisaLine(
      visaType: '${look.pick('Traveller', 'مسافر')} ${_key('T', i)}',
      category: const ['Adult', 'Adult', 'Child', 'Infant'][i % 4],
      pax: 1,
    ),
];

int _of(int n, Set<int> places) => [
  for (var i = 0; i < n; i++)
    if (places.contains(i % 4)) i,
].length;

final _kinds =
    <({String name, String letter, VoucherDocument Function(_Look, int) make})>[
      (
        name: 'hotels',
        letter: 'H',
        make: (l, n) => _voucher(l, hotels: _hotels(l, n)),
      ),
      (
        name: 'rides',
        letter: 'R',
        make: (l, n) => _voucher(l, transport: _rides(l, n)),
      ),
      (
        name: 'flights',
        letter: 'F',
        make: (l, n) => _voucher(l, services: _flights(l, n)),
      ),
      (
        name: 'visas',
        letter: 'V',
        make: (l, n) => _voucher(l, visas: _visas(l, n)),
      ),
      (
        name: 'other services',
        letter: 'S',
        make: (l, n) => _voucher(l, services: _others(l, n)),
      ),
      (
        name: 'travellers',
        letter: 'T',
        make: (l, n) => _voucher(
          l,
          visas: _travellers(l, n),
          adults: _of(n, {0, 1}),
          children: _of(n, {2}),
          infants: _of(n, {3}),
        ),
      ),
    ];

/// Urdu words are drawn in their joined letters; what is typed in Latin
/// letters and figures is drawn as typed, in both languages.
bool _latin(String word) =>
    word.isNotEmpty &&
    !word.runes.any(
      (c) =>
          (c >= 0x0600 && c <= 0x06FF) ||
          (c >= 0xFB50 && c <= 0xFDFF) ||
          (c >= 0xFE70 && c <= 0xFEFF),
    );

List<String> _latinWords(Iterable<String> texts) => [
  for (final text in texts)
    for (final word in text.split(' '))
      if (_latin(word)) word,
]..sort();

/// The words of [p] on [page], as the eye meets them: line by line.
List<PaperWord> _onPage(Paper p, int page) =>
    [
      for (final w in p.words)
        if (w.page == page && w.text.trim().isNotEmpty) w,
    ]..sort((a, b) {
      final line = b.y.compareTo(a.y);
      return (a.y - b.y).abs() > 1 ? line : a.left.compareTo(b.left);
    });

int _pages(Paper p) =>
    p.words.fold(0, (last, w) => w.page > last ? w.page : last) + 1;

/// The line of the footer the company stands on, page by page.
double? _footTop(Paper p, int page) => [
  for (final w in _onPage(p, page))
    if (w.text == 'MavensFLY' && w.y < 60) w.y,
].firstOrNull;

/// What every page of a voucher must have, whatever stands on it. Returns
/// what is wrong, in words.
List<String> _wrongOnThePages(Paper p, VoucherDocument doc, _Look look) {
  final wrong = <String>[];
  final pages = _pages(p);
  final l = DocStrings(look.language);
  // The premium look has 20 points beside its words (16 in the footer),
  // the simple one 18.
  final side = look.theme == DocumentTheme.premium ? 16.0 : 18.0;
  for (var page = 0; page < pages; page++) {
    final at = 'page ${page + 1} of $pages';
    final words = _onPage(p, page);
    final top = _footTop(p, page);
    if (top == null) {
      wrong.add('$at has no footer');
      continue;
    }
    final foot = [
      for (final w in words)
        if (w.y < top + 1) w.text,
    ];
    if (!doc.isPreview && !foot.any((w) => w.contains(doc.voucherNo))) {
      wrong.add('$at does not say its voucher number at the foot: $foot');
    }
    // Which page it is, as soon as there is more than one.
    final firstLine = [
      for (final w in words)
        if ((w.y - top).abs() < 1) w.text,
    ];
    final said = l.pageXofY(page + 1, pages).split(' ');
    final numbered =
        firstLine.join(' ').startsWith(said.join(' ')) ||
        firstLine.join(' ').endsWith(said.join(' '));
    if (pages > 1 && !numbered) wrong.add('$at has no page number: $firstLine');
    if (pages == 1 && firstLine.any((w) => w == said.first || w == 'Page')) {
      wrong.add('a voucher of one page needs no page number: $firstLine');
    }
    if (!words.any((w) => w.text == 'Imaginary')) {
      wrong.add('$at does not say whose voucher it is');
    }
    for (final w in words) {
      if (w.left < side - 0.1 || w.right > 595.28 - side + 0.1) {
        wrong.add('over the side of $at: $w');
      }
      if (w.y > top + 1 && w.y < top + 14 || w.y < 8 || w.y > 834) {
        wrong.add('into the footer or over the edge of $at: $w');
      }
    }
    for (var i = 1; i < words.length; i++) {
      final a = words[i - 1], b = words[i];
      if ((a.y - b.y).abs() < 1 && b.left < a.right - 0.6) {
        wrong.add('one word over another on $at: $a and $b');
      }
    }
  }
  return wrong;
}

/// The lines of one table as the paper has them: the name of each, where it
/// starts, and every word that stands in its row.
List<({String key, int page, double y, List<PaperWord> row})> _rows(
  Paper p,
  String letter,
) {
  final key = RegExp('^$letter\\d\\d\$');
  final rows = <({String key, int page, double y, List<PaperWord> row})>[];
  for (var page = 0; page < _pages(p); page++) {
    final words = _onPage(p, page);
    final starts = [
      for (final w in words)
        if (key.hasMatch(w.text)) w,
    ];
    final foot = _footTop(p, page) ?? 0;
    for (var i = 0; i < starts.length; i++) {
      final from = starts[i].y + 4;
      final to = i + 1 < starts.length ? starts[i + 1].y + 4 : foot + 4;
      rows.add((
        key: starts[i].text,
        page: page,
        y: starts[i].y,
        row: [
          for (final w in words)
            if (w.y < from && w.y >= to) w,
        ],
      ));
    }
  }
  return rows;
}

/// A voucher that holds one list only, of [n] lines: every line once, in
/// order and whole, under the heads of its columns on every page. What is
/// wrong, in words.
List<String> _wrongInTheList(
  Paper p,
  VoucherDocument doc,
  _Look look,
  String letter,
  int n,
) {
  final section = doc.sections.single;
  final rows = _rows(p, letter);
  final printed = [for (final r in rows) r.key];
  final typed = [for (var i = 0; i < n; i++) _key(letter, i)];
  if (printed.length != n || printed.join() != typed.join()) {
    return ['${printed.toSet().length} of $n printed: $printed'];
  }
  final wrong = <String>[];
  var sum = 0, typedSum = 0;
  for (var i = 0; i < n; i++) {
    final line = section.lines[i];
    final row = [...rows[i].row]..sort((a, b) => a.left.compareTo(b.left));
    final said = _latinWords(row.map((w) => w.text));
    final wanted = _latinWords([
      line.title,
      line.subtitle,
      line.detail,
      ...line.columns,
    ]);
    if (said.join(' ') != wanted.join(' ')) {
      wrong.add('line ${i + 1} says $said, not $wanted');
    }
    // Rooms, cars, seats, travellers: the last column, at the right in
    // English and at the left in Urdu.
    sum += int.tryParse((look.urdu ? row.first : row.last).text) ?? -1000;
    typedSum += int.parse(line.columns.last);
  }
  if (sum != typedSum) {
    wrong.add('its last column comes to $sum, not $typedSum');
  }
  final heads = _latinWords(section.columns);
  for (final page in {for (final r in rows) r.page}) {
    final first = rows.firstWhere((r) => r.page == page).y;
    final above = _latinWords([
      for (final w in _onPage(p, page))
        if (w.y > first + 4 && w.y < first + 32) w.text,
    ]);
    if (above.join(' ') != heads.join(' ')) {
      wrong.add('page ${page + 1}: over the lines stands $above, not $heads');
    }
  }
  for (var page = 0; page < _pages(p); page++) {
    if (!rows.any((r) => r.page == page)) {
      wrong.add('page ${page + 1} is empty');
    }
  }
  return wrong;
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// A day as a voucher writes it: 10 Feb 2027.
String _day(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

/// A made-up quotation with prices on every line, in riyals or in rupees,
/// priced by the room, the head, the car: its voucher, the prices of the
/// quotation, and every fact of its services that is no price.
({VoucherDocument voucher, Set<double> prices, List<String> facts})
_randomQuotation(int seed, _Look look) {
  final r = Random(seed);
  // From 4,000 up no price can be a year, a day or a count.
  double price() => 4000 + r.nextInt(5900) + (r.nextInt(3) == 0 ? .5 : 0);
  String currency() => r.nextBool() ? 'SAR' : 'PKR';
  RateBasis basis() => RateBasis.values[r.nextInt(RateBasis.values.length)];
  DateTime day() => DateTime(2027, 1 + r.nextInt(12), 1 + r.nextInt(28));
  final facts = <String>[];
  final hotels = <HotelLine>[
    for (var i = r.nextInt(5); i > 0; i--)
      () {
        final from = day(), nights = 1 + r.nextInt(9);
        final h = HotelLine(
          city: look.pick('Makkah', 'مکہ'),
          hotel: '${look.pick('Imaginary Palace', 'فرضی ہوٹل')} H-$i',
          stars: '${3 + r.nextInt(3)} Star',
          metersFromHaram: '${100 * (1 + r.nextInt(9))}m',
          mealPlan: const ['Breakfast', 'Half board', ''][r.nextInt(3)],
          roomType: const ['Quad', 'Triple', 'Double'][r.nextInt(3)],
          rooms: 1 + r.nextInt(6),
          pax: 1 + r.nextInt(20),
          checkIn: from,
          checkOut: from.add(Duration(days: nights)),
          rateSar: price(),
          basis: r.nextBool() ? RateBasis.perRoom : RateBasis.perPerson,
          extraBeds: r.nextInt(3),
          extraBedRatePerNightSar: price(),
          confirmationNo: r.nextBool() ? 'HC-${1000 + r.nextInt(999)}' : '',
          currency: currency(),
        );
        facts.addAll([
          h.hotel, h.city, h.stars, _day(h.checkIn!), _day(h.checkOut!), //
          '${h.metersFromHaram} from Haram', h.mealPlan, h.roomType,
          '${h.pax} ${h.pax == 1 ? 'guest' : 'guests'}',
          if (h.extraBeds > 0)
            '${h.extraBeds} extra ${h.extraBeds == 1 ? 'bed' : 'beds'}',
          if (h.confirmationNo.isNotEmpty) 'HCN ${h.confirmationNo}',
          '${h.nights}', '${h.rooms}',
        ]);
        return h;
      }(),
  ];
  final visas = <VisaLine>[
    for (var i = r.nextInt(4); i > 0; i--)
      () {
        final v = VisaLine(
          visaType: '${look.pick('Umrah visa', 'عمرہ ویزا')} V-$i',
          duration: '${30 * (1 + r.nextInt(3))} days',
          category: const ['Adult', 'Child', 'Infant'][r.nextInt(3)],
          pax: 1 + r.nextInt(9),
          rateSar: price(),
        );
        facts.addAll([v.visaType, v.duration, v.category, '${v.pax}']);
        return v;
      }(),
  ];
  final transport = <TransportLine>[
    for (var i = r.nextInt(6); i > 0; i--)
      () {
        final t = TransportLine(
          service: '${look.pick('Private car', 'نجی گاڑی')} R-$i',
          route: 'JED - Makkah',
          vehicle: const ['GMC', 'Coaster', 'Staria'][r.nextInt(3)],
          date: r.nextInt(4) == 0 ? null : day(),
          basis: basis(),
          qty: 1 + r.nextInt(4),
          rate: price(),
          currency: currency(),
        );
        facts.addAll([
          t.service,
          t.route,
          t.vehicle,
          if (t.date != null) _day(t.date!),
          t.basis.label,
          '${t.qty}',
        ]);
        return t;
      }(),
  ];
  final services = <ServiceLine>[
    for (var i = 1 + r.nextInt(5); i > 0; i--)
      () {
        final s = ServiceLine(
          service: '${look.pick('Imaginary Air', 'فرضی ایئر')} S-$i',
          route: 'LHE - JED',
          details: 'IM-${100 + r.nextInt(800)}',
          travelClass: 'Economy',
          type: const ['Flight', 'Tour', 'Guide'][r.nextInt(3)],
          date: day(),
          basis: basis(),
          qty: 1 + r.nextInt(30),
          rate: price(),
          currency: currency(),
        );
        facts.addAll([
          s.service, s.route, s.details, s.travelClass, s.type, //
          _day(s.date!), s.basis.label, '${s.qty}',
        ]);
        return s;
      }(),
  ];
  final roe = 74 + r.nextInt(9) / 2;
  final prices = <double>{};
  for (final section in buildQuotationSections(
    hotels: hotels,
    visas: visas,
    transport: transport,
    services: services,
    roe: roe,
  )) {
    for (final said in [
      pdfMoney(section.subtotalSar!),
      for (final line in section.lines) ...[
        line.detail, line.rateLabel, line.amountNote, //
        pdfMoney(line.amountSar!),
      ],
    ]) {
      prices.addAll(_figures(said).where((f) => f >= 4000));
    }
  }
  return (
    voucher: _voucher(
      look,
      hotels: hotels,
      visas: visas,
      transport: transport,
      services: services,
    ),
    prices: prices,
    facts: facts,
  );
}

/// The numbers in [text]: 12,400.50 is 12400.5.
Iterable<double> _figures(String text) => RegExp(
  r'\d[\d,]*(\.\d+)?',
).allMatches(text).map((m) => double.parse(m[0]!.replaceAll(',', '')));

/// How many of these lines stood on one page, whole and with their footer,
/// before the pages flowed: hotels, rides, flights, visas, other services,
/// travellers. As many stand on one page now.
const _onOnePage = {
  'Premium, English': [7, 9, 9, 13, 13, 20],
  'Premium, Urdu': [4, 5, 5, 8, 8, 13],
  'Simple, English': [10, 13, 13, 18, 19, 29],
  'Simple, Urdu': [6, 8, 8, 12, 12, 21],
};

void main() {
  setUpAll(() async {
    await DocPdfFonts.init(
      (name) async => File(
        name.startsWith('google:')
            ? 'assets/google_fonts/${name.substring(7)}'
            : 'assets/pdf/$name',
      ).readAsBytesSync(),
    );
    expect(DocPdfFonts.ready, isTrue, reason: '${DocPdfFonts.initError}');
  });

  for (final look in _looks) {
    for (final kind in _kinds) {
      test('${look.name}: ${kind.name}, from one to sixty, each printed once, '
          'in order and whole', () async {
        final wrong = <String>[];
        for (final n in [1, 9, 10, 11, 20, 40, 60]) {
          final doc = kind.make(look, n);
          final p = await readPaper(buildVoucherDocument(doc));
          wrong.addAll([
            for (final w in [
              ..._wrongInTheList(p, doc, look, kind.letter, n),
              ..._wrongOnThePages(p, doc, look),
            ])
              '$n ${kind.name}: $w',
          ]);
        }
        expect(wrong, isEmpty);
      });
    }

    test('${look.name}: what stood on one page stays on one page', () async {
      final long = <String>[];
      for (final (i, kind) in _kinds.indexed) {
        final n = _onOnePage[look.name]![i];
        final doc = kind.make(look, n);
        final p = await readPaper(buildVoucherDocument(doc));
        long.addAll([
          if (_pages(p) != 1) '$n ${kind.name}: ${_pages(p)} pages',
          for (final w in _wrongInTheList(p, doc, look, kind.letter, n))
            '$n ${kind.name}: $w',
        ]);
      }
      expect(long, isEmpty);
    });

    test('${look.name}: a package of every kind, in the order of the journey, '
        'and what belongs together on one page', () async {
      final doc = _voucher(
        look,
        hotels: _hotels(look, 3),
        visas: _visas(look, 2),
        transport: _rides(look, 14),
        services: [..._flights(look, 2), ..._others(look, 9)],
      );
      final p = await readPaper(buildVoucherDocument(doc));
      expect(_wrongOnThePages(p, doc, look), isEmpty);
      final key = RegExp(r'^[HVRFS]\d\d$');
      final printed = [
        for (var page = 0; page < _pages(p); page++)
          for (final w in _onPage(p, page))
            if (key.hasMatch(w.text)) w,
      ];
      expect(
        [for (final w in printed) w.text],
        [
          for (final (letter, n) in [
            ('H', 3), ('V', 2), ('R', 14), ('F', 2), ('S', 9), //
          ])
            for (var i = 0; i < n; i++) _key(letter, i),
        ],
      );
      Set<int> pagesOf(String letter) => {
        for (final w in printed)
          if (w.text.startsWith(letter)) w.page,
      };
      expect(pagesOf('H'), hasLength(1), reason: 'the stay on one page');
      expect(pagesOf('V'), hasLength(1), reason: 'the visas on one page');
      // The name of a list stands over its first lines, not alone at the
      // foot of the page before.
      for (final (letter, name) in [
        ('H', 'ACCOMMODATION'), ('V', 'VISA'), //
        ('R', 'GROUND'), ('F', 'SERVICES'),
      ]) {
        final first = printed.firstWhere((w) => w.text.startsWith(letter));
        final over = _onPage(p, first.page).where(
          (w) =>
              w.text.toUpperCase() == name &&
              w.y > first.y &&
              w.y < first.y + 80,
        );
        expect(over, isNotEmpty, reason: '$name stands over $first');
        final list = letter == 'F' ? RegExp('^[FS]') : RegExp('^$letter');
        expect(
          printed.where((w) => w.page == first.page && list.hasMatch(w.text)),
          hasLength(greaterThan(1)),
          reason: 'more than one line of $name with its name',
        );
      }
    });

    test('${look.name}: a programme longer than a page, typed in one box, is '
        'printed word for word', () async {
      final words = [
        for (var i = 1; i <= 1500; i++) 'w${i.toString().padLeft(4, '0')}',
      ];
      final kind = [
        for (var i = 1; i <= 400; i++) 'x${i.toString().padLeft(4, '0')}',
      ];
      final doc = _voucher(
        look,
        services: [
          ..._others(look, 1),
          ServiceLine(service: 'Programme', details: words.join(' '), qty: 1),
          ServiceLine(service: 'Endless', type: kind.join(' '), qty: 1),
          ..._flights(look, 1),
        ],
      );
      final p = await readPaper(buildVoucherDocument(doc));
      expect(_wrongOnThePages(p, doc, look), isEmpty);
      final printed = [
        for (var page = 0; page < _pages(p); page++)
          for (final w in _onPage(p, page)) w.text,
      ];
      List<String> of(String pattern) => [
        for (final w in printed)
          if (RegExp(pattern).hasMatch(w)) w,
      ];
      expect(of(r'^w\d{4}$'), words);
      expect(of(r'^x\d{4}$'), kind);
      expect(of(r'^(S01|Programme|Endless|F01)$'), [
        'S01', 'Programme', 'Endless', 'F01', //
      ]);
      expect(_pages(p), lessThan(12), reason: 'and no page for nothing');
    });

    // The box of the name has no end: with a list of names pasted into it no
    // page would hold the name, and no paper would come at all.
    test('${look.name}: a whole list pasted as the name of the customer keeps '
        'the rides on the paper', () async {
      final names = look.pick(
        'Imaginary Traveller, ',
        'Imaginary فرضی مسافر، ',
      );
      final doc = _voucher(
        look,
        transport: _rides(look, 12),
        customer: names * 200,
      );
      final p = await readPaper(buildVoucherDocument(doc));
      expect(
        [for (final r in _rows(p, 'R')) r.key],
        [for (var i = 0; i < 12; i++) _key('R', i)],
      );
      expect(_wrongOnThePages(p, doc, look), isEmpty);
      expect(_pages(p), lessThan(5));
    });

    // The band of the samples stood on every voucher with a number, too: a
    // traveller showed the hotel a paper that said it was not real.
    test('${look.name}: a voucher with its number says nowhere that it is a '
        'sample or not issued', () async {
      final l = DocStrings(look.language);
      for (final n in [1, 40]) {
        final doc = _voucher(look, transport: _rides(look, n));
        final p = await readPaper(buildVoucherDocument(doc));
        for (var page = 0; page < _pages(p); page++) {
          final said = [for (final w in _onPage(p, page)) w.text].join(' ');
          expect(said, isNot(contains(l.sampleWatermark)));
          expect(said, isNot(contains(l.previewBandText)));
        }
      }
    });

    // A quotation knows the day of a ride and no paper said it: of ten rides
    // the driver could not see which one is today's.
    test('${look.name}: a ride says its day, and its time when that is known; '
        'the quotation keeps its own words', () async {
      final rides = [
        for (final (i, day) in [
          DateTime(2027, 2, 11),
          DateTime(2027, 2, 12, 14, 5),
          // A server's clock, not the hour of a ride.
          DateTime.utc(2027, 2, 13, 9),
          null,
        ].indexed)
          TransportLine(
            service: '${look.pick('Private car', 'نجی گاڑی')} ${_key('R', i)}',
            route: 'JED - Makkah',
            vehicle: 'GMC',
            date: day,
            qty: 1,
            rate: 3301,
          ),
      ];
      final p = await readPaper(
        buildVoucherDocument(_voucher(look, transport: rides)),
      );
      final rows = _rows(p, 'R');
      expect(rows, hasLength(rides.length));
      // The words of a line as they stand on the paper, from the left.
      String said(int i, Pattern word) {
        final row = rows[i].row;
        final of = row.where((w) => w.text.contains(word)).firstOrNull;
        if (of == null) return '';
        final line = [
          for (final w in row)
            if ((w.y - of.y).abs() < 1) w,
        ]..sort((a, b) => a.left.compareTo(b.left));
        return line.map((w) => w.text).join(' ');
      }

      expect(said(0, 'Feb'), contains('11 Feb 2027'));
      expect(said(0, 'Feb'), isNot(contains(':')));
      expect(said(1, 'Feb'), contains('12 Feb 2027, 14:05'));
      expect(said(2, 'Feb'), contains('13 Feb 2027'));
      expect(said(2, 'Feb'), isNot(contains(':')));
      expect(said(3, RegExp('Feb|2027|:')), isEmpty);
      for (var i = 0; i < rides.length; i++) {
        expect(said(i, 'JED'), contains('JED - Makkah'));
        expect(said(i, 'GMC'), isNotEmpty);
      }

      final quoted = buildQuotationSections(
        hotels: const [],
        visas: const [],
        transport: rides,
        services: const [],
        roe: 75,
      ).single.lines;
      expect([
        for (final line in quoted) '${line.subtitle}, ${line.detail}',
      ], everyElement('JED - Makkah, GMC'));
    });

    // Under every hotel stood "SAR 300 × 2 rooms × 5 nights = SAR 3000", over
    // a footer that says no amounts are shown.
    test('${look.name}: fifty random quotations, no amount on their vouchers '
        'and no other word of a service lost', () async {
      final l = DocStrings(look.language);
      final money = RegExp(
        [
          r'\b(SAR|PKR|SR|Rs|USD|AED)(\b|\d)',
          '\u20A8',
          '\uFDFC',
          l.rs('ریال'),
          l.rs('روپے'),
        ].join('|'),
      );
      // A figure that stands alone, or in a sum. Not one inside a name or a
      // confirmation number.
      final figure = RegExp(r'^[\d,.=+×()/-]+$');
      final wrong = <String>[];
      for (var seed = 0; seed < 50; seed++) {
        final q = _randomQuotation(seed * 4 + _looks.indexOf(look), look);
        expect(q.prices, isNotEmpty);
        final p = await readPaper(buildVoucherDocument(q.voucher));
        final words = <String, int>{};
        for (final w in p.words) {
          words[w.text] = (words[w.text] ?? 0) + 1;
          if (money.hasMatch(w.text) ||
              figure.hasMatch(w.text) &&
                  _figures(w.text).any(q.prices.contains)) {
            wrong.add('$seed: an amount on the voucher: $w');
          }
        }
        for (final fact in _latinWords(q.facts)) {
          words[fact] = (words[fact] ?? 0) - 1;
          if (words[fact] == -1) wrong.add('$seed: "$fact" is not on it');
        }
      }
      expect(wrong, isEmpty);
    });

    test('${look.name}: a preview says that it is one on every page', () async {
      final doc = _voucher(look, number: '', transport: _rides(look, 40));
      final p = await readPaper(buildVoucherDocument(doc));
      expect(_wrongOnThePages(p, doc, look), isEmpty);
      final band = DocStrings(look.language).previewBandText.split(' ');
      expect(_pages(p), greaterThan(1));
      for (var page = 0; page < _pages(p); page++) {
        expect([
          for (final w in _onPage(p, page).take(band.length)) w.text,
        ], band);
      }
    });

    test(
      '${look.name}: who travels and when stands once on every page',
      () async {
        final doc = _voucher(look, transport: _rides(look, 40));
        final p = await readPaper(buildVoucherDocument(doc));
        final l = DocStrings(look.language);
        final who = l.paxBadge(5, 2, 1).split(' ');
        final when = l.dateRange(DateTime(2027, 2, 10), DateTime(2027, 2, 24));
        for (var page = 0; page < _pages(p); page++) {
          final said = [for (final w in _onPage(p, page)) w.text].join(' ');
          expect(who.join(' ').allMatches(said), hasLength(1));
          expect(when.allMatches(said), hasLength(1));
        }
      },
    );
  }
}
