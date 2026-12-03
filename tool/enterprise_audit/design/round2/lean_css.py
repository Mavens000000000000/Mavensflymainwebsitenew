#!/usr/bin/env python3
"""Make assets/css/site.css leaner by taking out developers' notes (CSS comments) that no script needs.

Browsers ignore comments, so the page looks exactly the same; the stylesheet just has fewer bytes to send.

What is removed: every /* ... */ comment OUTSIDE the blocks that a script writes as a whole. A comment that
stood alone on its line(s) takes its line with it; any other comment is removed in place (a space is left
where removing it would join two words).

What is kept, and why (found by searching the apply scripts, tool/enterprise_audit/tests/ and the site
repository's own files for the comment text they match):
  * every block marker of the exact form "/* ==== X ==== */" (exactly four = signs and a space on each side:
    the round-2 start and end markers, and the approved-design
    markers that c1, c2, c3, c4, c5, c6 and c7 check for and that apply_design.py rewrites between);
  * "/* self-hosted fonts (Montserrat, Nunito — SIL Open Font License) */": apply_fixes.py rewrites the
    font rules when this line is missing;
  * "/* breadcrumb links (audit A07-17) */": apply_fixes.py appends the breadcrumb rule again when it is missing;
  * EVERYTHING inside a block a script writes whole, comments included: each round-2 block (between
    "/* ==== round 2 X: ... ==== */" and "/* ==== end round 2 X ==== */", written by x_apply.py) and the
    approved-design block (between its markers, written by design/apply_design.py). Those scripts replace
    their block with their own text, notes included, whenever the two differ, so taking a note out of such a
    block would make the script's next run put it back: the copy would no longer be one the scripts leave
    unchanged. The tests and the site repository (Dockerfile, nginx.conf, README) match no comment text.

Run it after the apply scripts (combine.py). It is idempotent: a second run finds nothing to remove and does
not write. It refuses to write if any kept comment or any protected block would change, or if markers are
not paired. It prints the size of site.css before and after, raw and gzip level 6 (the level nginx.conf
sets), and also what removing the notes inside the protected blocks would give, for comparison only.

Usage: lean_css.py <site_root> [--dry]
"""
import gzip
import os
import re
import sys

MARKER = re.compile(r'/\* ={4} .+? ={4} \*/')
KEEP = {
    '/* self-hosted fonts (Montserrat, Nunito — SIL Open Font License) */',  # apply_fixes.py FONT_MARK
    '/* breadcrumb links (audit A07-17) */',                                       # apply_fixes.py CRUMB_MARK
}
ROUND2_START = re.compile(r'/\* ==== round 2 (\w+): .+? ==== \*/')
APPROVED = ('/* ==== approved design, December 2026 (B1 to B5) ==== */', '/* ==== end approved design ==== */')
WORD = re.compile(r'[\w\-%#.]')


def die(msg):
    sys.exit('lean_css: STOP, nothing written: ' + msg)


def gz6(text):
    return len(gzip.compress(text.encode('utf-8'), compresslevel=6, mtime=0))


def protected_spans(css):
    """(start, end) of every block a script writes whole; markers must be paired and unique."""
    spans = []
    for m in ROUND2_START.finditer(css):
        pid = m.group(1)
        end = '/* ==== end round 2 %s ==== */' % pid
        if css.count(m.group(0)) != 1 or css.count(end) != 1:
            die('round 2 %s markers are not exactly once each' % pid)
        b = css.index(end)
        if b < m.start():
            die('round 2 %s end marker comes before its start marker' % pid)
        spans.append((m.start(), b + len(end)))
    for end_m in re.finditer(r'/\* ==== end round 2 (\w+) ==== \*/', css):
        if not re.search(r'/\* ==== round 2 %s: ' % re.escape(end_m.group(1)), css):
            die('round 2 %s end marker without a start marker' % end_m.group(1))
    a, e = APPROVED
    if (a in css) != (e in css) or css.count(a) > 1 or css.count(e) > 1:
        die('approved-design markers are not paired')
    if a in css:
        spans.append((css.index(a), css.index(e) + len(e)))
    spans.sort()
    for (s1, e1), (s2, _e2) in zip(spans, spans[1:]):
        if s2 < e1:
            die('protected blocks overlap')
    return spans


def comments(css):
    """Yield (start, end) of every comment, skipping quoted strings."""
    i, n = 0, len(css)
    while i < n:
        c = css[i]
        if c in '"\'':
            j = i + 1
            while j < n and css[j] != c:
                j += 2 if css[j] == '\\' else 1
            i = j + 1
        elif css.startswith('/*', i):
            j = css.find('*/', i + 2)
            if j < 0:
                die('unclosed comment at byte %d' % i)
            yield i, j + 2
            i = j + 2
        else:
            i += 1


def strip(css, spans):
    """Remove every comment outside spans that is not kept. Returns (new_css, removed_count)."""
    out, pos, removed = [], 0, 0
    for a, b in comments(css):
        text = css[a:b]
        if MARKER.fullmatch(text) or text in KEEP or any(s <= a < e for s, e in spans):
            continue
        line_start = css.rfind('\n', 0, a) + 1
        line_end = css.find('\n', b)
        line_end = len(css) if line_end < 0 else line_end
        if css[line_start:a].strip() == '' and css[b:line_end].strip() == '' and line_start >= pos:
            # the comment is alone on its line(s): drop the whole line(s), newline included
            out.append(css[pos:line_start])
            pos = min(line_end + 1, len(css))
        else:
            out.append(css[pos:a])
            before = css[a - 1] if a else ''
            after = css[b] if b < len(css) else ''
            if WORD.match(before or ' ') and WORD.match(after or ' '):
                out.append(' ')
            pos = b
        removed += 1
    out.append(css[pos:])
    return ''.join(out), removed


def blocks(css, spans):
    return [css[s:e] for s, e in spans]


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    if len(args) != 1:
        sys.exit(__doc__)
    dry = '--dry' in sys.argv
    path = os.path.join(os.path.abspath(args[0]), 'assets', 'css', 'site.css')
    if not os.path.isfile(path):
        die('%s is missing' % path)
    css = open(path, encoding='utf-8').read()
    spans = protected_spans(css)
    new, removed = strip(css, spans)

    # safety: everything kept is still there, unchanged, in the same order
    new_spans = protected_spans(new)
    if blocks(new, new_spans) != blocks(css, spans):
        die('a protected block would change')
    kept = lambda s: [s[a:b] for a, b in comments(s) if MARKER.fullmatch(s[a:b]) or s[a:b] in KEEP]
    if kept(new) != kept(css):
        die('a kept comment would change')
    if strip(new, new_spans)[0] != new:
        die('a second run would change the file again')

    # for comparison only: the same, with the notes inside the protected blocks removed as well
    full, _ = strip(css, [])

    def line(label, s):
        return '%-58s raw %7d B   gzip -6 %6d B' % (label, len(s.encode('utf-8')), gz6(s))
    print(line('site.css before', css))
    print(line('site.css after (%d notes removed%s)' % (removed, ', DRY RUN' if dry else ''), new))
    print(line('for comparison: notes inside script blocks removed too', full))
    print('  (not done: c1-c7, s1 and apply_design.py would put those notes back on their next run)')
    if new == css:
        print('nothing to remove: site.css left as it is')
    elif not dry:
        open(path, 'w', encoding='utf-8').write(new)
        print('wrote', path)


if __name__ == '__main__':
    main()
