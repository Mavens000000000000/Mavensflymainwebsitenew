# Batch S2 pictures

Taken 4 December 2026 with the S2 harness `tool/shots/s2/` (the batch 0.1 camera's fonts, viewport, dark switch, reduced motion, error collector and sha256, and the S1 harness's shell chrome, around the real booking and enquiry screens; offline fake repositories that record what they receive; all data SAMPLE). Same Flutter (3.50.1, Dart 3.14.0), same harness files for both sets.

Before: the enquiry frames F9-F13 with `lib/` at 5b02e42. The booking frames F1-F8 with `lib/` at 0c489da, because 5b02e42 has no way to open those dialogs offline: 0c489da is 5b02e42 plus four test entry points that hand the write in, and changes nothing staff see (B-S2-2). After: the batch head's `lib/` (d9bd583; the pictures were taken on 7396d5c, which changes no Dart).

130 pictures were taken (13 frames x 5 variants x 2 sets: 1440x900 and 390x844, light and dark, plus 390 light with reduced motion). Per rule B01-17 only the 24 pictures shown to the owner are committed (12 before/after pairs); `index.json` lists the sha256 of every picture taken, what each fake repository received, every error nothing on the screen caught, and the source of each overflow. The full sets stay in the session scratchpad and can be retaken from the commits.

The 390 reduced-motion pictures equal the 390 light ones byte for byte, except before-F6, which prints the wall clock ("MF-BKG-991231-0001 saved 11:11"; the time is recorded per picture). Every overflow in the after set is also in the before set, from the same widget (sources below). F6 before at 1440 records a debug-build layout failure in Add booking once its sitting list has a row ("RenderViewport does not support returning intrinsic dimensions", pre-existing, B-S2-6); the after set never adds that row.

F13 is not pressed in the before set: at the base the seed publishes at once. In both sets nothing can reach a database: no Firebase app exists, asserted before the first and after the last frame.

## Shown to the owner

| Screen | Width | Before | After | What it shows |
|---|---|---|---|---|
| G08-S18 | 390-light | [before](390-light/F1-service--selling-with-comma-save--before.png) | [after](390-light/F1-service--selling-with-comma-save--after.png) | A service's Selling price typed as "45,000" and Save pressed: before, the dialog closes and Rs 0 is stored (the write received sellPkr 0), nothing said; after, the box says it would save Rs 0 and how to type it, nothing is written, the dialog stays open |
| G08-S18 | 1440-light | [before](1440-light/F1-service--selling-with-comma-save--before.png) | [after](1440-light/F1-service--selling-with-comma-save--after.png) | The same at computer width |
| G08-S18 | 390-light | [before](390-light/F3-service--save-refused--before.png) | [after](390-light/F3-service--save-refused--after.png) | Save pressed and the database refuses: before, the dialog closes and nothing is said (the error goes unseen); after, "Not saved." with the reason, every entry still there |
| G08-S17 | 390-light | [before](390-light/F4-cancel--refund-with-comma--before.png) | [after](390-light/F4-cancel--refund-with-comma--after.png) | "Cancel this booking?" with the refund typed as "25,000": before, the booking is cancelled with a refund of Rs 0 (the write received refundDuePkr 0); after, the refund box stops it and says how to type it |
| G08-S17 | 390-dark | [before](390-dark/F5-cancel--refused--before.png) | [after](390-dark/F5-cancel--refused--after.png) | Cancellation refused by the database, dark mode: before, the dialog closes and nothing is said; after, the reason inside the dialog, reason, penalty and refund kept, each box saying what it will save |
| G08-S20 | 390-light | [before](390-light/F6-add-booking--lead-already-booked--before.png) | [after](390-light/F6-add-booking--lead-already-booked--after.png) | Add booking from a lead that already has booking MF-BKG-991231-0001: before, green "MF-BKG-991231-0001 saved" as if a new booking was made, and the form is cleared; after, "This lead already has booking ... Nothing new was saved." with "Open booking", the form kept. At 390 the line runs past the dialog's right edge (the form's 80 px overflow, present before too) |
| G09-S5 | 390-light | [before](390-light/F7-document-viewer--pdf--before.png) | [after](390-light/F7-document-viewer--pdf--after.png) | A stored PDF opened: before, only an icon and Close; after, "Open in new tab" and "Download" |
| G09-S11 | 390-light | [before](390-light/F8-cost-line--remove--before.png) | [after](390-light/F8-cost-line--remove--after.png) | The X on the cost line "Courier": before, the line is gone at once (gross profit changes with no question); after, "Remove the cost \"Courier\"?" naming the amount, with Keep cost |
| G12-S12 | 390-light | [before](390-light/F10-lead-panel--dept-refused--before.png) | [after](390-light/F10-lead-panel--dept-refused--after.png) | An enquiry's department changed and the database refuses: before, the panel closes at once and nothing is said; after, the panel stays open, the control keeps Sales, and the line says the change is not confirmed and why |
| G12-S16 | 390-light | [before](390-light/F11-lead-panel--deal-value-refused--before.png) | [after](390-light/F11-lead-panel--deal-value-refused--after.png) | DEAL VALUE saved and refused: before, nothing is said (the error goes unseen); after, "Not confirmed." with the reason, the value kept and Save still available |
| G12-S20 | 390-light | [before](390-light/F12-campaigns--filter-no-match--before.png) | [after](390-light/F12-campaigns--filter-no-match--after.png) | Five campaigns, filter "archived" (no match): before, "No campaigns yet" and the button that recreates the Saudi campaign; after, "No campaigns match this filter" with "Clear filter" |
| G12-S20 | 390-dark | [before](390-dark/F13-campaigns--empty-seed--before.png) | [after](390-dark/F13-campaigns--empty-seed--after.png) | No campaign at all, dark mode: before, the seed button (not pressed here: at the base it publishes at once); after, pressing it first asks, naming everything it resets. The seed still runs after a yes even when the campaign exists (BF-75 open) |

