/// Days for made-up records, counted from the moment the test runs.
///
/// The console reads the real clock: "due", "PASSED", "3 days", "this
/// month". A day written out in a test is right when it is written and
/// means something else later. Three tests of 22 December 2026 turned
/// red the same afternoon, when their made-up ticket limit came within
/// 25 hours of the clock.
///
/// So a record gets its day from here. Where the hour decides (a limit
/// that is due, one that has passed), count hours from [runClock]: "tomorrow
/// at noon" is 36 hours away just after midnight and 12 late at night.
library;

/// The clock when this run started, read once.
final DateTime runClock = DateTime.now();

/// [days] from today (back when negative), at [hour] o'clock.
DateTime madeUpDay(int days, [int hour = 0]) =>
    DateTime(runClock.year, runClock.month, runClock.day + days, hour);

/// The same day in the letters the server sends: 2026-12-22.
String madeUpDate(int days) {
  final d = madeUpDay(days);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

/// The same day as the moment the server stamps on a record.
String madeUpStamp(int days, [int hour = 5]) =>
    madeUpDay(days, hour).toUtc().toIso8601String();
