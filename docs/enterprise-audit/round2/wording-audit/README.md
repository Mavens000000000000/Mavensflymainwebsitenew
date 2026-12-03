# Round 2: audit of the wording the owner reads

On 3 December 2026, after the round-2 pack was published, one reviewer per proposal (C1, C3, C4, C5, C6, S1) read every
statement the owner reads in that proposal's section against its independent checks (`../checks/`), its summary
(`../results/`), the checkout it was built on and today's site. Each reviewer listed what was false, misleading or
incomplete, with evidence and replacement text. Every point marked misleading was then given to a separate skeptic who
tried to show that the pack text was fine.

Totals: 91 points (29 misleading, 28 incomplete, 34 minor wording). None of the 29 misleading points was refuted.

Each file holds `audit` (the reviewer's points, the changes made after the last independent check and whether they
were disclosed, and the claims the reviewer verified) and `refutes` (the skeptic's verdict for each misleading point,
by its index in `audit.problems`). C2 and C7 were audited later, after their styles moved into the shared stylesheet: one
reviewer-editor per proposal listed what was wrong (C2: 19 points, 8 misleading; C7: 25 points, 10 misleading) and wrote the
corrections (`c2.json`, `c7.json`: `audit.problems` and `resolution`). In all, 135 points across the eight proposals.

The corrections made from these points are recorded in the commit that applies them.
