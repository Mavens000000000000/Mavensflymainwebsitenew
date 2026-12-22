/// How a hotel row of the Posting Center is priced: what somebody typed
/// ([HotelPrice]), what it comes to with the rooms, nights and guests of
/// the stay ([hotelSum]), what is still missing to work it out
/// ([hotelPriceHolds]), and the price with its sum as the server keeps
/// it on the row ([HotelPricing]).
///
/// The sums are the console's own (`hotelModeTotal`,
/// `hotelModeCalculation`), in one order of rounding, which is the
/// server's: the price of one unit in rupees to the paisa first, then
/// times the quantity. So the window, the row, the line of the invoice,
/// the ledger and the vendor bill show one figure.
library;

import '../core/utils/format.dart';
import 'fx_api.dart' show fxRateText;
import 'invoice_service_lines.dart';
import 'pricing_basis.dart' show nightsOf;
import 'visa_travel.dart' show ymdDate;

export 'invoice_service_lines.dart' show HotelRateMode;

/// The ways a hotel price is charged, as the windows offer them. Total
/// comes last here and first in use: it is what a price is read as when
/// nobody chooses.
const kHotelBases = [
  HotelRateMode.perRoomNight,
  HotelRateMode.perPerson,
  HotelRateMode.perPersonStay,
  HotelRateMode.total,
];

/// What a clerk reads for a basis. A total is stored and printed as
/// "Total"; here it says of what.
String hotelBasisWords(HotelRateMode basis) =>
    basis == HotelRateMode.total ? 'Total for the stay' : basis.label;

/// "per room per night", to stand behind an amount; '' for a total.
String hotelBasisUnit(HotelRateMode basis) => basis == HotelRateMode.total
    ? ''
    : '${basis.label[0].toLowerCase()}${basis.label.substring(1)}';

/// The facts of a stay its price is worked out with. A count of 0 is one
/// nobody has written yet.
class HotelStay {
  const HotelStay(
      {this.checkIn = '',
      this.checkOut = '',
      this.rooms = 0,
      this.persons = 0});

  /// From the fields of a row, as stored or as they stand in the boxes.
  factory HotelStay.of(Map<String, dynamic> fields) {
    int count(String key) =>
        num.tryParse('${fields[key] ?? ''}'.trim())?.toInt() ?? 0;
    return HotelStay(
        checkIn: '${fields['checkIn'] ?? ''}'.trim(),
        checkOut: '${fields['checkOut'] ?? ''}'.trim(),
        rooms: count('rooms'),
        persons: count('guests'));
  }

  /// `YYYY-MM-DD`; '' or a text that is no date when it is not known.
  final String checkIn, checkOut;
  final int rooms, persons;

  DateTime? get _from => ymdDate(checkIn);
  DateTime? get _to => ymdDate(checkOut);

  /// Both dates are known.
  bool get dated => _from != null && _to != null;

  /// The check-out stands before the check-in.
  bool get backwards => dated && _to!.isBefore(_from!);

  /// In and out on one day (day use): 0 nights, and nothing missing.
  bool get sameDay => dated && _to!.isAtSameMomentAs(_from!);

  /// Check-out day less check-in day, never below 0. Never typed.
  int get nights => nightsOf(_from, _to);
}

/// What is missing before a price charged by [basis] can be worked out
/// for [stay], in the words the server holds a row back with. Empty when
/// nothing is; a total waits for nothing.
List<String> hotelPriceHolds(HotelRateMode basis, HotelStay stay) => [
      if (basis == HotelRateMode.perRoomNight && stay.rooms <= 0)
        kRoomsNotStated,
      if ((basis == HotelRateMode.perPerson ||
              basis == HotelRateMode.perPersonStay) &&
          stay.persons <= 0)
        'Guests not stated — needed to price per person',
      if (basis == HotelRateMode.perRoomNight ||
          basis == HotelRateMode.perPerson)
        if (!stay.dated)
          'Dates missing — needed to price per night'
        else if (stay.backwards)
          'Check-out is before check-in — needed to price per night'
        else if (stay.sameDay)
          'Same-day stay: 0 nights — price it as a total',
    ];

const kRoomsNotStated =
    'Rooms not stated — needed to price per room per night';

/// How many times a rate charged by [basis] is taken for [stay]: rooms ×
/// nights, persons × nights, persons, or once; 0 while something is
/// missing.
int hotelUnits(HotelRateMode basis, HotelStay stay) =>
    hotelPriceHolds(basis, stay).isNotEmpty
        ? 0
        : hotelModeTotal(basis, 1,
                persons: stay.persons, rooms: stay.rooms, nights: stay.nights)
            .toInt();

/// A rate of exchange inside a sum, as the bills write it: 77 and 77.50.
/// One with more than two decimals is written in full, or the sum would
/// not add up for who checks it.
String roeWords(num roe) =>
    money2(roe) == roe ? money(roe) : fxRateText(roe);

/// The rate of a price alone, "SAR 470 per room per night at 78": what is
/// said of one that comes to nothing yet, because the rooms, the guests or
/// the nights it needs are missing.
String hotelRateWords(HotelRateMode basis, num rate,
        {String currency = 'PKR', num roe = 1}) =>
    [
      '$currency ${money(rate)}',
      if (basis != HotelRateMode.total) hotelBasisUnit(basis),
      if (currency != 'PKR') 'at ${roeWords(roe)}',
    ].join(' ');

/// A price worked out for one stay.
class HotelSum {
  const HotelSum._(this.basis, this.rate, this.currency, this.roe, this.stay,
      this.unitPkr, this.amountFx, this.amountPkr);

  final HotelRateMode basis;

