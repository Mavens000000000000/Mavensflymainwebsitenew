#!/usr/bin/env bash
# Build the round-2 release (approved by the owner on 3 December 2026) on a NEW local branch of the
# site clone, from what is live. Nothing is pushed; going live is a separate step that needs the
# owner's "go live: yes".
#
#   origin/main (live)
#   + merge of the four small repairs (origin/claude/followups-lceb3b, 4d04539)
#   + f2: the phone hint on the four quick enquiry forms (f2_apply.py, committed: combine.py needs a clean checkout)
#   + C1 to C7 and S1 (combine.py, fixed order C3 C2 C7 C1 C5 C6 C4 S1, each run twice; C1's second
#     step, the booking page's package card in the page, runs after C4 and before S1)
#   + the release stamp on stylesheet and script addresses (asset_version.py)
#
# Usage: build_release.sh <site_clone> <new_worktree_dir> <branch> <version>
#   e.g. build_release.sh /home/user/mavensflyhtml /home/user/mavensflyhtml-release-r2 release-r2 20261203.4
set -euo pipefail
CLONE="$1"; WT="$2"; BRANCH="$3"; VERSION="$4"
HERE="$(cd "$(dirname "$0")" && pwd)"
TOOLS="$(cd "$HERE/../.." && pwd)"
TRAILER=$'\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>\nClaude-Session: https://claude.ai/code/session_01CCsGJbXHVxJsPDu6oq8C2V'

[ -e "$WT" ] && { echo "$WT already exists: choose a new directory"; exit 1; }
git -C "$CLONE" fetch -q origin main
git -C "$CLONE" fetch -q origin "refs/heads/claude/followups-lceb3b:refs/remotes/origin/claude/followups-lceb3b"
git -C "$CLONE" worktree add -q -b "$BRANCH" "$WT" origin/main
cd "$WT"
echo "base: $(git rev-parse --short HEAD) (origin/main)"

git merge -q --no-ff --no-edit -m "Merge the four small repairs (claude/followups-lceb3b, $(git rev-parse --short origin/claude/followups-lceb3b))" origin/claude/followups-lceb3b
echo "follow-ups merged: $(git diff --name-only HEAD~1 HEAD | wc -l) files"

python3 "$HERE/f2_apply.py" "$WT"
python3 "$HERE/f2_apply.py" "$WT"
git add -A
git commit -q -m "Phone hint (f2): the four quick enquiry forms use the booking form's wording

On /flights, /hotels, /transport and /group-tickets the WhatsApp box hint and its
error message now read '03xx xxxxxxx or +92 3xx xxxxxxx', as on the booking form.
Only the words change; the number check (group-c.js) is untouched. One small style
block in site.css (f2 markers): up to 370 px wide the hint in these four boxes is 13 px
(smaller with the screen under 320 px) so the whole wording fits. Applied with f2_apply.py (second run changes nothing).${TRAILER}"

LOG="$(python3 "$HERE/combine.py" "$WT" c1 c2 c3 c4 c5 c6 c7 s1)"
echo "$LOG"
echo "$LOG" | grep -q "result: OK" || { echo "combine.py did not finish OK"; exit 1; }
HASHES="$(cd "$HERE" && for f in c3_apply.py c2_apply.py c7_apply.py c1_apply.py c5_apply.py c6_apply.py c4_apply.py c1_card_apply.py s1_apply.py combine.py f2_apply.py; do printf '  %s  %s\n' "$(sha256sum "$f" | cut -c1-12)" "$f"; done)"
git add -A
git commit -q -m "Round 2: the eight approved proposals C1 to C7 and S1 (approved 3 December)

Applied with combine.py in the fixed order C3, C2, C7, C1, C5, C6, C4, S1 (C1's second
step, c1-card, after C4 and before S1); every script ran twice and the second run changed nothing:
$(echo "$LOG" | sed 's/^/  /')

Apply scripts used (sha256, first 12):
${HASHES}${TRAILER}"

python3 "$TOOLS/asset_version.py" "$WT" "$VERSION"
python3 "$TOOLS/asset_version.py" "$WT" "$VERSION" --check
git add -A
git commit -q -m "Version the stylesheet and script addresses for the round-2 release ($VERSION)

asset_version.py <root> $VERSION: every page's stylesheet and script addresses carry
?v=$VERSION and nginx.conf knows the same release version. --check passes.${TRAILER}"

echo "built on branch $BRANCH:"
git log --oneline -5
