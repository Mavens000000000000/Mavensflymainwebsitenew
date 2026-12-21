# Rules for everyone who changes this repository, people and AI tools

**`main` is the live system.** The hosting server rebuilds the staff
console and the API within minutes of every push to `main`. Staff and
money are on it. The owner agreed these rules on 21 December 2026, and
asked on 22 December that the other tools keep working beside the release
session.

## Where to save your work

1. **Save to your own branch**, named after you or your tool, for example
   `yourtool/short-task`, and push only that. Do not push to `main` of
   your own accord.
2. Tell the owner the branch name, what it does and what you tested. The
   release session checks it and puts it live.
3. When the owner tells you to put a change live at once, you may. First
   bring your work up to date with the newest `main`, so nothing that is
   live gets lost, run the checks below, then push without a force and
   tell the owner what you tested.
4. Never force-push, and never delete or rewrite a branch that is not
   yours.

## How a change goes live

1. The `Checks` workflow (`.github/workflows/checks.yml`) is green on the
   branch. It runs by itself on every branch you push.
2. A second reader who did not write the change has reviewed it.
3. The owner has approved it. A change staff can see is shown to the
   owner in pictures first.
4. A `rollback/<name>` branch at the current `main` is pushed, then
   `main` is moved forward (fast-forward only).
5. The live version is checked afterwards.

One release at a time. If `main` has moved since your branch started,
bring your branch up to date and run the checks again.

## Never

- Never publish `firestore.rules` or `firestore.indexes.json` from this
  repository, and never run `deploy.sh`: the rules that are live differ
  from the copy here, and publishing it would change who can read what.
- Never delete, overwrite or back-fill business data, and never create
  test records on the live system.
- Never put a real customer into code, tests, pictures or commit
  messages. Use made-up names, passports like `ZZ0000001` and addresses
  at `example.test`. This repository can be read by anyone.
- Never commit a key, token or password.
- Never remove a button, screen or function that staff use, and never add
  a second one for the same job.

## Checks to run before you push

```bash
sh tool/build/run_checks.sh
```

It runs what GitHub runs and stops at the first red check.

A test must not read or write outside the repository: no `/root`, `/home`
or `$HOME` paths. Pictures a test makes go under `build/`.