  /// The rate as it is charged, in [currency]; one unit of that is [roe]
  /// rupees (1 for rupees).
  final num rate, roe;
  final String currency;
  final HotelStay stay;

  /// One unit in rupees; the whole stay in [currency] and in rupees.
  final num unitPkr, amountFx, amountPkr;

  bool get foreign => currency != 'PKR';

  /// `SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520`: the
  /// sentence of the invoice line and of the vendor bill.
  String get words =>
      _words(foreign ? ' at ${roeWords(roe)} = ${moneyPkr(amountPkr)}' : '');

  /// The same without the rupees, to stand behind them.
  String get wordsInCurrency =>
      _words(foreign ? ' at ${roeWords(roe)}' : '');

  String _words(String then) => hotelModeCalculation(basis, currency, rate,
      persons: stay.persons,
      rooms: stay.rooms,
      nights: stay.nights,
      then: then);

  /// The same price, kept at the rupees it was saved with: a price from
  /// before today's sums may be some paisa beside its rupees, and it is
  /// posted as it was saved.
  HotelSum at(num savedPkr) => HotelSum._(
      basis, rate, currency, roe, stay, unitPkr, amountFx, savedPkr);
}

/// What [rate] comes to, charged by [basis] for [stay]; null while the
/// rate, its rate of exchange or a fact of the stay is missing. A price
/// for a whole row of another service is a total of no stay.
HotelSum? hotelSum(HotelRateMode basis, num rate,
    {String currency = 'PKR',
    num? roe,
    HotelStay stay = const HotelStay()}) {
  final at = currency == 'PKR' ? 1 : roe ?? 0;
  if (rate <= 0 || at <= 0 || hotelPriceHolds(basis, stay).isNotEmpty) {
    return null;
  }
  num times(num unit) => hotelModeTotal(basis, unit,
      persons: stay.persons, rooms: stay.rooms, nights: stay.nights);
  final unit = money2(rate * at);
  return HotelSum._(
      basis, rate, currency, at, stay, unit, times(rate), times(unit));
}

/// What somebody typed for the price or the cost of one hotel row, as it
/// travels to the server, which works the rupees out itself. Figures go
/// as text; a price in rupees has no [roe].
class HotelPrice {
  const HotelPrice(
      {required this.basis,
      required this.rate,
      this.currency = 'PKR',
      this.roe = '',
      this.roeReason = ''});

  final HotelRateMode basis;
  final String rate, currency, roe, roeReason;

  Map<String, String> toJson() => {
        'basis': basis.name,
        'rate': rate,
        'currency': currency,
        'roe': roe,
        'roeReason': roeReason,
      };

  /// With why its rate of exchange is not the day's.
  HotelPrice because(String reason) => HotelPrice(
      basis: basis,
      rate: rate,
      currency: currency,
      roe: roe,
      roeReason: reason);

  /// The same price: written another way (470, 470.00) it is no other.
  bool same(HotelPrice? other) =>
      other != null &&
      basis == other.basis &&
      currency == other.currency &&
      _n(rate) == _n(other.rate) &&
      (currency == 'PKR' || _n(roe) == _n(other.roe));

  static num _n(String text) => num.tryParse(text.replaceAll(',', '')) ?? 0;

  @override
  String toString() => '${basis.name} $currency $rate'
      '${currency == 'PKR' ? '' : ' at $roe'}'
      '${roeReason.isEmpty ? '' : ' because "$roeReason"'}';
}

/// The price of a hotel row with its sum, as the server worked it out and
/// keeps it. It sends one only while it still comes to the rupees of the
/// row, so a sum never stands beside an amount it does not belong to.
class HotelPricing {
  const HotelPricing(
      {required this.basis,
      required this.rate,
      this.currency = 'PKR',
      this.roe = 1,
      this.roeSource = '',
      this.roeDate = '',
      this.roeReason = '',
      this.words = ''});

  /// Null for a row without one, from a server that does not send it yet,
  /// and for a way to charge this console does not know.
  static HotelPricing? fromJson(Object? v) {
    if (v is! Map) return null;
    final basis = [
      for (final b in HotelRateMode.values)
        if (b.name == '${v['basis']}') b,
    ].firstOrNull;
    num of(String key) => num.tryParse('${v[key] ?? ''}') ?? 0;
    if (basis == null || of('rate') <= 0) return null;
    final currency = '${v['currency'] ?? 'PKR'}';
    return HotelPricing(
        basis: basis,
        rate: of('rate'),
        currency: currency,
        roe: currency == 'PKR' ? 1 : of('roe'),
        roeSource: '${v['roeSource'] ?? ''}',
        roeDate: '${v['roeDate'] ?? ''}',
        roeReason: '${v['roeReason'] ?? ''}',
        words: '${v['words'] ?? ''}');
  }

  final HotelRateMode basis;
  final num rate, roe;
  final String currency;

  /// Where the rate of exchange came from ("daily", "standing", "typed"),
  /// of which day it is, and why it was changed.
  final String roeSource, roeDate, roeReason;

  /// The sum in the server's words.
  final String words;

  /// The same for a price of [amountPkr] rupees: while it is none, for a
  /// count is missing, the rate alone.
  String wordsOf(num amountPkr) => amountPkr > 0
      ? words
      : hotelRateWords(basis, rate, currency: currency, roe: roe);

  /// As it would be typed.
  HotelPrice get typed => HotelPrice(
      basis: basis,
      rate: rate == rate.roundToDouble() ? '${rate.round()}' : '$rate',
      currency: currency,
      roe: currency == 'PKR' ? '' : fxRateText(roe),
      roeReason: roeReason);
}
