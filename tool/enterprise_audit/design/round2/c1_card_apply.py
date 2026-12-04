#!/usr/bin/env python3
"""Round 2, C1 second step: the booking page's package card is in the page from the start.

Why: on the three booking pages (/book/umrah-economy-15, /book/umrah-executive-10, /book/umrah-vip-7)
main.js draws the package card into the empty <div id="bkPkgCard"></div> at load (fillBook ->
renderPkgCard). When main.js runs after the first paint, the card appears above the 'Package' field and
pushes the form down. C1's shorter banner brings that field into the first screen, so the jump became
visible (Lighthouse 0.098 on a 412 x 823 phone; today's site already jumps on a tablet when main.js is late).

What it changes, and nothing else:
  1. On each of the three booking pages, the empty card holder is filled with exactly the markup main.js
     draws there at load. The markup is not typed here: it is computed by running main.js itself (the copy
     in this checkout, as this step leaves it) in Node's vm with a minimal page stub for that page's package
     (<body data-page-key="book" data-book-id="...">), and taking the string main.js writes into #bkPkgCard.
     At load, main.js's first draw replaces the card with identical content, so the page after load looks
     as it does today; choosing another package still redraws the card.
  2. assets/js/main.js, renderPkgCard only: the card photograph gets loading="lazy" (one attribute; the
     markup in the page carries it too, so the two stay identical). Without it the photograph in the page
     is fetched as soon as the page arrives, beside the banner photograph, and Lighthouse showed the largest
     paint (the banner) later than on dfb076e: +0.30 s on /book/umrah-economy-15 and +0.75 s on
     /book/umrah-vip-7 (medians of 5 alternated runs, 4 December). With loading="lazy" the browser fetches
     it once the page is laid out; the card is in or near the first screen, so it still loads at once.

The card photograph already has its space kept before it arrives: site.css gives `.pkg-card img`
width:100% and aspect-ratio:16/8 (the box shown today; the photograph is cropped into it with
object-fit:cover), so the photograph arriving moves nothing. This step checks that rule is there.

Run by combine.py as part of C1, after C4 and before S1 (main.js is final by then; S1 stays last and
keeps this photograph a plain JPEG, because main.js draws the same photograph on the page).
No <head> is touched and no word changes. Idempotent: a second run changes nothing. Stops, writing
nothing, when a booking page or main.js does not look as expected.

Usage: c1_card_apply.py <site_root> [--dry]
"""
import os
import subprocess
import sys

PAGES = ['umrah-economy-15', 'umrah-executive-10', 'umrah-vip-7']
EMPTY = '<div id="bkPkgCard"></div>'
# renderPkgCard's photograph, today and with loading="lazy"
IMG_OLD = """'<div class="pkg-card"><img src="'+p.img+'" alt="'+p.alt+'"><div class="pkg-card-body">"""
IMG_NEW = """'<div class="pkg-card"><img src="'+p.img+'" alt="'+p.alt+'" loading="lazy"><div class="pkg-card-body">"""
PHOTO_RULE = '.pkg-card img{width:100%;aspect-ratio:16/8;object-fit:cover}'

