#!/usr/bin/env python3
"""Round 2, follow-up f2: the phone hint on the four quick enquiry forms.

Usage: f2_apply.py <site_root>

What it changes (and nothing else), approved by the owner on 3 December:
  On /flights, /hotels, /transport and /group-tickets, the WhatsApp number box of the quick enquiry form
  uses the booking form's wording (/book/<package>, box #bkWa):
    the hint in the box (placeholder)   "03xx xxxxxxx"  ->  "03xx xxxxxxx or +92 3xx xxxxxxx"
    the error message under the box     "Please enter a valid WhatsApp number (03xx xxxxxxx)."
                                    ->  "Please enter a valid WhatsApp number (03xx xxxxxxx or +92 3xx xxxxxxx)."
  Only these words change. The check itself is not touched: assets/js/group-c.js (gcValidPK: at least
  10 digits, so 03xx..., +92 3xx... and overseas numbers pass) is only read, to prove the rule is the one
  the new wording describes. No script, <head> or other form changes. The Umrah visa form
  (/visas/saudi-arabia-umrah), the contact form and the planner keep their wording.
  One small style block in assets/css/site.css (between the f2 markers, appended after the approved design
  block): on phones up to 370 px wide the hint in these four boxes is set at 13 px. The wording is 31
  characters, about 231 px wide at 15 px (the size of these hints on phones, today and with C6); the box
  holds the screen width less 116 px up to 360 px (204 px at 320 px) and less 132 px from 361 px, where the
  page gutter grows (229 px at 361 px), so without the rule its end was cut ("... +92 3xx xx...") at 320 to
  362 px. At 13 px the hint is about 200 px. Under 320 px the size follows the screen width (about 10.5 px
  at 280 px), so the hint still fits. From 371 px the whole hint fits at the usual size (at least 8 px to
  spare) and nothing changes. The booking form keeps its own size (not in f2).

The script is idempotent (a second run changes no file) and works in two phases: every page is read and
checked first; nothing is written unless every page is exactly in today's state or already done.
"""
import pathlib
import sys

WORDING = "03xx xxxxxxx or +92 3xx xxxxxxx"          # the booking form's own placeholder
BOOKING_PROOF = 'id="bkWa" placeholder="%s"' % WORDING  # must be present on every /book/ page
OLD_HINT = "03xx xxxxxxx"
OLD_ERR = "Please enter a valid WhatsApp number (03xx xxxxxxx)."
NEW_ERR = "Please enter a valid WhatsApp number (%s)." % WORDING
RULE = "function gcValidPK(v){ var d=String(v||'').replace(/[^0-9]/g,''); return d.length>=10; }"

FORMS = {  # page -> (input id, error id)
    "flights/index.html": ("gcFlightWa", "gcFlightErr"),
    "hotels/index.html": ("gcHotelWa", "gcHotelErr"),
    "transport/index.html": ("gcTransportWa", "gcTransportErr"),
    "group-tickets/index.html": ("gcGroupWa", "gcGroupErr"),
}
ERR_STYLE = 'style="display:none;font-size:13.5px;font-weight:700;color:var(--err);margin-top:6px"'
CSS_START = "/* ==== round 2 f2: phone hint ==== */"
CSS_END = "/* ==== end round 2 f2 ==== */"
CSS_BLOCK = CSS_START + """
/* the phone hint (31 characters) fits its box on narrow phones: 13 px up to 370 px (the page gutter grows at
   361 px), smaller with the screen under 320 px; from 371 px it keeps the usual size */
@media (max-width:370px){#gcFlightWa::placeholder,#gcHotelWa::placeholder,#gcTransportWa::placeholder,#gcGroupWa::placeholder{font-size:13px}}
@media (max-width:319px){#gcFlightWa::placeholder,#gcHotelWa::placeholder,#gcTransportWa::placeholder,#gcGroupWa::placeholder{font-size:calc((100vw - 118px) / 15.5)}}
""" + CSS_END
APPROVED_END = "/* ==== end approved design ==== */"
# Pages that must keep today's wording (checked, never written)
UNTOUCHED = {
    "visas/saudi-arabia-umrah/index.html": 'id="vWa" placeholder="03xx xxxxxxx"',
    "contact/index.html": 'id="cPhone" placeholder="03xx xxxxxxx"',
    "plan/index.html": 'id="gpWa" placeholder="03xx xxxxxxx"',
}


