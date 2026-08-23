/// One scheme for every document number a human quotes back to us.
///
/// ── WHAT WAS HAPPENING ─────────────────────────────────────────────────
///
/// Four screens minted document numbers, and each invented its own
/// suffix:
///
///   invoices  `MF-INV-YYMMDD-<secs-of-day><digit>`  (hardened, correct)
///   vouchers  `MF-VCH-YYMMDD-<ms % 10000>`
///   journals  `JV-YYMMDD-<ms % 9000 + 1000>`
///   files     `MF-FILE-YYMM-<ms % 10000>`
///
/// `millisecondsSinceEpoch % 10000` is not a random number — it is a
/// CLOCK that wraps every ten seconds. Two documents raised ten seconds
/// apart get the same suffix with certainty, not by chance. The file
/// number was worse still: its date part carried no day, so the wrap
/// repeated all month.
///
/// A colliding number is poisonous rather than merely untidy:
///
///   * auto-posting dedupes on (refNo, voucher), so the second document
///     to use a taken number silently gets NO sale voucher — the money
///     is on the invoice and absent from the ledger;
///   * the statement's Ref column, and every prefix query that walks
///     `refNo >= number` to find a document's own entries, can no
///     longer tell the two documents apart;
///   * the number is what staff read down the phone. Two customers
///     holding the same file number is a conversation nobody wins.
///
/// So there is one generator now, and it is the one that was already
/// thought through.
library;

import 'dart:math' as math;

/// `PREFIX-YYMMDD-` then the seconds-of-day and one random digit.
///
/// [on] dates the number — pass the DOCUMENT's date when it has one of
/// its own (a journal entry back-dated to last week belongs in last
/// week's numbering), and leave it null for "now". The suffix always
/// comes from the wall clock, because its job is uniqueness rather than
/// meaning.
///
/// Residual risk: two documents minted in the same second that also draw
/// the same digit — one chance in ten of that pair, against the old
/// scheme's certainty for anything ten seconds apart. Kept at one digit
/// deliberately so the invoice number keeps the exact width and shape
/// already in circulation on issued PDFs.
String docNumber(String prefix, {DateTime? on}) {
  final now = DateTime.now();
  final day = on ?? now;
  final secs = now.hour * 3600 + now.minute * 60 + now.second;
  final suffix = '${secs.toString().padLeft(5, '0')}'
      '${math.Random().nextInt(10)}';
  return '$prefix-'
      '${day.year % 100}${day.month.toString().padLeft(2, '0')}'
      '${day.day.toString().padLeft(2, '0')}-$suffix';
}

/// `MF-BKG-YYMMDD-NNNNN0` — a confirmed booking.
///
/// Its own prefix namespace, deliberately. Deleting or cancelling an
/// invoice sweeps the ledger with a PREFIX RANGE query
/// (`refNo >= number && refNo < number\uf8ff`) and acts on every AUTO
/// voucher inside it. A booking reference that shared a prefix with an
/// invoice number — or that an invoice number was a prefix of — would be
/// swept away by the other document's cancel. `MF-BKG-` shares a prefix
/// with nothing: not MF-INV, not MF-VCH, not MF-VOU, not MF-FILE, not
/// MF-REQ, not MF-QTN, not MF-STM, not JV.
///
/// This is a new PREFIX on the one generator, not a fifth generator.
/// The comment at the top of this file is what happened last time
/// somebody wrote their own.
String newBookingNumber({DateTime? on}) => docNumber('MF-BKG', on: on);
