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
  the new wording describes. No script, style, <head> or other form changes. The Umrah visa form
  (/visas/saudi-arabia-umrah), the contact form and the planner keep their wording.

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
