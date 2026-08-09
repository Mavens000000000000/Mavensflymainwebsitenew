#!/usr/bin/env node
// Overflow and console errors across the widths this site is read at.
//
// Most of the traffic is a Pakistani Android phone. A lot of them are
// 360px wide and some are 320; the design work was done at 390. This
// walks each route at each width, scrolling end to end, and reports any
// RenderFlex overflow or console error.
//
// Run:  node tool/audit/viewports.mjs [route ...]
import { browser, open, scroll } from './lib.mjs';

const ROUTES = process.argv.slice(2).length ? process.argv.slice(2) : [
  '/', '/umrah-packages', '/package/umrah-executive-10', '/hotels', '/flights',
  '/transport', '/visas', '/contact', '/plan', '/tours', '/hajj-packages',
];
const WIDTHS = (process.env.AUDIT_WIDTHS || '360,320').split(',').map(Number);

const b = await browser();
let bad = 0;
for (const width of WIDTHS) {
  console.log(`\n=== ${width}px ===`);
  for (const route of ROUTES) {
    const { ctx, page, issues } = await open(b, route, { width, height: 800, mobile: true });
    await scroll(page, 10, 600);
    if (issues.length) bad++;
    console.log(`  ${route.padEnd(30)} ${issues.length ? [...new Set(issues)].slice(0, 2).join(' | ') : 'clean'}`);
    await ctx.close();
  }
}
await b.close();
process.exit(bad ? 1 : 0);
