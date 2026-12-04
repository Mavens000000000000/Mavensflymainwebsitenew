#!/usr/bin/env python3
"""Round 2, proposal C6: Forms on phones (audit findings M-078, M-079, M-080, M-131, M-183).

What it changes, and nothing else:

  1. One CSS block in assets/css/site.css between the C6 markers:
       - every button, text box, drop-down and text area uses the site typeface (M-131);
       - text boxes and drop-downs are 16 px at 900 px and narrower, so iPhones do not zoom (M-079);
       - the booking and visa forms can shrink to the screen; the file chooser fills its row, its button
         matches the outline buttons (2 px, 16 px, 48 px), the file name shows once, the "larger than
         600 KB" line waits until a file is too large, and the site's focus ring is drawn on it (M-078, M-009);
       - finger areas of at least 44 px for the top-bar phone number, breadcrumb links (zero weight, so a
         banner rule wins), the Umrah length row on /umrah-packages, service-card links and stand-alone
         text links, at 900 px and narrower (M-080); with keyboard focus the top-bar links, the text links and
         the links under every guide take today's box again, so the focus ring stays round the words (nothing
         moves; the service-card links too); a text link in a page note (inline-block, so padding would take room: the WhatsApp number on
         /destinations) gets the finger area from padding that a negative margin takes back, so the note keeps
         today's height, and takes today's box under keyboard focus;
       - the visa forms' duration list (#avTier) keeps today's 15 px: its labels end with the price, which
         lost its last digit at 16 px on 360 to 412 px phones;
       - round rule B10: hover colours reset on touch screens, no grey tap flash where a press state exists;
       - a forward button that cannot be used yet is the same navy at 60% (white label 4.2:1) and the
         planner shows the step's own sentence in grey while it waits; two-line button labels break
         evenly; planner tiles have 16 px corners at every width; the sending ring hangs left of the words;
         the planner's "could not send" screen puts the WhatsApp button right under the message.
  2. assets/js/mf-plan.js, the last block only (the click handler on the planner's "Send my trip plan"
     button, lines 116 to 122 of the file as it is live today): the planner now uses the same honest
     sending state as the booking and visa forms (MF.sendState) and reads the result of the save.
     MF.plan.collect, MF.plan.buildInquiry and MF.plan.submit are not touched: the planner saves
     exactly what it saves today.
  3. Five button labels that carry the phone number keep "+92 325 7359610" on one line: the two spaces
     inside the number become non-breaking (same visible words). plan/index.html (2 buttons),
     travel-assistant/index.html (2 buttons), assets/js/main.js (the payment band's button, one string).

No <head> is touched and no sentence changes. No new script file, no new network request. Idempotent:
a second run changes nothing. Fails loudly when a file does not look as expected.

Usage: c6_apply.py <site_root> [--dry]
"""
import os
import sys

ID = 'C6'
TITLE = 'Forms on phones'
CSS_START = '/* ==== round 2 %s: %s ==== */' % (ID, TITLE)
CSS_END = '/* ==== end round 2 %s ==== */' % ID


class Fail(Exception):
    pass


def need(cond, msg):
    if not cond:
        raise Fail(msg)