# Runs the checkout's main.js in Node's vm for one booking page and prints what main.js writes into #bkPkgCard.
# The stub is only what main.js touches while it starts: elements that accept any property, a body that
# carries the page's data attributes, and no-op browser objects. Nothing in main.js is copied or changed.
DERIVE_JS = r'''
const vm = require('vm'), fs = require('fs');
const bookId = process.argv[1];   // main.js arrives on stdin
const els = {};
const METHODS = new Set(['addEventListener', 'removeEventListener', 'appendChild', 'removeChild', 'insertBefore',
  'setPointerCapture', 'releasePointerCapture', 'focus', 'blur', 'click', 'scrollIntoView', 'remove', 'select',
  'insertAdjacentHTML', 'replaceChildren', 'dispatchEvent', 'setSelectionRange', 'reset', 'submit']);
function el(name, attrs) {
  const store = { style: {}, dataset: {}, children: [], options: [] };
  attrs = attrs || {};
  const cl = new Set();
  return new Proxy({}, {
    get(t, k) {
      if (k in store) return store[k];
      if (k === '__name') return name;
      if (k === 'classList') return { add: (...a) => a.forEach((x) => cl.add(x)), remove: (...a) => a.forEach((x) => cl.delete(x)),
        toggle: (x, f) => { const on = f === undefined ? !cl.has(x) : !!f; on ? cl.add(x) : cl.delete(x); return on; }, contains: (x) => cl.has(x) };
      if (k === 'getAttribute') return (a) => (a in attrs ? attrs[a] : null);
      if (k === 'setAttribute') return (a, v) => { attrs[a] = String(v); };
      if (k === 'hasAttribute') return (a) => a in attrs;
      if (k === 'removeAttribute') return (a) => { delete attrs[a]; };
      if (k === 'querySelectorAll' || k === 'getElementsByTagName' || k === 'getElementsByClassName') return () => [];
      if (k === 'querySelector' || k === 'closest') return () => null;
      if (k === 'getBoundingClientRect') return () => ({ top: 0, left: 0, right: 0, bottom: 0, width: 0, height: 0 });
      if (METHODS.has(k)) return () => undefined;
      return undefined;
    },
    set(t, k, v) { store[k] = v; return true; },
  });
}
const body = el('body', { 'data-page-key': 'book', 'data-book-id': bookId });
const noop = () => undefined;
const document = new Proxy({}, { get(t, k) {
  if (k === 'getElementById') return (id) => (els[id] = els[id] || el(id));
  if (k === 'body') return body;
  if (k === 'documentElement') return el('html');
  if (k === 'querySelectorAll' || k === 'getElementsByTagName' || k === 'getElementsByClassName') return () => [];
  if (k === 'querySelector') return () => null;
  if (k === 'createElement') return (n) => el(n);
  if (k === 'addEventListener' || k === 'removeEventListener') return noop;
  if (k === 'readyState') return 'loading';
  return undefined;
} });
const sandbox = { document, console, encodeURIComponent, decodeURIComponent, parseInt, parseFloat, isNaN, Math, JSON, Date, String, Number, Array, Object, RegExp };
Object.assign(sandbox, {
  location: { pathname: '/book/' + bookId, search: '', hash: '', href: 'http://127.0.0.1/book/' + bookId },
  history: { replaceState: noop, pushState: noop }, navigator: { userAgent: 'node' },
  addEventListener: noop, removeEventListener: noop, scrollTo: noop, setTimeout: noop, clearTimeout: noop,
  requestAnimationFrame: noop, matchMedia: () => ({ matches: false, addEventListener: noop, addListener: noop }),
  getComputedStyle: () => ({}),
});
sandbox.window = sandbox; sandbox.self = sandbox;
vm.createContext(sandbox);
vm.runInContext(fs.readFileSync(0, 'utf8'), sandbox, { filename: 'main.js' });
const card = els.bkPkgCard && els.bkPkgCard.innerHTML;
if (typeof card !== 'string' || !card) { console.error('main.js did not draw #bkPkgCard for ' + bookId); process.exit(2); }
process.stdout.write(JSON.stringify({ card, crumb: els.bCrumb && els.bCrumb.textContent, select: els.bkPkg && els.bkPkg.value }));
'''


class Fail(Exception):
    pass


def need(cond, msg):
    if not cond:
        raise Fail(msg)


def derive(main_js_text, book_id):
    """The markup main.js writes into #bkPkgCard on /book/<book_id> at load, from main.js itself."""
    import json
    r = subprocess.run(['node', '-e', DERIVE_JS, book_id], input=main_js_text, capture_output=True, text=True, timeout=60)
    need(r.returncode == 0, 'running main.js for %s failed: %s' % (book_id, (r.stderr or r.stdout).strip()[-400:]))
    out = json.loads(r.stdout)
    need(out['select'] == book_id, 'main.js did not select package %s (got %r)' % (book_id, out['select']))
    return out['card'], out['crumb']


