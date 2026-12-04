# Batch 0.1: implementation plan and its three studies

Written on 4 December 2026, before any batch 0.1 code, from read-only studies of the repository
(nothing was built or run to write them):

- `PLAN-batch-0.1.md`: the implementation plan (steps, commands, file layout, picture naming and
  index, checks, heavy steps, risks, fallback if the emulator cannot be downloaded).
- `offline-camera.md`: the offline camera (Route A, `flutter test` widget renders).
- `browser-route.md`: the browser camera (Route C, local Firebase emulators, for the seven surfaces
  the offline camera cannot draw).
- `housekeeping-pins.md`: the deletions, the density marker and the strings the rule rigs read.

The lead's answers to the plan's open questions (section 13), 4 December 2026:
Q1 the base is branch `claude/homepage-travel-redesign-lceb3b` (f99db3c is on it); batch work on a
local branch, merged into that branch as one commit, never into `main`. Q2 batch 0.3 re-points
`test/golden_console_test.dart:124` and deletes AppMeter (recorded in `PLAN-corrections.md`).
Q3 populated SAMPLE before pictures are taken. Q4 all pictures are committed (1440x900 at 1x,
390x844 at 2x). Q5 `admin_tokens.dart` is deleted whole. Q6 Node 22 is acceptable (CI uses 20; the
difference is recorded). Q7 the rule rigs run with outbound network blocked. Q8 the three browser
caveats are accepted, each captioned. Q9 batch 0.1 adds the approved console-part size limit
(D2-Q3) to `tool/build/check_bundle_size.mjs`. Q10 plan corrections go into `PLAN-corrections.md`.
Paths under `/tmp/...` in these notes point to the session's scratch folder and are not kept.