CSS = r'''
/* Audit M-078, M-079, M-080, M-131, M-183. Stylesheet only: with scripts off the forms behave as before. */
/* one typeface on every control */
button,input,select,textarea{font-family:inherit}
button,.btn,input,select,textarea,label,summary{touch-action:manipulation}
/* B10: these controls have a press state, so no grey tap flash */
button,.btn,input[type="file"]{-webkit-tap-highlight-color:transparent}
/* B10: on touch screens a tapped control returns to rest */
@media (hover:none){
  .btn-primary:hover{background:var(--ink800);box-shadow:none}
  .btn-outline:hover{background:transparent;color:var(--ink800)}
  .card.dark .btn-outline:hover{background:transparent;color:var(--gold300)}
  nav.main a:hover{color:var(--ink);text-decoration:none}
  .svc a.link:hover,.crumb a:hover{text-decoration:none}
}
/* a button that cannot be used yet: the same navy at 66% (white label 5.0:1); it does not react */
.btn:disabled{opacity:.66;cursor:not-allowed;box-shadow:none;transform:none}
.btn-primary:disabled:hover{background:var(--ink800);box-shadow:none}
/* two-line labels: centred, broken evenly */
.btn{text-align:center;text-wrap:balance}
.wstep .btn{padding-top:8px;padding-bottom:8px;line-height:1.3}
/* planner: while the button waits, the step's own sentence shows in grey (space kept, nothing jumps) */
@supports selector(:has(*)){
  #gpWizard .wstep .err{display:block;visibility:hidden}
  #gpWizard .wstep:has(.wnav .btn:disabled) .err{visibility:visible;color:var(--text2);font-weight:600}
}
#gpTypes button,#gpBudgets button{border-radius:16px}
#gpAdultsMinus,#gpAdultsPlus,#gpChildrenMinus,#gpChildrenPlus{font-size:20px;line-height:1}
/* booking and visa forms shrink to the screen; the browser's file chooser stays, drawn like the outline buttons */
.book-layout>*{min-width:0}
.upload .fileline{min-width:0}
.upload input[type="file"]{flex:1 1 100%;width:100%;max-width:100%;min-width:0;color:var(--text2);cursor:pointer;border-radius:10px}
.upload input[type="file"]::file-selector-button{font:inherit;font-size:16px;font-weight:700;color:var(--ink800);background:#fff;border:2px solid var(--ink800);border-radius:10px;min-height:48px;padding:0 16px;margin:0 12px 0 0;cursor:pointer;transition:transform var(--dur-fast) var(--ease-out)}
.upload input[type="file"]:active::file-selector-button{transform:scale(.97)}
@media (hover:hover){.upload input[type="file"]:hover::file-selector-button{background:var(--ink800);color:#fff}}
.upload input[type="file"]:focus-visible{outline:3px solid var(--gold500);outline-offset:2px}
/* the green line names the chosen file, so the browser's copy is hidden */
.upload .fileline:has(.picked:not(:empty)) input[type="file"]{color:transparent}
.upload .picked{min-width:0;overflow-wrap:anywhere}
.upload .picked:not(:empty){animation:fadeIn 180ms var(--ease-out) both}
/* the "larger than 600 KB" line waits until a file is too large (the scripts show it then) */
.upload .err{display:none;font-size:13.5px;font-weight:700;color:var(--err);margin-top:6px}
.copy-val{word-break:normal;overflow-wrap:anywhere}
/* sending: a small ring hung left of the words (still under reduced motion) */
.mf-send-note>p:first-child{position:relative;padding-left:26px}
.mf-send-note>p:first-child::before{content:"";position:absolute;left:0;top:.3em;width:16px;height:16px;box-sizing:border-box;border:2.5px solid var(--ink100);border-top-color:var(--gold500);border-radius:50%;animation:c6turn .9s linear infinite}
@keyframes c6turn{to{transform:rotate(360deg)}}
/* planner "could not send": the WhatsApp button right under the message */
.wstep .sub.mf-submit-err{margin-top:8px;color:var(--ink800)}
.wstep .mf-submit-err+.sheet-result{display:flex;flex-direction:column;margin-top:10px}
.wstep .mf-submit-err+.sheet-result #gpWaLink{order:1;margin:8px 0 12px}
.wstep .mf-submit-err+.sheet-result #gpSummaryText{order:2;margin-bottom:0}
#gpWizard h2[tabindex="-1"]:focus{outline:none}
@media (max-width:900px){
  /* 16 px fields so iPhones do not zoom; !important because 15 px is also written on the fields.
     Not the visa forms' duration list (#avTier): its labels end with the price, which at 16 px lost its last
     digit on 360 to 412 px phones where 15 px shows it whole; it keeps today's 15 px */
  input:not([type="file"]):not([type="checkbox"]):not([type="radio"]),select:not(#avTier),textarea{font-size:16px!important}
  input:not([type="file"]):not([type="checkbox"]):not([type="radio"]),textarea{line-height:26.25px!important}
  input::placeholder,textarea::placeholder{font-size:15px}
  input:placeholder-shown{text-overflow:ellipsis}
  /* 44 px finger areas on links that stand on their own line: the area grows, nothing moves */
  .topbar .container>a{padding:12px 0;margin:-8px 0}
  :where(.crumb) a{padding:14px 5px;margin:-14px -5px}
  .svc a.link{padding:8px 0;margin:-2px 0}
  main br+a:not([class]),.guide-row span>a:not([class]),.contact-rows a:not([class]),.office-grid a:not([class]),.tool-note a:not([class]),.fee-table td>a:not([class]),.fine:not([data-r2] .fine) a[href^="tel:"]:only-of-type,main p>a[href*="wa.me"]:not([class]):only-of-type{padding:13px 0}
  /* with keyboard focus these links take today's box again, so the focus ring sits round the words and not
     across the lines above and below or off the top of the screen; nothing moves (the padding of a link inside
     a line, and the top bar's padding against its negative margin, take no room) */
  .topbar .container>a:focus-visible{padding:4px 0;margin:0}
  .svc a.link:focus-visible{padding:6px 0;margin:0}
  :is(main br+a:not([class]),.guide-row span>a:not([class]),.contact-rows a:not([class]),.office-grid a:not([class]),.tool-note a:not([class]),.fine:not([data-r2] .fine) a[href^="tel:"]:only-of-type,main p>a[href*="wa.me"]:not([class]):only-of-type,.article-wrap p:has(>a[href="/guides"]:first-child)>a):not(.pkg-note>a):focus-visible{padding-top:0;padding-bottom:0}
  /* a link in a page note is inline-block with 4 px padding today, so padding takes room there: a negative margin
     takes the extra 9 px back (the note keeps today's height, nothing below it moves), and with keyboard focus it
     takes today's box again (the /destinations note's WhatsApp number) */
  .pkg-note>a:is(main br+a:not([class]),main p>a[href*="wa.me"]:not([class]):only-of-type){margin-top:-9px;margin-bottom:-9px}
  .pkg-note>a:is(main br+a:not([class]),main p>a[href*="wa.me"]:not([class]):only-of-type):focus-visible{padding:4px 0;margin:0}
  /* the row of Umrah lengths only (links inside sentences are left alone) */
  .pkg-note:has(>a[data-goto][href$="-days-umrah"]){line-height:44px}
  .pkg-note:has(>a[data-goto][href$="-days-umrah"])>a{display:inline;padding:12px 0;white-space:nowrap}
  /* the four links under every guide, on two even lines */
  .article-wrap p:has(>a[href="/guides"]:first-child){line-height:46px!important;text-wrap:balance}
  .article-wrap p:has(>a[href="/guides"]:first-child)>a{padding:13px 0}
}
@media (max-width:480px){
  .wnav .spacer{display:none}
  .wnav .btn{flex:1 1 auto;padding-left:16px;padding-right:16px}
}
@media (max-width:400px){
  .upload{padding:16px}
  .upload input[type="file"]::file-selector-button{padding:0 12px;margin-right:10px}
}
'''

