// Shared plumbing for the browser audits in this directory.
//
// These drive a real Chromium against a local build. They are not unit
// tests: they measure what a visitor's browser actually paints, which is
// the only way to catch the class of fault that has no error message —
// a focus ring that never draws, a page that keeps moving under
// prefers-reduced-motion, a tab stop nobody can see.
import { chromium } from '/opt/node22/lib/node_modules/playwright/index.mjs';
import { createHash } from 'node:crypto';

export const BASE = process.env.AUDIT_BASE || 'http://127.0.0.1:8099';

/// How long to wait for the app to paint. Flutter web boots slowly in a
/// cold headless browser; every value below 25s produced flaky runs.
export const BOOT_MS = Number(process.env.AUDIT_BOOT_MS || 27000);

export const hash = (buf) => createHash('sha1').update(buf).digest('hex').slice(0, 10);

export async function browser() {
  return chromium.launch({ args: ['--no-sandbox', '--lang=en-US'] });
}

/// A page that has finished painting.
///
/// `reduced: true` turns on prefers-reduced-motion, which after the
/// motion work makes the page completely still — and a still page is a
/// measuring instrument: any pixel that changes afterwards changed
/// because of what you did, not because something was animating.
export async function open(b, path, { width = 1440, height = 900, reduced = true, mobile = false } = {}) {
  const ctx = await b.newContext({
    viewport: { width, height },
    locale: 'en-US',
    reducedMotion: reduced ? 'reduce' : 'no-preference',
    isMobile: mobile,
    hasTouch: mobile,
    deviceScaleFactor: mobile ? 2 : 1,
  });
  const page = await ctx.newPage();
  const issues = [];
  page.on('console', (m) => {
    const t = m.text();
    if (/overflowed by|RenderFlex|Assertion|EXCEPTION/i.test(t)) issues.push(t.replace(/\s+/g, ' ').slice(0, 120));
  });
  page.on('pageerror', (e) => {
    const t = e.message.split('\n')[0];
    // gstatic is unreachable from some sandboxes; see README.md.
    if (!/gstatic|dynamically|unsplash/.test(t)) issues.push('ERR ' + t.slice(0, 100));
  });
  await page.goto(BASE + path, { waitUntil: 'domcontentloaded', timeout: 60000 });
  await page.waitForTimeout(BOOT_MS);
  return { ctx, page, issues };
}

/// Switch on Flutter's semantics tree so focus is mirrored into the DOM.
///
/// Read what it gives you with care: Flutter CLIPS semantics rects to the
/// viewport, so an off-screen control reports a clamped rect, and merged
/// nodes report an ancestor's label rather than the control's. Labels
/// from this are a hint, not an identification.
export async function enableSemantics(page) {
  await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
  await page.waitForTimeout(2200);
}

/// Scroll and let the momentum die before measuring.
///
/// Sampling too soon after a wheel event measures the scroll, not the
/// thing you are testing. The first version of the focus audit did this
/// and reported motion in both reduced and normal states.
export async function scroll(page, steps, dy = 600, settle = 900) {
  for (let i = 0; i < steps; i++) {
    await page.mouse.wheel(0, dy);
    await page.waitForTimeout(120);
  }
  await page.waitForTimeout(settle);
}
