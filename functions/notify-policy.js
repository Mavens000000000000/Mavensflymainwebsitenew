/**
 * When a WhatsApp may be sent, and when it must wait (quiet hours).
 *
 * A supplier who gets a request ping at 02:40 mutes the number, and a
 * muted supplier is worse than a slow one. Quiet hours are configured by
 * the owner in settings/integrations:
 *
 *   quietFrom: 22   // hour 0–23, Pakistan time
 *   quietTo:   8
 *
 * Both unset (or equal) means no quiet hours. The window may cross
 * midnight — 22 → 8 is the normal case — and that is exactly the case a
 * naive `from <= h && h < to` gets wrong, so it is the case the tests
 * pin down.
 *
 * All decisions are made in Asia/Karachi (+5, no DST), because that is
 * where every supplier on this desk sleeps. Server clocks are UTC.
 */

const PKT_OFFSET_HOURS = 5;

/** The hour (0–23) in Pakistan for a UTC timestamp. */
function pktHour(nowMs) {
  return (new Date(nowMs).getUTCHours() + PKT_OFFSET_HOURS) % 24;
}

/** True when vendor messages must be held rather than sent. */
function inQuietHours(settings, nowMs) {
  const from = Number((settings || {}).quietFrom);
  const to = Number((settings || {}).quietTo);
  if (!Number.isFinite(from) || !Number.isFinite(to)) return false;
  if (from === to) return false; // a zero-length window is "off"
  const h = pktHour(nowMs);
  // 22 → 8 wraps midnight; 13 → 17 does not.
  return from < to ? h >= from && h < to : h >= from || h < to;
}

/**
 * The next moment sending is allowed, as epoch ms.
 *
 * Used to stamp `sendAfter` on a deferred message so the hourly sweep
 * can release it without recomputing the policy.
 */
function quietHoursEndMs(settings, nowMs) {
  if (!inQuietHours(settings, nowMs)) return nowMs;
  const to = Number(settings.quietTo) % 24;
  const d = new Date(nowMs);
  const end = new Date(Date.UTC(
    d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate(),
    to - PKT_OFFSET_HOURS, 0, 0));
  while (end.getTime() <= nowMs) end.setUTCDate(end.getUTCDate() + 1);
  return end.getTime();
}

/**
 * Whether MavensFly staff should be pinged when this vendor files a
 * quote. Per-vendor override wins; the Integrations default is the
 * fallback; silence means no.
 */
function shouldNotifyOnQuote(vendor, settings) {
  if (vendor && typeof vendor.notifyOnQuote === "boolean") {
    return vendor.notifyOnQuote;
  }
  return (settings || {}).notifyOnQuote === true;
}

module.exports = {
  inQuietHours,
  quietHoursEndMs,
  shouldNotifyOnQuote,
  pktHour,
  PKT_OFFSET_HOURS,
};
