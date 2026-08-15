// The build guard that stops "share it publicly" copy coming back.
//
// A vendor sheet full of supplier rates was published to the open
// internet because one line of helper text told the operator to do it.
// The copy was removed once and returned, which is why it is now a build
// failure rather than a fixed string.
//
// This rig exists because the guard passes against the current tree, and
// a guard that has only ever been seen passing is a guard nobody knows
// fires. Both directions are asserted: the instruction must fail, and
// the WARNING about the same setting must not — otherwise the fix
// removes the sentence that prevents the mistake.
import { findSharingAdvice } from '../build/check_sharing.mjs';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};
const hits = (s) => findSharingAdvice(s).length;

console.log('\n── 1. The exact copy that caused the exposure ──');
{
  // Verbatim, as it stood in admin_hotel_desk.dart until this change.
  check('the original helper text fails the build',
    hits(`helperText: 'Share the sheet as "Anyone with link can view"'`) === 1);
  check('the "with the link" spelling fails too',
    hits(`const t = 'Share it as Anyone with the link can view';`) === 1);
  check('case does not launder it',
    hits(`const t = 'set sharing to ANYONE WITH THE LINK';`) === 1);
  // dart format wraps long copy across adjacent literals, which Dart
  // concatenates implicitly. The phrase then exists in the source with a
  // quote and an indent through the middle of it.
  check('nor does dart format wrapping it across two literals',
    hits(`helperText: 'Share the sheet as anyone with '\n    'the link can view',`)
      === 1);
  check('nor does a JS + concatenation',
    hits(`const t = 'share as anyone with ' + 'the link';`) === 1);
}

console.log('\n── 2. The warning about the same setting is allowed ──');
{
  // The replacement copy has to name the setting to warn about it. A
  // checker that banned the words outright would delete the warning
  // along with the instruction — and leave the operator with no signal
  // at all, which is how this happened the first time.
  check('"Never set it to ..." passes',
    hits(`'Private sheet. Never set it to "Anyone with the link".'`) === 0);
  check('"do not share as ..." passes',
    hits(`'Do not share it as anyone with the link'`) === 0);
  check('"without ..." passes',
    hits(`'Restricted, without anyone with the link access'`) === 0);
  // A \n escape sits in the source as backslash-n, hard against the next
  // word — "…pull.\n\nNever" reads as "nNever" to a word boundary, and
  // the negation goes missing. This exact paragraph in admin_sheets.dart
  // was reported as advice when it is a warning.
  check('an escape sequence before the negation does not hide it',
    hits(`'…server pull.\\n\\n'\n  'Never make a vendor sheet public — it '
      'exposes supplier rates to anyone with the link.'`) === 0);
  check('the shipped helper text passes',
    hits(`helperText: 'Private sheet. Share it with the '
        "vendor's email as Editor — use the Re-share "
        'button. Never set it to '
        '"Anyone with the link".'`) === 0);
}

console.log('\n── 3. Comments keep the institutional memory ──');
{
  // The comments explaining WHY this is forbidden are what stop someone
  // re-adding it deliberately. Flagging them would pressure a future
  // reader into deleting the explanation to get a green build.
  check('a line comment explaining the ban is not a hit',
    hits(`// the desk showed a red "shared as 'Anyone with the link'"\n`) === 0);
  check('a Dart doc comment is not a hit',
    hits(`/// works for any sheet shared "anyone with the link can view".`)
      === 0);
  check('a block comment is not a hit',
    hits(`/* Share the sheet as Anyone with the link can view */`) === 0);
  check('but code on the line after a comment is still checked',
    hits(`// safe here\nconst t = 'Share as anyone with the link';`) === 1);
}

console.log('\n── 4. The negation has to be nearby, not anywhere ──');
{
  // A "never" four paragraphs up does not make an instruction into a
  // warning. The lookback is deliberately short.
  const far = `'never mind that. ${'x'.repeat(120)} Share as anyone with the link'`;
  check('a distant negation does not launder the instruction',
    hits(far) === 1, `${hits(far)} hits`);
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
