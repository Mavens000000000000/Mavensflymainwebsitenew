#!/usr/bin/env python3
"""Round 2, proposal C6: Forms on phones (audit findings M-078, M-079, M-080, M-131, M-183).

What it changes, and nothing else:

  1. One CSS block in assets/css/site.css between the C6 markers:
       - every button, text box, drop-down and text area uses the site typeface (M-131);
       - text boxes and drop-downs are 16 px at 900 px and narrower, so iPhones do not zoom (M-079);
       - the booking and visa forms can shrink to the screen; the file chooser fills its row and its
         button is drawn in the site's outline style (M-078);
       - finger areas of at least 44 px for the top-bar phone number, breadcrumb links, package-length
         links, service-card links and stand-alone text links, at 900 px and narrower (M-080);
       - a forward button that cannot be used yet is dimmed; the planner's two-line option tiles get
         16 px corners on phones; a small turning ring beside the "Sending ..." message.
  2. assets/js/mf-plan.js, the last block only (the click handler on the planner's "Send my trip plan"
     button, lines 116 to 122 of the file as it is live today): the planner now uses the same honest
     sending state as the booking and visa forms (MF.sendState) and reads the result of the save.
     MF.plan.collect, MF.plan.buildInquiry and MF.plan.submit are not touched: the planner saves
     exactly what it saves today.

No HTML file is edited, so every <head> and every sentence on every page stays as it is. No new script
file, no new network request. Idempotent: a second run changes nothing. Fails loudly when the stylesheet
or the script does not look as expected.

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
/* Audit M-078, M-079, M-080, M-131 and the look of M-183. CSS only: with scripts off the forms behave as before. */
/* 1. one typeface on every control: buttons do not inherit the page font unless told to */
button,input,select,textarea{font-family:inherit}
button,.btn,input,select,textarea,label,summary{touch-action:manipulation}
/* 2. a forward button that cannot be used yet looks it */
.btn:disabled{opacity:.45;cursor:not-allowed;box-shadow:none;transform:none}
/* a label that runs to two lines is centred and keeps air above and below (one-line buttons stay 48 px) */
.btn{text-align:center}
.wstep .btn{padding-top:8px;padding-bottom:8px}
/* 3. the booking and visa forms may shrink to the screen. The browser's own file chooser stays (no script, saves
      untouched); it fills its row and its button is drawn like the site's outline buttons. */
.book-layout>*{min-width:0}
.upload .fileline{min-width:0}
.upload input[type="file"]{flex:1 1 100%;width:100%;max-width:100%;min-width:0;color:var(--text2);cursor:pointer;border-radius:10px}
.upload input[type="file"]::file-selector-button{font:inherit;font-size:14.5px;font-weight:700;color:var(--ink800);background:#fff;border:1.5px solid var(--ink800);border-radius:10px;min-height:44px;padding:0 14px;margin:0 12px 0 0;cursor:pointer;transition:transform var(--dur-fast) var(--ease-out)}
.upload input[type="file"]:active::file-selector-button{transform:scale(.97)}
@media (hover:hover){.upload input[type="file"]:hover::file-selector-button{background:var(--ink800);color:#fff}}
.upload .picked{min-width:0;overflow-wrap:anywhere}
.upload .picked:not(:empty){animation:fadeIn 180ms var(--ease-out) both}
/* bank details break between words first, inside a long number only when they must */
.copy-val{word-break:normal;overflow-wrap:anywhere}
/* 4. sending (booking, visa, planner): a small ring turns while the save is in flight; reduced motion leaves it still */
.mf-send-note>p:first-child::before{content:"";display:inline-block;width:16px;height:16px;margin-right:10px;vertical-align:-2px;border:2.5px solid var(--ink100);border-top-color:var(--gold500);border-radius:50%;animation:c6turn .9s linear infinite}
@keyframes c6turn{to{transform:rotate(360deg)}}
/* the planner's "could not send" message reuses the booking form's error box */
.wstep .sub.mf-submit-err{margin-top:14px;color:var(--ink800)}
/* 5. phones and tablets */
@media (max-width:900px){
  /* under 16 px an iPhone zooms the page when a field is tapped; !important because 15 px is also written on the fields */
  input:not([type="file"]):not([type="checkbox"]):not([type="radio"]),select,textarea{font-size:16px!important}
  /* boxes keep their height (their line was 1.75 x 15 px); the grey example text keeps its size, so none is cut shorter */
  input:not([type="file"]):not([type="checkbox"]):not([type="radio"]),textarea{line-height:26.25px!important}
  input::placeholder,textarea::placeholder{font-size:15px}
  input:placeholder-shown{text-overflow:ellipsis}
  /* two-line option tiles in the planner: the pill radius made them ovals */
  #gpTypes button,#gpBudgets button{border-radius:16px}
  /* finger areas of 44 px. A link on a line of its own: the area grows, nothing moves */
  .topbar .container>a{padding:12px 0;margin:-8px 0}
  .crumb a{padding:14px 6px;margin:-14px -6px}
  .svc a.link{padding:8px 0;margin:-2px 0}
  main br+a:not([class]),.guide-row span>a:not([class]),.contact-rows a:not([class]),.office-grid a:not([class]),.tool-note a:not([class]),.fee-table td>a:not([class]),.fine a[href^="tel:"]:only-of-type,main p>a[href*="wa.me"]:not([class]):only-of-type{padding:13px 0}
  /* links side by side in a wrapped line: the line itself opens up */
  .pkg-note a{display:inline-flex;align-items:center;justify-content:center;min-width:44px;min-height:44px;padding:0}
  /* the four links under every guide; a browser without :has() keeps the row as it was */
  .article-wrap p:has(>a[href="/guides"]:first-child){line-height:46px!important}
  .article-wrap p:has(>a[href="/guides"]:first-child)>a{padding:13px 0}
}
@media (max-width:480px){
  /* Back and the forward button share the row; when the words do not fit they stack at full width */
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
    if (h && h.scrollIntoView) { h.scrollIntoView({ block: 'center' }); }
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
        try { if (live && saved !== true && stepEl) { planNotSent(stepEl); } } catch (e2) { /* keep the page's own screen */ }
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
    except Fail as e:
        print('FAILED: %s' % e)
        return 1
    print('%s: stylesheet block %d bytes, %s; mf-plan.js last block %s; 0 HTML files touched'
          % (ID, css_bytes, ('would change' if dry else 'changed') if css_changed else 'unchanged',
             ('would change' if dry else 'changed') if js_changed else 'unchanged'))
    return 0


if __name__ == '__main__':
    sys.exit(main())