# ---- assets/js/mf-plan.js: the last block only -----------------------------------------------------
JS_OLD = '''  document.querySelectorAll('[data-gp-next="5"]').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var summary = $('gpSummaryText');
      if (!summary || !summary.textContent) { return; } /* group-g.js did not advance */
      MF.plan.submit();
    });
  });
})();
'''

JS_NEW = '''  /* Round 2 C6 (audit M-183): the last step said "Plan received" whether
     or not the plan was saved. It now uses the booking form's honest
     sending state (MF.sendState): "Sending..." until the save answers,
     "Plan received" only after it, a plain message when it fails. The
     page's own WhatsApp button (#gpWaLink) carries the whole plan and is
     the way out. Nothing here may stop the plan being sent; with no
     wiring (local, staging) the screen stays exactly as before. */
  function planNotSent(stepEl) {
    var h = stepEl.querySelector('h2'), sub = stepEl.querySelector('.sub');
    if (h) { h.textContent = 'We could not send your plan'; }
    if (sub) {
      sub.textContent = 'Your plan is still on this page. Please send it to us on WhatsApp with the button below. Your plan goes with the message.';
      sub.className = 'sub mf-submit-err';
      sub.setAttribute('role', 'alert');
    }
    /* the heading goes to the top of the screen, just under the sticky header, so the
       message and the WhatsApp button below it are in view on a small phone */
    var hd = document.querySelector('header.site');
    if (h) { h.style.scrollMarginTop = ((hd ? hd.getBoundingClientRect().height : 0) + 12) + 'px'; }
    if (h && h.scrollIntoView) { h.scrollIntoView({ block: 'start' }); }
  }
  /* saved: move focus to the new heading so a screen reader says "Plan received" */
  function planReceived(stepEl) {
    var h = stepEl.querySelector('h2');
    if (h && h.focus) { h.setAttribute('tabindex', '-1'); h.focus({ preventScroll: true }); }
  }
  document.querySelectorAll('[data-gp-next="5"]').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var summary = $('gpSummaryText');
      if (!summary || !summary.textContent) { return; } /* group-g.js did not advance */
      var stepEl = document.querySelector('#gpWizard .wstep[data-step="6"]');
      var st = null, live = false;
      try {
        live = !!(MF.writesPossible && MF.writesPossible());
        if (live && MF.sendState && stepEl && stepEl.classList.contains('show')) {
          var wa = $('gpWaLink');
          st = MF.sendState(stepEl, {
            sending: 'Sending your plan\\u2026',
            keep: 'Please keep this page open until it says \\u201cPlan received\\u201d.',
            slow: 'This is taking longer than usual. Your plan is not confirmed yet. Keep this page open, or send it to us on WhatsApp now.',
            waLabel: 'Send on WhatsApp',
            waHref: (wa && wa.href) || 'https://wa.me/923257359610'
          });
        }
      } catch (e) { st = null; }
      var finish = function (saved) {
        try { if (st) { st.end(); } } catch (e) { /* the save result stands */ }
        try {
          if (live && stepEl) { if (saved === true) { if (st) { planReceived(stepEl); } } else { planNotSent(stepEl); } }
        } catch (e2) { /* keep the page's own screen */ }
      };
      MF.plan.submit().then(finish, function () { finish(false); });
    });
  });
})();
'''


