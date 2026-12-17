/// Evidence only: builds the console as it was before the phone work
/// of December 2026, so a before and an after can be photographed on
/// the same data. Off unless `--dart-define=MOBILE_BEFORE=true` is
/// passed, so the shipped bundle is unchanged.
const kMobileBefore = bool.fromEnvironment('MOBILE_BEFORE');