## Every picture taken

| Set | lib/ at | Variant | Frame | Overflows | Overflow sources | Not reached | Writes received | Uncaught errors | Errors | Clock | sha256 (first 16) |
|---|---|---|---|---:|---|---|---|---|---|---|---|
| before | 0c489da | 1440-dark | F1-service--selling-with-comma-save | 0 |  |  | write(flight: pax 1, costPkr 12000, sellPkr 0, supplier "SAMPLE Airline desk") |  |  |  | `17fd1fa06f8acb6a` |
| before | 0c489da | 1440-dark | F2-service--typed-not-saved | 0 |  |  |  |  |  |  | `c0217c956c0c85ac` |
| before | 0c489da | 1440-dark | F3-service--save-refused | 0 |  |  | write(flight: pax 1, costPkr 12000, sellPkr 45000, supplier "SAMPLE Saudia desk") -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `17fd1fa06f8acb6a` |
| before | 0c489da | 1440-dark | F4-cancel--refund-with-comma | 0 |  |  | cancel(reason "SAMPLE: customer changed dates", penaltyPkr 0, refundDuePkr 0) |  |  |  | `17fd1fa06f8acb6a` |
| before | 0c489da | 1440-dark | F5-cancel--refused | 0 |  |  | cancel(reason "SAMPLE: visa refused", penaltyPkr 5000, refundDuePkr 20000) -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `17fd1fa06f8acb6a` |
| before | 0c489da | 1440-dark | F6-add-booking--lead-already-booked | 0 |  |  | create(SAMPLE Customer 01) -> alreadyExisted MF-BKG-991231-0001 |  | [target] rendering library: RenderViewport does not support returning intrinsic dimensions.; [target] scheduler library: 'package:flutter/src/rendering/object.dart': Failed assertion: line 5730 pos 14: '!semantics.parentDataDirty': is not true. | MF-BKG-991231-0001 saved 11:11 | `db0489fb0c9e5a0a` |
| before | 0c489da | 1440-dark | F7-document-viewer--pdf | 0 |  |  |  |  |  |  | `3b2e4aa6128d5f5f` |
| before | 0c489da | 1440-dark | F8-cost-line--remove | 0 |  |  | save(otherCosts: Bank charge) |  |  |  | `dbd94793edce9407` |
| before | 5b02e42 | 1440-dark | F9-lead-panel--dept-saved | 0 |  |  | setLeadDept(visas) |  |  |  | `0be0673fac8f3e7b` |
| before | 5b02e42 | 1440-dark | F10-lead-panel--dept-refused | 0 |  |  | setLeadDept(visas) -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `0be0673fac8f3e7b` |
| before | 5b02e42 | 1440-dark | F11-lead-panel--deal-value-refused | 0 |  |  | setLeadFields({valuePkr: 185000}) -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `9b1cf37b133150cc` |
| before | 5b02e42 | 1440-dark | F12-campaigns--filter-no-match | 0 |  |  |  |  |  |  | `7c3f749f420647cb` |
| before | 5b02e42 | 1440-dark | F13-campaigns--empty-seed | 0 |  |  |  |  |  |  | `90732647b5c90f1c` |
| before | 0c489da | 1440-light | F1-service--selling-with-comma-save | 0 |  |  | write(flight: pax 1, costPkr 12000, sellPkr 0, supplier "SAMPLE Airline desk") |  |  |  | `96c453ef6b49bff3` |
| before | 0c489da | 1440-light | F2-service--typed-not-saved | 0 |  |  |  |  |  |  | `dac54538cd76c23d` |
| before | 0c489da | 1440-light | F3-service--save-refused | 0 |  |  | write(flight: pax 1, costPkr 12000, sellPkr 45000, supplier "SAMPLE Saudia desk") -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `96c453ef6b49bff3` |
| before | 0c489da | 1440-light | F4-cancel--refund-with-comma | 0 |  |  | cancel(reason "SAMPLE: customer changed dates", penaltyPkr 0, refundDuePkr 0) |  |  |  | `96c453ef6b49bff3` |
| before | 0c489da | 1440-light | F5-cancel--refused | 0 |  |  | cancel(reason "SAMPLE: visa refused", penaltyPkr 5000, refundDuePkr 20000) -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `96c453ef6b49bff3` |
| before | 0c489da | 1440-light | F6-add-booking--lead-already-booked | 0 |  |  | create(SAMPLE Customer 01) -> alreadyExisted MF-BKG-991231-0001 |  | [target] rendering library: RenderViewport does not support returning intrinsic dimensions.; [target] scheduler library: 'package:flutter/src/rendering/object.dart': Failed assertion: line 5730 pos 14: '!semantics.parentDataDirty': is not true. | MF-BKG-991231-0001 saved 11:11 | `8d55ce512a541b43` |
| before | 0c489da | 1440-light | F7-document-viewer--pdf | 0 |  |  |  |  |  |  | `9d951506ba3fd4cb` |
| before | 0c489da | 1440-light | F8-cost-line--remove | 0 |  |  | save(otherCosts: Bank charge) |  |  |  | `be812f3e8d0003e1` |
| before | 5b02e42 | 1440-light | F9-lead-panel--dept-saved | 0 |  |  | setLeadDept(visas) |  |  |  | `200489b2a6171ccb` |
| before | 5b02e42 | 1440-light | F10-lead-panel--dept-refused | 0 |  |  | setLeadDept(visas) -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `200489b2a6171ccb` |
| before | 5b02e42 | 1440-light | F11-lead-panel--deal-value-refused | 0 |  |  | setLeadFields({valuePkr: 185000}) -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `83dde3c801dfaab4` |
| before | 5b02e42 | 1440-light | F12-campaigns--filter-no-match | 0 |  |  |  |  |  |  | `83494484cb2aa6cf` |
| before | 5b02e42 | 1440-light | F13-campaigns--empty-seed | 0 |  |  |  |  |  |  | `65d3eb8a10ae121b` |
| before | 0c489da | 390-dark | F1-service--selling-with-comma-save | 0 |  |  | write(flight: pax 1, costPkr 12000, sellPkr 0, supplier "SAMPLE Airline desk") |  |  |  | `57ebc6f1f9ea0a39` |
| before | 0c489da | 390-dark | F2-service--typed-not-saved | 0 |  |  |  |  |  |  | `1e1945149f148869` |
| before | 0c489da | 390-dark | F3-service--save-refused | 0 |  |  | write(flight: pax 1, costPkr 12000, sellPkr 45000, supplier "SAMPLE Saudia desk") -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `57ebc6f1f9ea0a39` |
| before | 0c489da | 390-dark | F4-cancel--refund-with-comma | 0 |  |  | cancel(reason "SAMPLE: customer changed dates", penaltyPkr 0, refundDuePkr 0) |  |  |  | `57ebc6f1f9ea0a39` |
| before | 0c489da | 390-dark | F5-cancel--refused | 0 |  |  | cancel(reason "SAMPLE: visa refused", penaltyPkr 5000, refundDuePkr 20000) -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `57ebc6f1f9ea0a39` |
| before | 0c489da | 390-dark | F6-add-booking--lead-already-booked | 1 | A RenderFlex overflowed by 80 pixels on the right. <- Row lib/features/admin/booking_quick_add.dart:236 |  | create(SAMPLE Customer 01) -> alreadyExisted MF-BKG-991231-0001 |  |  | MF-BKG-991231-0001 saved 11:11 | `8cff5939b5d4886f` |
| before | 0c489da | 390-dark | F7-document-viewer--pdf | 0 |  |  |  |  |  |  | `82e9aeec720703b3` |
| before | 0c489da | 390-dark | F8-cost-line--remove | 1 | A RenderFlex overflowed by 5.0 pixels on the right. <- Row lib/features/admin/booking_costing.dart:79 |  | save(otherCosts: Bank charge) |  |  |  | `b009b3bdcc816a6f` |
| before | 5b02e42 | 390-dark | F9-lead-panel--dept-saved | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:367; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadDept(visas) |  |  |  | `f8bff5de31759787` |
| before | 5b02e42 | 390-dark | F10-lead-panel--dept-refused | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:367; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadDept(visas) -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `f8bff5de31759787` |
| before | 5b02e42 | 390-dark | F11-lead-panel--deal-value-refused | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:367; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadFields({valuePkr: 185000}) -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `6985ee0cf9c9ac8c` |
| before | 5b02e42 | 390-dark | F12-campaigns--filter-no-match | 2 | A RenderFlex overflowed by 68 pixels on the right. <- Row lib/features/admin/admin_marketing.dart:303; A RenderFlex overflowed by 82 pixels on the right. <- Row lib/features/admin/admin_marketing.dart:303 |  |  |  |  |  | `80ff8e6c2f1ac328` |
| before | 5b02e42 | 390-dark | F13-campaigns--empty-seed | 0 |  |  |  |  |  |  | `06ae15786fb893fe` |
| before | 0c489da | 390-light | F1-service--selling-with-comma-save | 0 |  |  | write(flight: pax 1, costPkr 12000, sellPkr 0, supplier "SAMPLE Airline desk") |  |  |  | `0d1b54b661d13555` |
| before | 0c489da | 390-light | F2-service--typed-not-saved | 0 |  |  |  |  |  |  | `69e417405aff6ea8` |
| before | 0c489da | 390-light | F3-service--save-refused | 0 |  |  | write(flight: pax 1, costPkr 12000, sellPkr 45000, supplier "SAMPLE Saudia desk") -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `0d1b54b661d13555` |
| before | 0c489da | 390-light | F4-cancel--refund-with-comma | 0 |  |  | cancel(reason "SAMPLE: customer changed dates", penaltyPkr 0, refundDuePkr 0) |  |  |  | `0d1b54b661d13555` |
| before | 0c489da | 390-light | F5-cancel--refused | 0 |  |  | cancel(reason "SAMPLE: visa refused", penaltyPkr 5000, refundDuePkr 20000) -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `0d1b54b661d13555` |
| before | 0c489da | 390-light | F6-add-booking--lead-already-booked | 1 | A RenderFlex overflowed by 80 pixels on the right. <- Row lib/features/admin/booking_quick_add.dart:236 |  | create(SAMPLE Customer 01) -> alreadyExisted MF-BKG-991231-0001 |  |  | MF-BKG-991231-0001 saved 11:11 | `4d83976585dcb2d5` |
| before | 0c489da | 390-light | F7-document-viewer--pdf | 0 |  |  |  |  |  |  | `8169605c1f8d719e` |
| before | 0c489da | 390-light | F8-cost-line--remove | 1 | A RenderFlex overflowed by 5.0 pixels on the right. <- Row lib/features/admin/booking_costing.dart:79 |  | save(otherCosts: Bank charge) |  |  |  | `f08f012867ac0f3e` |
| before | 5b02e42 | 390-light | F9-lead-panel--dept-saved | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:367; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadDept(visas) |  |  |  | `454014e9571983e3` |
| before | 5b02e42 | 390-light | F10-lead-panel--dept-refused | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:367; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadDept(visas) -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `454014e9571983e3` |
| before | 5b02e42 | 390-light | F11-lead-panel--deal-value-refused | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:367; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadFields({valuePkr: 185000}) -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `612d9774095615b7` |
| before | 5b02e42 | 390-light | F12-campaigns--filter-no-match | 2 | A RenderFlex overflowed by 68 pixels on the right. <- Row lib/features/admin/admin_marketing.dart:303; A RenderFlex overflowed by 82 pixels on the right. <- Row lib/features/admin/admin_marketing.dart:303 |  |  |  |  |  | `f73f45bd63aa0b05` |
| before | 5b02e42 | 390-light | F13-campaigns--empty-seed | 0 |  |  |  |  |  |  | `9689ac9d7f4c66d4` |
| before | 0c489da | 390-light-reduced-motion | F1-service--selling-with-comma-save | 0 |  |  | write(flight: pax 1, costPkr 12000, sellPkr 0, supplier "SAMPLE Airline desk") |  |  |  | `0d1b54b661d13555` |
| before | 0c489da | 390-light-reduced-motion | F2-service--typed-not-saved | 0 |  |  |  |  |  |  | `69e417405aff6ea8` |
| before | 0c489da | 390-light-reduced-motion | F3-service--save-refused | 0 |  |  | write(flight: pax 1, costPkr 12000, sellPkr 45000, supplier "SAMPLE Saudia desk") -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `0d1b54b661d13555` |
| before | 0c489da | 390-light-reduced-motion | F4-cancel--refund-with-comma | 0 |  |  | cancel(reason "SAMPLE: customer changed dates", penaltyPkr 0, refundDuePkr 0) |  |  |  | `0d1b54b661d13555` |
| before | 0c489da | 390-light-reduced-motion | F5-cancel--refused | 0 |  |  | cancel(reason "SAMPLE: visa refused", penaltyPkr 5000, refundDuePkr 20000) -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `0d1b54b661d13555` |
| before | 0c489da | 390-light-reduced-motion | F6-add-booking--lead-already-booked | 1 | A RenderFlex overflowed by 80 pixels on the right. <- Row lib/features/admin/booking_quick_add.dart:236 |  | create(SAMPLE Customer 01) -> alreadyExisted MF-BKG-991231-0001 |  |  | MF-BKG-991231-0001 saved 11:12 | `6530b738273aebfb` |
| before | 0c489da | 390-light-reduced-motion | F7-document-viewer--pdf | 0 |  |  |  |  |  |  | `8169605c1f8d719e` |
| before | 0c489da | 390-light-reduced-motion | F8-cost-line--remove | 1 | A RenderFlex overflowed by 5.0 pixels on the right. <- Row lib/features/admin/booking_costing.dart:79 |  | save(otherCosts: Bank charge) |  |  |  | `f08f012867ac0f3e` |
| before | 5b02e42 | 390-light-reduced-motion | F9-lead-panel--dept-saved | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:367; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadDept(visas) |  |  |  | `454014e9571983e3` |
| before | 5b02e42 | 390-light-reduced-motion | F10-lead-panel--dept-refused | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:367; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadDept(visas) -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `454014e9571983e3` |
| before | 5b02e42 | 390-light-reduced-motion | F11-lead-panel--deal-value-refused | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:367; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadFields({valuePkr: 185000}) -> refused | [cloud_firestore/permission-denied] Missing or insufficient permissions. |  |  | `612d9774095615b7` |
| before | 5b02e42 | 390-light-reduced-motion | F12-campaigns--filter-no-match | 2 | A RenderFlex overflowed by 68 pixels on the right. <- Row lib/features/admin/admin_marketing.dart:303; A RenderFlex overflowed by 82 pixels on the right. <- Row lib/features/admin/admin_marketing.dart:303 |  |  |  |  |  | `f73f45bd63aa0b05` |
| before | 5b02e42 | 390-light-reduced-motion | F13-campaigns--empty-seed | 0 |  |  |  |  |  |  | `9689ac9d7f4c66d4` |
| after | 7396d5c | 1440-dark | F1-service--selling-with-comma-save | 0 |  |  |  |  |  |  | `a2fae54e62d14092` |
| after | 7396d5c | 1440-dark | F2-service--typed-not-saved | 0 |  |  |  |  |  |  | `d66c5a7d1108dd37` |
| after | 7396d5c | 1440-dark | F3-service--save-refused | 0 |  |  | write(flight: pax 1, costPkr 12000, sellPkr 45000, supplier "SAMPLE Saudia desk") -> refused |  |  |  | `584ef5c6ea101279` |
| after | 7396d5c | 1440-dark | F4-cancel--refund-with-comma | 0 |  |  |  |  |  |  | `3a9c2c267170bfc8` |
| after | 7396d5c | 1440-dark | F5-cancel--refused | 0 |  |  | cancel(reason "SAMPLE: visa refused", penaltyPkr 5000, refundDuePkr 20000) -> refused |  |  |  | `5bde61140c733667` |
| after | 7396d5c | 1440-dark | F6-add-booking--lead-already-booked | 0 |  |  | create(SAMPLE Customer 01) -> alreadyExisted MF-BKG-991231-0001 |  |  |  | `850270d115806149` |
| after | 7396d5c | 1440-dark | F7-document-viewer--pdf | 0 |  |  |  |  |  |  | `eb82a588d2429d13` |
| after | 7396d5c | 1440-dark | F8-cost-line--remove | 0 |  |  |  |  |  |  | `f9b773dbbc7cd510` |
| after | 7396d5c | 1440-dark | F9-lead-panel--dept-saved | 0 |  |  | setLeadDept(visas) |  |  |  | `6b33d2d08eab5e37` |
| after | 7396d5c | 1440-dark | F10-lead-panel--dept-refused | 0 |  |  | setLeadDept(visas) -> refused |  |  |  | `15ad09d484446899` |
| after | 7396d5c | 1440-dark | F11-lead-panel--deal-value-refused | 0 |  |  | setLeadFields({valuePkr: 185000}) -> refused |  |  |  | `d19a189cd9f06e78` |
| after | 7396d5c | 1440-dark | F12-campaigns--filter-no-match | 0 |  |  |  |  |  |  | `c50a3373dfce6512` |
| after | 7396d5c | 1440-dark | F13-campaigns--empty-seed | 0 |  |  |  |  |  |  | `c6accfbba0970abc` |
| after | 7396d5c | 1440-light | F1-service--selling-with-comma-save | 0 |  |  |  |  |  |  | `27ef0810f8c65e04` |
| after | 7396d5c | 1440-light | F2-service--typed-not-saved | 0 |  |  |  |  |  |  | `ffddf4a515260124` |
| after | 7396d5c | 1440-light | F3-service--save-refused | 0 |  |  | write(flight: pax 1, costPkr 12000, sellPkr 45000, supplier "SAMPLE Saudia desk") -> refused |  |  |  | `fd478d0877f36967` |
| after | 7396d5c | 1440-light | F4-cancel--refund-with-comma | 0 |  |  |  |  |  |  | `1be6f93dd28d32d5` |
| after | 7396d5c | 1440-light | F5-cancel--refused | 0 |  |  | cancel(reason "SAMPLE: visa refused", penaltyPkr 5000, refundDuePkr 20000) -> refused |  |  |  | `0d12fa26cfc0f7ba` |
| after | 7396d5c | 1440-light | F6-add-booking--lead-already-booked | 0 |  |  | create(SAMPLE Customer 01) -> alreadyExisted MF-BKG-991231-0001 |  |  |  | `b9947a543de69b59` |
| after | 7396d5c | 1440-light | F7-document-viewer--pdf | 0 |  |  |  |  |  |  | `490f6b04ad11e583` |
| after | 7396d5c | 1440-light | F8-cost-line--remove | 0 |  |  |  |  |  |  | `a583e4d6cc747242` |
| after | 7396d5c | 1440-light | F9-lead-panel--dept-saved | 0 |  |  | setLeadDept(visas) |  |  |  | `d694726d44696944` |
| after | 7396d5c | 1440-light | F10-lead-panel--dept-refused | 0 |  |  | setLeadDept(visas) -> refused |  |  |  | `db312abfbad66325` |
| after | 7396d5c | 1440-light | F11-lead-panel--deal-value-refused | 0 |  |  | setLeadFields({valuePkr: 185000}) -> refused |  |  |  | `06ad6eff76ad5a81` |
| after | 7396d5c | 1440-light | F12-campaigns--filter-no-match | 0 |  |  |  |  |  |  | `4a5a0bccf3ef3510` |
| after | 7396d5c | 1440-light | F13-campaigns--empty-seed | 0 |  |  |  |  |  |  | `e076acddc0f58c24` |
| after | 7396d5c | 390-dark | F1-service--selling-with-comma-save | 0 |  |  |  |  |  |  | `29bfe3ccfd8fb48d` |
| after | 7396d5c | 390-dark | F2-service--typed-not-saved | 0 |  |  |  |  |  |  | `b684ef9ba4221d61` |
| after | 7396d5c | 390-dark | F3-service--save-refused | 0 |  |  | write(flight: pax 1, costPkr 12000, sellPkr 45000, supplier "SAMPLE Saudia desk") -> refused |  |  |  | `12d3d734974fda1f` |
| after | 7396d5c | 390-dark | F4-cancel--refund-with-comma | 0 |  |  |  |  |  |  | `0be412dba1b0ddc5` |
| after | 7396d5c | 390-dark | F5-cancel--refused | 0 |  |  | cancel(reason "SAMPLE: visa refused", penaltyPkr 5000, refundDuePkr 20000) -> refused |  |  |  | `a712333d79913b3c` |
| after | 7396d5c | 390-dark | F6-add-booking--lead-already-booked | 1 | A RenderFlex overflowed by 80 pixels on the right. <- Row lib/features/admin/booking_quick_add.dart:240 |  | create(SAMPLE Customer 01) -> alreadyExisted MF-BKG-991231-0001 |  |  |  | `f58f44be0dd3e448` |
| after | 7396d5c | 390-dark | F7-document-viewer--pdf | 0 |  |  |  |  |  |  | `1e2d2af231c47ecd` |
| after | 7396d5c | 390-dark | F8-cost-line--remove | 1 | A RenderFlex overflowed by 5.0 pixels on the right. <- Row lib/features/admin/booking_costing.dart:79 |  |  |  |  |  | `9da399a209cf89af` |
| after | 7396d5c | 390-dark | F9-lead-panel--dept-saved | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:368; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadDept(visas) |  |  |  | `14119f4d39f7933c` |
| after | 7396d5c | 390-dark | F10-lead-panel--dept-refused | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:368; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadDept(visas) -> refused |  |  |  | `2d85e04d0cf5e17f` |
| after | 7396d5c | 390-dark | F11-lead-panel--deal-value-refused | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:368; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadFields({valuePkr: 185000}) -> refused |  |  |  | `27811a779155f6f2` |
| after | 7396d5c | 390-dark | F12-campaigns--filter-no-match | 2 | A RenderFlex overflowed by 68 pixels on the right. <- Row lib/features/admin/admin_marketing.dart:326; A RenderFlex overflowed by 82 pixels on the right. <- Row lib/features/admin/admin_marketing.dart:326 |  |  |  |  |  | `ce3f9381d6894943` |
| after | 7396d5c | 390-dark | F13-campaigns--empty-seed | 0 |  |  |  |  |  |  | `829ca2097e4ddaf2` |
| after | 7396d5c | 390-light | F1-service--selling-with-comma-save | 0 |  |  |  |  |  |  | `9860a3b5ae0e2388` |
| after | 7396d5c | 390-light | F2-service--typed-not-saved | 0 |  |  |  |  |  |  | `e33c75777de2b5d0` |
| after | 7396d5c | 390-light | F3-service--save-refused | 0 |  |  | write(flight: pax 1, costPkr 12000, sellPkr 45000, supplier "SAMPLE Saudia desk") -> refused |  |  |  | `cc291a442aa16b79` |
| after | 7396d5c | 390-light | F4-cancel--refund-with-comma | 0 |  |  |  |  |  |  | `67c13204602d4766` |
| after | 7396d5c | 390-light | F5-cancel--refused | 0 |  |  | cancel(reason "SAMPLE: visa refused", penaltyPkr 5000, refundDuePkr 20000) -> refused |  |  |  | `5e3077ca59a82ae8` |
| after | 7396d5c | 390-light | F6-add-booking--lead-already-booked | 1 | A RenderFlex overflowed by 80 pixels on the right. <- Row lib/features/admin/booking_quick_add.dart:240 |  | create(SAMPLE Customer 01) -> alreadyExisted MF-BKG-991231-0001 |  |  |  | `74f53f90ab4c79d6` |
| after | 7396d5c | 390-light | F7-document-viewer--pdf | 0 |  |  |  |  |  |  | `ec265dff15da770b` |
| after | 7396d5c | 390-light | F8-cost-line--remove | 1 | A RenderFlex overflowed by 5.0 pixels on the right. <- Row lib/features/admin/booking_costing.dart:79 |  |  |  |  |  | `121b671c5ebd67d6` |
| after | 7396d5c | 390-light | F9-lead-panel--dept-saved | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:368; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadDept(visas) |  |  |  | `5f1d082a849b4bb3` |
| after | 7396d5c | 390-light | F10-lead-panel--dept-refused | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:368; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadDept(visas) -> refused |  |  |  | `82cf77d85fcd4d47` |
| after | 7396d5c | 390-light | F11-lead-panel--deal-value-refused | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:368; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadFields({valuePkr: 185000}) -> refused |  |  |  | `aa4f24f64496954f` |
| after | 7396d5c | 390-light | F12-campaigns--filter-no-match | 2 | A RenderFlex overflowed by 68 pixels on the right. <- Row lib/features/admin/admin_marketing.dart:326; A RenderFlex overflowed by 82 pixels on the right. <- Row lib/features/admin/admin_marketing.dart:326 |  |  |  |  |  | `cbd5e48ae9b118e7` |
| after | 7396d5c | 390-light | F13-campaigns--empty-seed | 0 |  |  |  |  |  |  | `321a2a6e4770606a` |
| after | 7396d5c | 390-light-reduced-motion | F1-service--selling-with-comma-save | 0 |  |  |  |  |  |  | `9860a3b5ae0e2388` |
| after | 7396d5c | 390-light-reduced-motion | F2-service--typed-not-saved | 0 |  |  |  |  |  |  | `e33c75777de2b5d0` |
| after | 7396d5c | 390-light-reduced-motion | F3-service--save-refused | 0 |  |  | write(flight: pax 1, costPkr 12000, sellPkr 45000, supplier "SAMPLE Saudia desk") -> refused |  |  |  | `cc291a442aa16b79` |
| after | 7396d5c | 390-light-reduced-motion | F4-cancel--refund-with-comma | 0 |  |  |  |  |  |  | `67c13204602d4766` |
| after | 7396d5c | 390-light-reduced-motion | F5-cancel--refused | 0 |  |  | cancel(reason "SAMPLE: visa refused", penaltyPkr 5000, refundDuePkr 20000) -> refused |  |  |  | `5e3077ca59a82ae8` |
| after | 7396d5c | 390-light-reduced-motion | F6-add-booking--lead-already-booked | 1 | A RenderFlex overflowed by 80 pixels on the right. <- Row lib/features/admin/booking_quick_add.dart:240 |  | create(SAMPLE Customer 01) -> alreadyExisted MF-BKG-991231-0001 |  |  |  | `74f53f90ab4c79d6` |
| after | 7396d5c | 390-light-reduced-motion | F7-document-viewer--pdf | 0 |  |  |  |  |  |  | `ec265dff15da770b` |
| after | 7396d5c | 390-light-reduced-motion | F8-cost-line--remove | 1 | A RenderFlex overflowed by 5.0 pixels on the right. <- Row lib/features/admin/booking_costing.dart:79 |  |  |  |  |  | `121b671c5ebd67d6` |
| after | 7396d5c | 390-light-reduced-motion | F9-lead-panel--dept-saved | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:368; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadDept(visas) |  |  |  | `5f1d082a849b4bb3` |
| after | 7396d5c | 390-light-reduced-motion | F10-lead-panel--dept-refused | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:368; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadDept(visas) -> refused |  |  |  | `82cf77d85fcd4d47` |
| after | 7396d5c | 390-light-reduced-motion | F11-lead-panel--deal-value-refused | 2 | A RenderFlex overflowed by 372 pixels on the bottom. <- Column lib/features/admin/admin_leads.dart:368; A RenderFlex overflowed by 59 pixels on the right. <- source not given |  | setLeadFields({valuePkr: 185000}) -> refused |  |  |  | `aa4f24f64496954f` |
| after | 7396d5c | 390-light-reduced-motion | F12-campaigns--filter-no-match | 2 | A RenderFlex overflowed by 68 pixels on the right. <- Row lib/features/admin/admin_marketing.dart:326; A RenderFlex overflowed by 82 pixels on the right. <- Row lib/features/admin/admin_marketing.dart:326 |  |  |  |  |  | `cbd5e48ae9b118e7` |
| after | 7396d5c | 390-light-reduced-motion | F13-campaigns--empty-seed | 0 |  |  |  |  |  |  | `321a2a6e4770606a` |