def check_card(card, page):
    """The drawn card must be the plain card markup: one photograph, no script, no <head> matter."""
    need(card.startswith('<div class="pkg-card"><img src="/assets/') and card.endswith('</a></div></div>') and ' loading="lazy">' in card,
         '%s: card markup does not look like the package card: %s' % (page, card[:80]))
    need(card.count('<img ') == 1 and '<script' not in card.lower() and '\n' not in card and 'bkPkgCard' not in card,
         '%s: unexpected content in the card markup' % page)
    need(card.count('<div') == card.count('</div>'), '%s: card markup is not balanced' % page)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    dry = '--dry' in sys.argv
    if len(args) != 1:
        sys.exit(__doc__)
    root = os.path.abspath(args[0])
    try:
        css_path = os.path.join(root, 'assets', 'css', 'site.css')
        need(os.path.isfile(css_path), 'not a site root: %s' % root)
        need(PHOTO_RULE in open(css_path, encoding='utf-8').read(), 'site.css: the card photograph rule is not as expected: %s' % PHOTO_RULE)
        main_js = os.path.join(root, 'assets', 'js', 'main.js')
        js_old = open(main_js, encoding='utf-8', newline='').read()
        need(js_old.count("$('bkPkgCard').innerHTML=") == 1 and js_old.count('function renderPkgCard(){') == 1,
             'main.js: renderPkgCard does not draw #bkPkgCard as expected')
        n_old, n_new = js_old.count(IMG_OLD), js_old.count(IMG_NEW)
        need((n_old, n_new) in ((1, 0), (0, 1)), 'main.js: the card photograph in renderPkgCard is not as expected (%d today, %d done)' % (n_old, n_new))
        js = js_old.replace(IMG_OLD, IMG_NEW)
        need('renderPkgCard(); renderSummary(); showStep(1);' in js_old, 'main.js: fillBook does not draw the card at load as expected')
        # exactly the three booking pages hold the card
        holders = []
        for dp, dn, fn in os.walk(root):
            dn[:] = [d for d in dn if d not in ('.git', 'node_modules')]
            for f in fn:
                if f.endswith('.html') and 'id="bkPkgCard"' in open(os.path.join(dp, f), encoding='utf-8').read():
                    holders.append(os.path.relpath(os.path.join(dp, f), root).replace(os.sep, '/'))
        need(sorted(holders) == sorted('book/%s/index.html' % p for p in PAGES),
             'the card holder is on unexpected pages: %s' % sorted(holders))
        writes, done = [], 0
        for page in PAGES:
            path = os.path.join(root, 'book', page, 'index.html')
            s = open(path, encoding='utf-8', newline='').read()
            head, sep, body = s.partition('</head>')
            need(sep and head.count('<body') == 0, '%s: </head> not found where expected' % page)
            need(body.count('<body data-page-key="book" data-tab="packages" data-book-id="%s">' % page) == 1,
                 '%s: <body> does not name this booking page' % page)
            need(body.count('id="bkPkgCard"') == 1, '%s: card holder not found exactly once' % page)
            card, crumb = derive(js, page)
            check_card(card, page)
            need(('<span id="bCrumb">%s</span>' % crumb) in body, '%s: page and main.js disagree on the package name (%r)' % (page, crumb))
            filled = '<div id="bkPkgCard">%s</div>' % card
            if filled in body:
                need(body.count(filled) == 1, '%s: card written more than once' % page)
                done += 1
                continue
            need(body.count(EMPTY) == 1, '%s: the card holder is neither empty nor the card main.js draws' % page)
            new = head + sep + body.replace(EMPTY, filled)
            need(new.partition('</head>')[0] == head, '%s: <head> would change' % page)
            writes.append((path, new))
    except Fail as e:
        print('C1 card FAILED: %s' % e)
        return 1
    if not dry:
        if js != js_old:
            open(main_js, 'w', encoding='utf-8', newline='').write(js)
        for path, new in writes:
            open(path, 'w', encoding='utf-8', newline='').write(new)
    print('C1 card: %d booking pages %s, %d already done; main.js card photograph %s; the card markup is what main.js draws there at load'
          % (len(writes), 'would change' if dry else 'changed', done,
             'unchanged' if js == js_old else ('would get' if dry else 'gets') + ' loading="lazy"'))
    return 0


if __name__ == '__main__':
    sys.exit(main())
