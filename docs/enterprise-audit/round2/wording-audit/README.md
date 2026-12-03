# Round 2: audit of the wording the owner reads

On 3 December 2026, after the round-2 pack was published, one reviewer per proposal (C1, C3, C4, C5, C6, S1) read every
statement the owner reads in that proposal's section against its independent checks (`../checks/`), its summary
(`../results/`), the checkout it was built on and today's site. Each reviewer listed what was false, misleading or
incomplete, with evidence and replacement text. Every point marked misleading was then given to a separate skeptic who
tried to show that the pack text was fine.

Totals: 91 points (29 misleading, 28 incomplete, 34 minor wording). None of the 29 misleading points was refuted.

Each file holds `audit` (the reviewer's points, the changes made after the last independent check and whether they
were disclosed, and the claims the reviewer verified) and `refutes` (the skeptic's verdict for each misleading point,
by its index in `audit.problems`). C2 and C7 were left out because they were being rebuilt (their styles are being
moved into the shared stylesheet); they are audited after that work.

The corrections made from these points are recorded in the commit that applies them.
