# Batch S1 pictures

Taken 2026-12-04 with the S1 harness `tool/shots/s1/s1_frames_test.dart` (the batch 0.1 camera's fonts, viewport, dark switch, reduced motion, error collector and sha256 around the real quotation screens; fake offline adapter, in-memory draft store; all data SAMPLE). Before: `lib/` at 886afab. After: the batch head 45c0c8f. Same Flutter (3.50.1, Dart 3.14.0), same harness file.

120 pictures were taken (12 frames x 5 variants x 2 sets: 1440x900 and 390x844, light and dark, plus 390 light with reduced motion). Per rule B01-17 only the 18 pictures shown to the owner are committed (9 before/after pairs); `index.json` lists the sha256 of every picture taken. The full sets stay in the session scratchpad and can be retaken from the two commits.

## Shown to the owner

| Screen | Width | Before | After | What it shows |
|---|---|---|---|---|
| G04-S1 | 390-light | [before](390-light/F1b-quotations-list--end--before.png) | [after](390-light/F1b-quotations-list--end--after.png) | Quotations list scrolled to the end: before, the table stops under an overflow band; after, every row to SAMPLE Customer 40 is reachable and the header stays |
| G04-S1 | 1440-light | [before](1440-light/F1b-quotations-list--end--before.png) | [after](1440-light/F1b-quotations-list--end--after.png) | The same at computer width |
| G04-S8 | 390-light | [before](390-light/F2b-confirmed-bookings--end--before.png) | [after](390-light/F2b-confirmed-bookings--end--after.png) | Confirmed bookings scrolled to the end: before, cut off; after, the last booking is reachable |
| G03-S5 | 390-light | [before](390-light/F3-builder-leave--esc-after-edit--before.png) | [after](390-light/F3-builder-leave--esc-after-edit--after.png) | A saved quotation is edited and Esc is pressed: before, the edit is gone and the list shows; after, "Leave without saving?" |
| G03-S8 | 390-light | [before](390-light/F4b-restore-banner--list-after-close--before.png) | [after](390-light/F4b-restore-banner--list-after-close--after.png) | With an unfinished draft for SAMPLE Draft A, a new quotation is started and closed: before, the draft was silently replaced by SAMPLE New Customer; after, SAMPLE Draft A is still there |
| G04-S5 | 390-light | [before](390-light/F5-duplicate--with-stored-draft--before.png) | [after](390-light/F5-duplicate--with-stored-draft--after.png) | Duplicate with an unfinished draft waiting: before, no warning; after, the choice is offered and autosave waits |
| G03-S21 | 390-light | [before](390-light/F6a-save-result--step2-upsert-failed--before.png) | [after](390-light/F6a-save-result--step2-upsert-failed--after.png) | Ctrl+S on step 2 and the number was issued but the save did not land: before, nothing shows on this step; after, the reason and "Retry save with the SAME number" at the top |
| G03-S16 | 390-light | [before](390-light/F6b-save-result--last-step-saved--before.png) | [after](390-light/F6b-save-result--last-step-saved--after.png) | Saved on the last step: before, the result is below the fold; after, it is at the top with a short toast |
| G04-S11 | 390-light | [before](390-light/F7a-vouchers--after-tab-switch-end--before.png) | [after](390-light/F7a-vouchers--after-tab-switch-end--after.png) | A voucher is issued, the tab is switched away and back: before, the issued list is gone; after, it is still listed |

## Every picture taken

| Set | Variant | Frame | Overflows | Errors | sha256 (first 16) |
|---|---|---|---:|---|---|
| before | 1440-dark | F1a-quotations-list--first | 1 |  | `8ec3dd83612b69ee` |
| before | 1440-dark | F1b-quotations-list--end | 1 |  | `8ec3dd83612b69ee` |
| before | 1440-dark | F2a-confirmed-bookings--first | 2 |  | `61ad88f3c6024d7d` |
| before | 1440-dark | F2b-confirmed-bookings--end | 2 |  | `61ad88f3c6024d7d` |
| before | 1440-dark | F3-builder-leave--esc-after-edit | 1 |  | `0812c7ad58ec52de` |
| before | 1440-dark | F4a-restore-banner--new-quotation | 1 |  | `b0960f440d021ebb` |
| before | 1440-dark | F4b-restore-banner--list-after-close | 1 |  | `8946cf2df9703a2b` |
| before | 1440-dark | F5-duplicate--with-stored-draft | 1 |  | `99f40e73da0b2577` |
| before | 1440-dark | F6a-save-result--step2-upsert-failed | 2 | [target] animation library: setState() or markNeedsBuild() called during build. | `e4c60a5d1b37fb31` |
| before | 1440-dark | F6b-save-result--last-step-saved | 2 | [target] animation library: setState() or markNeedsBuild() called during build. | `bc6faafdcaf44cc3` |
| before | 1440-dark | F7a-vouchers--after-tab-switch-end | 3 |  | `79ff3bd8dd9abe9b` |
| before | 1440-dark | F7b-vouchers--booking-row | 3 |  | `61ad88f3c6024d7d` |
| before | 1440-light | F1a-quotations-list--first | 1 |  | `591a013d9b2926e1` |
| before | 1440-light | F1b-quotations-list--end | 1 |  | `591a013d9b2926e1` |
| before | 1440-light | F2a-confirmed-bookings--first | 2 |  | `96a11111c0a38a72` |
| before | 1440-light | F2b-confirmed-bookings--end | 2 |  | `96a11111c0a38a72` |
| before | 1440-light | F3-builder-leave--esc-after-edit | 1 |  | `c0733476f120e376` |
| before | 1440-light | F4a-restore-banner--new-quotation | 1 |  | `9fee62f3784a119c` |
| before | 1440-light | F4b-restore-banner--list-after-close | 1 |  | `c705783a41e72af4` |
| before | 1440-light | F5-duplicate--with-stored-draft | 1 |  | `1f942a4fd52dc39f` |
| before | 1440-light | F6a-save-result--step2-upsert-failed | 2 | [target] animation library: setState() or markNeedsBuild() called during build. | `7008babe20d88693` |
| before | 1440-light | F6b-save-result--last-step-saved | 2 | [target] animation library: setState() or markNeedsBuild() called during build. | `2a17970a7dd27ec6` |
| before | 1440-light | F7a-vouchers--after-tab-switch-end | 3 |  | `2850081c6b70a680` |
| before | 1440-light | F7b-vouchers--booking-row | 3 |  | `96a11111c0a38a72` |
| before | 390-dark | F1a-quotations-list--first | 1 |  | `fb917c421be693f2` |
| before | 390-dark | F1b-quotations-list--end | 1 |  | `fb917c421be693f2` |
| before | 390-dark | F2a-confirmed-bookings--first | 2 |  | `1d7f0c922d5253ce` |
| before | 390-dark | F2b-confirmed-bookings--end | 2 |  | `1d7f0c922d5253ce` |
| before | 390-dark | F3-builder-leave--esc-after-edit | 1 |  | `d0fef3a750afa9ff` |
| before | 390-dark | F4a-restore-banner--new-quotation | 9 |  | `4ca23d17f8c61141` |
| before | 390-dark | F4b-restore-banner--list-after-close | 9 |  | `f2faaffdeff32efc` |
| before | 390-dark | F5-duplicate--with-stored-draft | 1 |  | `4ebebbd1acfe23e0` |
| before | 390-dark | F6a-save-result--step2-upsert-failed | 2 | [target] animation library: setState() or markNeedsBuild() called during build. | `dc7daa25c1c72190` |
| before | 390-dark | F6b-save-result--last-step-saved | 3 | [target] animation library: setState() or markNeedsBuild() called during build. | `fbe716590e888767` |
| before | 390-dark | F7a-vouchers--after-tab-switch-end | 4 |  | `aa745aaee51ce2f7` |
| before | 390-dark | F7b-vouchers--booking-row | 4 |  | `1d7f0c922d5253ce` |
| before | 390-light | F1a-quotations-list--first | 1 |  | `93c2b49ec456ce0b` |
| before | 390-light | F1b-quotations-list--end | 1 |  | `93c2b49ec456ce0b` |
| before | 390-light | F2a-confirmed-bookings--first | 2 |  | `0bfe12091b004fa5` |
| before | 390-light | F2b-confirmed-bookings--end | 2 |  | `0bfe12091b004fa5` |
| before | 390-light | F3-builder-leave--esc-after-edit | 1 |  | `134be9fe21cf6f3f` |
| before | 390-light | F4a-restore-banner--new-quotation | 9 |  | `5366e7459e39f221` |
| before | 390-light | F4b-restore-banner--list-after-close | 9 |  | `af70f570bf8fa2c3` |
| before | 390-light | F5-duplicate--with-stored-draft | 1 |  | `3d5230118f34875d` |
| before | 390-light | F6a-save-result--step2-upsert-failed | 2 | [target] animation library: setState() or markNeedsBuild() called during build. | `45d78e596b26ad54` |
| before | 390-light | F6b-save-result--last-step-saved | 3 | [target] animation library: setState() or markNeedsBuild() called during build. | `b7e5c86e7ee83413` |
| before | 390-light | F7a-vouchers--after-tab-switch-end | 4 |  | `0320f0e13ad64dfb` |
| before | 390-light | F7b-vouchers--booking-row | 4 |  | `0bfe12091b004fa5` |
| before | 390-light-reduced-motion | F1a-quotations-list--first | 1 |  | `93c2b49ec456ce0b` |
| before | 390-light-reduced-motion | F1b-quotations-list--end | 1 |  | `93c2b49ec456ce0b` |
| before | 390-light-reduced-motion | F2a-confirmed-bookings--first | 2 |  | `0bfe12091b004fa5` |
| before | 390-light-reduced-motion | F2b-confirmed-bookings--end | 2 |  | `0bfe12091b004fa5` |
| before | 390-light-reduced-motion | F3-builder-leave--esc-after-edit | 1 |  | `134be9fe21cf6f3f` |
| before | 390-light-reduced-motion | F4a-restore-banner--new-quotation | 9 |  | `5366e7459e39f221` |
| before | 390-light-reduced-motion | F4b-restore-banner--list-after-close | 9 |  | `af70f570bf8fa2c3` |
| before | 390-light-reduced-motion | F5-duplicate--with-stored-draft | 1 |  | `3d5230118f34875d` |
| before | 390-light-reduced-motion | F6a-save-result--step2-upsert-failed | 2 | [target] animation library: setState() or markNeedsBuild() called during build. | `3394f1bb67716aae` |
| before | 390-light-reduced-motion | F6b-save-result--last-step-saved | 3 | [target] animation library: setState() or markNeedsBuild() called during build. | `21753636c1260dc0` |
| before | 390-light-reduced-motion | F7a-vouchers--after-tab-switch-end | 4 |  | `0320f0e13ad64dfb` |
| before | 390-light-reduced-motion | F7b-vouchers--booking-row | 4 |  | `0bfe12091b004fa5` |
| after | 1440-dark | F1a-quotations-list--first | 0 |  | `6a9c706619c31ade` |
| after | 1440-dark | F1b-quotations-list--end | 0 |  | `4d7dbc1fa18e4365` |
| after | 1440-dark | F2a-confirmed-bookings--first | 0 |  | `1a631b15daa88d69` |
| after | 1440-dark | F2b-confirmed-bookings--end | 0 |  | `389b0c790dfe3817` |
| after | 1440-dark | F3-builder-leave--esc-after-edit | 0 |  | `82cc75b0fc573f47` |
| after | 1440-dark | F4a-restore-banner--new-quotation | 0 |  | `2e35867a3abf29f8` |
| after | 1440-dark | F4b-restore-banner--list-after-close | 0 |  | `66386c61e4606c87` |
| after | 1440-dark | F5-duplicate--with-stored-draft | 0 |  | `446e0b4afb0c9273` |
| after | 1440-dark | F6a-save-result--step2-upsert-failed | 0 |  | `52c86491bd31f312` |
| after | 1440-dark | F6b-save-result--last-step-saved | 0 |  | `17ae479354ceba37` |
| after | 1440-dark | F7a-vouchers--after-tab-switch-end | 0 |  | `c32e0a101aa52938` |
| after | 1440-dark | F7b-vouchers--booking-row | 0 |  | `8a75ecd7ce581d62` |
| after | 1440-light | F1a-quotations-list--first | 0 |  | `94560321d302fe30` |
| after | 1440-light | F1b-quotations-list--end | 0 |  | `e67191080a97c616` |
| after | 1440-light | F2a-confirmed-bookings--first | 0 |  | `fadabf1f1b5a56e7` |
| after | 1440-light | F2b-confirmed-bookings--end | 0 |  | `a6eec166f54d1939` |
| after | 1440-light | F3-builder-leave--esc-after-edit | 0 |  | `26d35bbb8b974115` |
| after | 1440-light | F4a-restore-banner--new-quotation | 0 |  | `9087980de8fdf7f9` |
| after | 1440-light | F4b-restore-banner--list-after-close | 0 |  | `0854a875918c9e2d` |
| after | 1440-light | F5-duplicate--with-stored-draft | 0 |  | `fede20d6e7f1b727` |
| after | 1440-light | F6a-save-result--step2-upsert-failed | 0 |  | `9e03d2a68f03c89c` |
| after | 1440-light | F6b-save-result--last-step-saved | 0 |  | `6806c6b29ddf89f5` |
| after | 1440-light | F7a-vouchers--after-tab-switch-end | 0 |  | `428fa5ab7454ec97` |
| after | 1440-light | F7b-vouchers--booking-row | 0 |  | `82beaad3cd07ed3b` |
| after | 390-dark | F1a-quotations-list--first | 0 |  | `1c3cd8f55fdfb95a` |
| after | 390-dark | F1b-quotations-list--end | 0 |  | `54464c8349d01272` |
| after | 390-dark | F2a-confirmed-bookings--first | 0 |  | `c97d08c2708dca37` |
| after | 390-dark | F2b-confirmed-bookings--end | 0 |  | `6a1b1add4f35939a` |
| after | 390-dark | F3-builder-leave--esc-after-edit | 0 |  | `13119f75749f6738` |
| after | 390-dark | F4a-restore-banner--new-quotation | 8 |  | `4158b652f59ed993` |
| after | 390-dark | F4b-restore-banner--list-after-close | 8 |  | `60ca04d0d9246929` |
| after | 390-dark | F5-duplicate--with-stored-draft | 0 |  | `34c47e17cfd7b962` |
| after | 390-dark | F6a-save-result--step2-upsert-failed | 0 |  | `e75c8dd524ee45e5` |
| after | 390-dark | F6b-save-result--last-step-saved | 1 |  | `5723125c4625ca85` |
| after | 390-dark | F7a-vouchers--after-tab-switch-end | 2 |  | `d5051df7c9d9f3d0` |
| after | 390-dark | F7b-vouchers--booking-row | 2 |  | `2274f2d820065f2d` |
| after | 390-light | F1a-quotations-list--first | 0 |  | `9d32547568d0113a` |
| after | 390-light | F1b-quotations-list--end | 0 |  | `8ce1f69abaf7b6e2` |
| after | 390-light | F2a-confirmed-bookings--first | 0 |  | `a61951c79621d838` |
| after | 390-light | F2b-confirmed-bookings--end | 0 |  | `1bc88e875ba8a877` |
| after | 390-light | F3-builder-leave--esc-after-edit | 0 |  | `425005bb992cd473` |
| after | 390-light | F4a-restore-banner--new-quotation | 8 |  | `55b793bfe236405c` |
| after | 390-light | F4b-restore-banner--list-after-close | 8 |  | `acdcbc4d2185f3d8` |
| after | 390-light | F5-duplicate--with-stored-draft | 0 |  | `cb75345817c50111` |
| after | 390-light | F6a-save-result--step2-upsert-failed | 0 |  | `e81f187ec30645c2` |
| after | 390-light | F6b-save-result--last-step-saved | 1 |  | `5c699a22d3419914` |
| after | 390-light | F7a-vouchers--after-tab-switch-end | 2 |  | `79282c2dbeb44a43` |
| after | 390-light | F7b-vouchers--booking-row | 2 |  | `3628f282d288b23a` |
| after | 390-light-reduced-motion | F1a-quotations-list--first | 0 |  | `9d32547568d0113a` |
| after | 390-light-reduced-motion | F1b-quotations-list--end | 0 |  | `8ce1f69abaf7b6e2` |
| after | 390-light-reduced-motion | F2a-confirmed-bookings--first | 0 |  | `a61951c79621d838` |
| after | 390-light-reduced-motion | F2b-confirmed-bookings--end | 0 |  | `1bc88e875ba8a877` |
| after | 390-light-reduced-motion | F3-builder-leave--esc-after-edit | 0 |  | `425005bb992cd473` |
| after | 390-light-reduced-motion | F4a-restore-banner--new-quotation | 8 |  | `55b793bfe236405c` |
| after | 390-light-reduced-motion | F4b-restore-banner--list-after-close | 8 |  | `acdcbc4d2185f3d8` |
| after | 390-light-reduced-motion | F5-duplicate--with-stored-draft | 0 |  | `cb75345817c50111` |
| after | 390-light-reduced-motion | F6a-save-result--step2-upsert-failed | 0 |  | `3acecebc60527f8f` |
| after | 390-light-reduced-motion | F6b-save-result--last-step-saved | 1 |  | `69156327cf8ab2a5` |
| after | 390-light-reduced-motion | F7a-vouchers--after-tab-switch-end | 2 |  | `79282c2dbeb44a43` |
| after | 390-light-reduced-motion | F7b-vouchers--booking-row | 2 |  | `3628f282d288b23a` |