def stop(msg):
    sys.stderr.write("f2_apply: STOP: %s\n" % msg)
    sys.exit(2)


def main(root):
    root = pathlib.Path(root)
    gc = root / "assets/js/group-c.js"
    if not gc.is_file() or gc.read_bytes().decode("utf-8").count(RULE) != 1:
        stop("assets/js/group-c.js does not hold the expected number check (gcValidPK, 10 digits or more)")
    books = sorted((root / "book").glob("*/index.html"))
    if not books:
        stop("no /book/ pages found")
    for b in books:
        if b.read_bytes().decode("utf-8").count(BOOKING_PROOF) != 1:
            stop("%s: the booking form's placeholder is not %r" % (b.relative_to(root), WORDING))
    for rel, proof in UNTOUCHED.items():
        if (root / rel).read_bytes().decode("utf-8").count(proof) != 1:
            stop("%s: expected %r (this page keeps its wording)" % (rel, proof))

    plan = {}
    for rel, (wa, err) in FORMS.items():
        p = root / rel
        if not p.is_file():
            stop("%s: missing" % rel)
        s = p.read_bytes().decode("utf-8")
        old_in = '<input type="tel" id="%s" placeholder="%s" ' % (wa, OLD_HINT)
        new_in = '<input type="tel" id="%s" placeholder="%s" ' % (wa, WORDING)
        old_er = '<p class="err" id="%s" %s>%s</p>' % (err, ERR_STYLE, OLD_ERR)
        new_er = '<p class="err" id="%s" %s>%s</p>' % (err, ERR_STYLE, NEW_ERR)
        for needle in ('id="%s"' % wa, 'id="%s"' % err, 'type="tel"'):
            if s.count(needle) != 1:
                stop("%s: %r found %d times, expected once" % (rel, needle, s.count(needle)))
        state = (s.count(old_in), s.count(new_in), s.count(old_er), s.count(new_er))
        if state == (1, 0, 1, 0):
            plan[p] = s.replace(old_in, new_in).replace(old_er, new_er)
        elif state == (0, 1, 0, 1):
            plan[p] = s
        else:
            stop("%s: the phone box is neither today's nor already done (old/new hint, old/new error = %s)"
                 % (rel, state))
        if s.count(WORDING) != state[1] + state[3]:
            stop("%s: the new wording appears elsewhere on the page" % rel)

    css_path = root / "assets/css/site.css"
    if not css_path.is_file():
        stop("assets/css/site.css: missing")
    css = css_path.read_bytes().decode("utf-8")
    if css.count(APPROVED_END) != 1:
        stop("site.css: the approved design block was not found once; this is not the stylesheet f2 builds on")
    marks = (css.count(CSS_START), css.count(CSS_END))
    if marks == (0, 0):
        cut = css.index(APPROVED_END) + len(APPROVED_END)
        if css[cut:].strip():
            # f2 is applied before the round-2 proposals (combine.py): after the approved design block
            # site.css holds nothing yet; anything else there means this is not the expected base
            stop("site.css: unexpected rules after the approved design block")
        plan[css_path] = css[:cut] + "\n" + CSS_BLOCK + "\n" + css[cut:].lstrip("\n")
    elif marks == (1, 1):
        a = css.index(CSS_START)
        b = css.index(CSS_END) + len(CSS_END)
        if b < a:
            stop("site.css: the f2 markers are in the wrong order")
        plan[css_path] = css[:a] + CSS_BLOCK + css[b:]
    else:
        stop("site.css: the f2 markers are not exactly once each (start, end = %s)" % (marks,))
    for t in ("→", "@import", "http"):
        if t in CSS_BLOCK:
            stop("CSS block holds %r" % t)

    changed = 0
    for p, s in plan.items():
        if p.read_bytes().decode("utf-8") != s:
            p.write_bytes(s.encode("utf-8"))
            changed += 1
    print("f2: %d pages changed, %d already done" % (changed, len(plan) - changed))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