def apply_css(root, dry):
    path = os.path.join(root, 'assets', 'css', 'site.css')
    css = open(path, encoding='utf-8', newline='').read()
    need('/* ==== end approved design ==== */' in css, 'approved design block not found in site.css')
    for token in ('--ink800:', '--ink100:', '--gold500:', '--text2:', '--dur-fast:', '--ease-out:'):
        need(token in css, 'token %s missing from site.css' % token)
    # the rules this block builds on must be the ones it was written against
    for rule in ('.book-layout{display:grid;grid-template-columns:1fr;gap:24px;align-items:start}',
                 '.upload input[type="file"]{font:inherit;font-size:14px;min-height:44px}',
                 '.upload .fileline{display:flex;gap:10px;align-items:center;margin-top:10px;flex-wrap:wrap}',
                 '.mf-sending>*:not(h2):not(.mf-send-note){display:none!important}',
                 '.mf-submit-err{margin-top:18px;padding:14px 16px;border:1.5px solid var(--err)',
                 '@keyframes fadeIn{from{opacity:0;transform:translateY(4px)}to{opacity:1;transform:none}}',
                 '.topbar a{color:#fff;text-decoration:none;font-weight:600;padding:4px 0}',
                 '.pkg-note a{color:var(--ink800);font-weight:600;padding:4px 0;display:inline-block}',
                 '.wnav{display:flex;gap:12px;margin-top:24px;flex-wrap:wrap}',
                 '.copy-val{display:block;font-size:15px;font-weight:800;word-break:break-all}',
                 '.svc a.link{font-weight:700;color:var(--ink800);text-decoration:none;padding:6px 0;display:inline-block}',
                 '*,*::before,*::after{animation:none!important;transition:none!important;scroll-behavior:auto!important}'):
        need(rule in css, 'stylesheet rule not as expected: %s' % rule[:70])
    block = CSS_START + CSS.rstrip('\n') + '\n' + CSS_END + '\n'
    need('→' not in block, 'arrow character in CSS')
    need('gradient' not in block and 'http' not in block and '@import' not in block, 'unexpected content in CSS block')
    if CSS_START in css:
        need(css.count(CSS_START) == 1 and css.count(CSS_END) == 1, 'C6 markers not exactly once')
        a = css.index(CSS_START)
        b = css.index(CSS_END) + len(CSS_END)
        if css[b:b + 1] == '\n':
            b += 1
        new = css[:a] + block + css[b:]
    else:
        need(CSS_END not in css, 'C6 end marker without start marker')
        new = css + ('' if css.endswith('\n') else '\n') + block
    changed = new != css
    if changed and not dry:
        open(path, 'w', encoding='utf-8', newline='').write(new)
    return changed, len(block.encode('utf-8'))


def apply_js(root, dry):
    path = os.path.join(root, 'assets', 'js', 'mf-plan.js')
    js = open(path, encoding='utf-8', newline='').read()
    need('\r' not in js, 'mf-plan.js has unexpected line endings')
    has_old = js.endswith(JS_OLD)
    has_new = js.endswith(JS_NEW)
    need(has_old != has_new, 'mf-plan.js: last block is neither today\'s nor C6\'s')
    need(js.count("querySelectorAll('[data-gp-next=\"5\"]')") == 1, 'mf-plan.js: more than one handler on the send button')
    need('MF.plan.submit = function () {' in js and 'MF.plan.buildInquiry = function (v) {' in js, 'mf-plan.js: save functions not found')
    if has_new:
        return False
    new = js[:-len(JS_OLD)] + JS_NEW
    # nothing above the last block may change: what the planner saves is decided there
    need(new[:len(js) - len(JS_OLD)] == js[:len(js) - len(JS_OLD)], 'mf-plan.js: text above the last block would change')
    need('→' not in JS_NEW, 'arrow character in new script text')
    if not dry:
        open(path, 'w', encoding='utf-8', newline='').write(new)
    return True


# ---- phone numbers inside button labels stay on one line (same visible words; the spaces become
#      non-breaking). Text-wrap balance otherwise may break "+92 325 7359610" in two on a phone.
LABELS = [
    ('plan/index.html',
     'rel="noopener">Open WhatsApp +92 325 7359610</a>',
     'rel="noopener">Open WhatsApp +92&nbsp;325&nbsp;7359610</a>'),
    ('plan/index.html',
     'style="width:100%">WhatsApp +92 325 7359610</a>',
     'style="width:100%">WhatsApp +92&nbsp;325&nbsp;7359610</a>'),
    ('travel-assistant/index.html',
     'rel="noopener">Chat with us \u2014 +92 325 7359610</a>',
     'rel="noopener">Chat with us \u2014 +92&nbsp;325&nbsp;7359610</a>'),
    ('travel-assistant/index.html',
     'style="width:100%">Chat with us \u2014 +92 325 7359610</a>',
     'style="width:100%">Chat with us \u2014 +92&nbsp;325&nbsp;7359610</a>'),
    ('assets/js/main.js',
     'rel="noopener">WhatsApp +92 325 7359610</a></div>\';',
     'rel="noopener">WhatsApp +92\\u00a0325\\u00a07359610</a></div>\';'),
]


def apply_labels(root, dry):
    texts, changed = {}, []
    for rel, old, new in LABELS:
        path = os.path.join(root, rel)
        s = texts.get(rel)
        if s is None:
            s = open(path, encoding='utf-8', newline='').read()
        n_old, n_new = s.count(old), s.count(new)
        need((n_old, n_new) in ((1, 0), (0, 1)), '%s: button label not found exactly once (%d today, %d done)' % (rel, n_old, n_new))
        if n_old:
            if rel.endswith('.html'):
                need(s.index(old) > s.index('</head>'), '%s: label inside <head>' % rel)
            s = s.replace(old, new)
        texts[rel] = s
    for rel, s in texts.items():
        path = os.path.join(root, rel)
        if open(path, encoding='utf-8', newline='').read() != s:
            changed.append(rel)
            if not dry:
                open(path, 'w', encoding='utf-8', newline='').write(s)
    return changed


def check_page(root):
    """The planner page must carry what the new block relies on. Read only."""
    s = open(os.path.join(root, 'plan', 'index.html'), encoding='utf-8', newline='').read()
    need(s.count('<div class="wstep" data-step="6">') == 1, 'plan page: last step not found exactly once')
    step = s[s.index('<div class="wstep" data-step="6">'):]
    step = step[:step.index('</form>')]
    need('<h2>Plan received</h2>' in step, 'plan page: heading of the last step not as expected')
    need(step.count('<p class="sub">') == 1, 'plan page: last step does not have exactly one .sub paragraph')
    need('id="gpWaLink"' in step and 'id="gpSummaryText"' in step, 'plan page: WhatsApp button or summary missing')
    need('id="gpWizard"' in s, 'plan page: wizard not found')
    for src in ('mf-firebase.js', 'mf-plan.js'):
        need('/assets/js/%s' % src in s, 'plan page does not load %s' % src)
    need(s.index('/assets/js/mf-firebase.js') < s.index('/assets/js/mf-plan.js'), 'plan page: script order not as expected')


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    dry = '--dry' in sys.argv
    if len(args) != 1:
        print(__doc__)
        return 2
    root = os.path.abspath(args[0])
    try:
        need(os.path.isfile(os.path.join(root, 'assets', 'css', 'site.css')), 'not a site root: %s' % root)
        fb = open(os.path.join(root, 'assets', 'js', 'mf-firebase.js'), encoding='utf-8').read()
        need('MF.sendState = function (root, opts) {' in fb and 'MF.writesPossible = function () {' in fb,
             'mf-firebase.js has no MF.sendState / MF.writesPossible (the honest sending state must be live first)')
        check_page(root)
        css_changed, css_bytes = apply_css(root, dry)
        js_changed = apply_js(root, dry)
        labels = apply_labels(root, dry)
    except Fail as e:
        print('FAILED: %s' % e)
        return 1
    print('%s: stylesheet block %d bytes, %s; mf-plan.js last block %s; button labels %s'
          % (ID, css_bytes, ('would change' if dry else 'changed') if css_changed else 'unchanged',
             ('would change' if dry else 'changed') if js_changed else 'unchanged',
             (', '.join(labels) + (' would change' if dry else ' changed')) if labels else 'unchanged'))
    return 0


if __name__ == '__main__':
    sys.exit(main())
