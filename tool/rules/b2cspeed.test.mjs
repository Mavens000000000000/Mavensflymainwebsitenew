// The day the owner said "the backend is very slow" — and it wasn't.
//
// ── THREE COMPLAINTS, ONE TURN ─────────────────────────────────────────
//
// 1. "Backend getting very slow" — the API was fine. The ADMIN CLIENT
//    was streaming the ENTIRE inquiries and bookings collections, with
//    no limit and no order, from the moment the console opened — and
//    booking docs carry base64 receipt images inline, so that stream
//    grows with the lifetime of the business. Persistence is off (the
//    lock-wedge fix), so every open re-downloaded all of it.
// 2. "/promo/... very slow while opening" — the promo route had no
//    prerendered file, so the SPA fallback served the HOMEPAGE shell:
//    the wrong headline for as long as ~2.5 MB of engine took to load.
// 3. "Select all leads — no option to delete" — true; the bulk bar had
//    assignment and status but no delete, so test junk accumulated.
//
// Plus: the site is B2C only now (owner decision, Aug 2026). The agent
// portal at mavensflyagents.com is a separate project; every card and
// link pointing at it comes off this site.
import { readFileSync, existsSync } from 'node:fs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const read = (p) => readFileSync(`${ROOT}/${p}`, 'utf8');

const PROV = read('lib/features/admin/admin_providers.dart');
const LEADS = read('lib/features/admin/admin_leads.dart');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

console.log('\n1. the leads screen asks for a window, not the archive');

{
  // Both raw streams, and the dashboard pair that watches the same two
  // collections, must be ordered and bounded. An unbounded snapshots()
  // on either collection anywhere in the providers file is the bug
  // coming back.
  // Since the department walls (2026-12-12) a department login asks
  // for its own leads by equality (dept, or assigned to it), as the
  // rules demand; those go through _newestLeads, which orders and
  // bounds them (and falls back to the bare equality query only while
  // the composite index is not deployed). The company-wide stream is
  // still the newest window.
  const cols = (PROV.match(/collection\('(?:inquiries|bookings)'\);/g) ?? []).length;
  const wide = PROV.match(/\breturn col\s*\.orderBy\('createdAt'[\s\S]{0,120}?\.snapshots\(\)/g) ?? [];
  // Since lead ownership (2026-12-14) one helper, _leadDocs, asks for
  // every lead stream: the newest window for a manager, and for a desk
  // the leads it holds and the available ones, both through
  // _newestLeads.
  const scoped = PROV.match(/_newestLeads\(/g) ?? [];
  const helper = PROV.match(/_newestLeads\([\s\S]{0,260}?own\.snapshots\);/)?.[0] ?? '';
  check('every inquiries/bookings stream carries a limit',
    cols >= 0 && wide.length >= 1 && wide.every((s) => /\.limit\(/.test(s)) &&
    scoped.length >= 3 && /\.limit\(limit\)/.test(helper) &&
    (PROV.match(/_leadDocs\('(?:inquiries|bookings)', me, /g) ?? []).length === 4 &&
    !/col\.where\('(?:dept|assignedTo)', isEqualTo: scope\.(?:dept|email)\)\.snapshots\(\)[\s\S]{0,40}read\),\s*\n\s*col\.where\('assignedTo'/.test(PROV),
    `${wide.length} company-wide, ${scoped.length} department`);
  check('and an order, so the window is the NEWEST leads',
    wide.every((s) => /orderBy\('createdAt', descending: true\)/.test(s)) &&
    /orderBy\('createdAt', descending: true\)/.test(helper));
  check('a department without the index yet still gets its leads, unordered',
    /orElseLive\(/.test(helper) && /own\.snapshots\);/.test(helper));
  {
    const idx = JSON.parse(read('firestore.indexes.json')).indexes
      .map((i) => `${i.collectionGroup}:${i.fields.map((f) => `${f.fieldPath} ${f.order}`).join(',')}`);
    check('the four indexes those queries need are in firestore.indexes.json',
      ['inquiries', 'bookings'].every((c) => ['dept', 'assignedTo'].every((f) =>
        idx.includes(`${c}:${f} ASCENDING,createdAt DESCENDING`))), idx.join(' | '));
  }
  check('the window is user-widened, not hardcoded per screen',
    /class LeadsWindow extends Notifier<int>/.test(PROV) &&
    /void widen\(\)/.test(PROV));
  check('the screen offers Load older when the window is full',
    /Load older leads/.test(LEADS) &&
    /all\.length >= ref\.watch\(leadsWindowProvider\)/.test(LEADS),
    'a clipped list with no way to reach past it hides real leads');
  check('search is debounced',
    /_searchDebounce =\s*Timer\(const Duration\(milliseconds: 250\)/.test(LEADS));
  check('and the debounce timer is disposed',
    /_searchDebounce\?\.cancel\(\);\s*\n\s*super\.dispose\(\)/.test(LEADS));
}

console.log('\n2. bulk delete exists, and deletes the WHOLE lead');

{
  const del = /Future<int> bulkDeleteLeads\(List<Lead> leads\) async \{[\s\S]*?\n  \}/
    .exec(PROV)?.[0] ?? '';
  check('bulkDeleteLeads exists', del.length > 0);
  check('it deletes the notes thread, not just the parent',
    /'notes',/.test(del),
    'Firestore never cascade-deletes; orphaned history accumulates');
  check("a booking's uploaded documents go with it",
    /if \(lead\.kind == LeadKind\.booking\) 'documents'/.test(del),
    'passport/CNIC scans must not outlive their record');
  check('batches stay under the 500-op ceiling',
    /ops >= 400/.test(del));
  check('subdocuments are enqueued BEFORE their parent',
    del.indexOf("doc.collection(sub)") < del.indexOf('batch.delete(doc);'),
    'an interrupted run must never leave an invisible orphan pile');
  check('the single-lead delete rides the same path',
    /Future<void> deleteLead\(Lead lead\) async \{\s*\n\s*await bulkDeleteLeads\(\[lead\]\);/
      .test(PROV),
    'two delete paths means one of them forgets the subcollections');

  check('the bulk bar has the Delete action', /label: 'Delete',/.test(LEADS));
  // The dialog moved off the bespoke bulk bar onto the screen when the
  // list became a shared table, so it takes the selection as an
  // argument now. What it SAYS is asserted below and is unchanged —
  // that is the part that protects a customer's passport scan.
  check('deleting asks first — the only bulk action with no undo',
    /_confirmDeleteLeads\(context, leads\)/.test(LEADS) &&
    // and the table's generic "Delete N rows?" is suppressed, so the
    // operator sees the one that counts each kind, not two dialogs.
    /confirms: false,/.test(LEADS));
  check('the confirmation counts each kind',
    /inquir\$\{inquiries == 1 \? 'y' : 'ies'\}/.test(LEADS));
  check('and warns that bookings carry uploaded documents',
    /passport \/ CNIC/.test(LEADS));
  // Dart wraps long literals as '...' '...' — join them before matching.
  const LEADS_FLAT = LEADS.replace(/'\s*\n\s*'/g, '');
  check('a rules refusal names the Super Admin requirement',
    /needs the Super Admin account/.test(LEADS_FLAT),
    'rules allow lead deletes for isSuperAdmin only');
  check('and names WHICH account is signed in',
    /you are signed in as \$who/.test(LEADS_FLAT),
    '"delete not working" must self-diagnose: the refusal shows the ' +
      'account so the operator knows to switch to the Super Admin login');

  // The hotel desk's per-request delete — the button the CEO uses to
  // clear ZZ test requests — batches five targets. Since the campaign
  // form began attaching passports, a request can carry a `documents`
  // subcollection; deleting the request must take those scans with it.
  const DESK = read('lib/features/admin/admin_hotel_desk.dart');
  const reqDel = /Future<void> _confirmDeleteRequest\([\s\S]*?\n\}/
    .exec(DESK)?.[0] ?? '';
  check('the hotel-desk request delete exists', reqDel.length > 0);
  check('it deletes the passport documents subcollection too',
    /collection\('hotelRequests'\)\s*\n?\s*\.doc\(r\.id\)\s*\n?\s*\.collection\('documents'\)/
      .test(reqDel),
    'Firestore never cascade-deletes: without this, deleting a request ' +
      'orphans customer passport scans invisibly in the database');
  check('documents are enqueued before the batch commits',
    reqDel.indexOf("collection('documents')") < reqDel.indexOf('batch.commit()'));
  check('its refusal also names the signed-in account',
    /you are signed in as \$who/.test(reqDel));
}

console.log('\n3. the promo route prerenders the campaign, not the homepage');

{
  const PRE = read('tool/seo/prerender.mjs');
  const PROMO = read('tool/seo/promo.mjs');
  // The REST reader promo and posts now share. The endpoint moved here
  // when the news prerenderer needed the same decode-fetch-retry loop;
  // two copies of a retry loop is how one of them ends up without the
  // timeout.
  const REST = read('tool/seo/firestore-rest.mjs');
  check('the prerenderer renders campaign routes',
    /promoRoutes\(/.test(PRE) && /allRoutes/.test(PRE));
  // Campaign heads are de-duplicated against the static manifest, the
  // same defence news posts have: check_meta hard-fails the build on a
  // duplicate title, and Duplicate copies a campaign's seo map
  // verbatim, so publishing the copy would have failed every deploy.
  check('campaign titles are de-duplicated against the manifest',
    /promoRoutes\(\{[\s\S]{0,200}takenTitles/.test(PRE) &&
    /unique\(clampedTitle/.test(PROMO));
  // Nothing flips `status` when a visibility window closes, so an
  // ENDED campaign reads `published` for ever. Its fare must not stay
  // on the crawlable page and in the held-breath splash.
  check('an expired campaign stops advertising its fare',
    /const ended = /.test(PROMO) && /!ended && \(c\.fareFrom/.test(PROMO));
  check('campaign content is fetched from the LIVE CMS doc',
    /firestore\.googleapis\.com/.test(REST) &&
    /'marketingPages'/.test(PROMO));
  // The same live-fetch guarantee for editorial content: /news/:id
  // rendered from Firestore in the app and was prerendered nowhere, so
  // every post ever written was invisible to GPTBot, OAI-SearchBot,
  // PerplexityBot and ClaudeBot — none of which runs JavaScript, and all
  // of which robots.txt already welcomes.
  const POSTS = read('tool/seo/posts.mjs');
  check('news posts are prerendered from the live collection too',
    /postRoutes\(/.test(PRE) && /'posts'/.test(POSTS));
  check('and the /news index links to each one, so none is an orphan',
    /indexLinks/.test(PRE) && /indexLinks/.test(POSTS));

  // Every FUTURE campaign, not just the Saudi promo: the editor
  // maintains a public slugs-only _index doc, the build reads it, and
  // any published campaign gets its prerendered page without touching
  // this repo. The seed list survives as a belt for pages that predate
  // the index.
  check('slugs are discovered from the public _index, not only hardcoded',
    /get\('_index'\)/.test(PROMO) &&
    /await allSlugs\(get\)/.test(PROMO));
  check('index slugs are validated slug-shaped before use',
    /\^\[a-z0-9\]\[a-z0-9-\]\{1,80\}\$/.test(PROMO),
    'the index is staff-writable; a typo must not become a path');
  const MKT = read('lib/features/admin/admin_marketing.dart');
  check('saving ANY campaign registers its slug in the index',
    /doc\('_index'\)/.test(MKT) &&
    /FieldValue\.arrayUnion\(\[slug\]\)/.test(MKT));
  check('the _index doc never renders as a portfolio row',
    /d\.id != '_index'/.test(MKT));
  check('the snapshot parachute supports many campaigns (keyed map)',
    /snap\[slug\] && snap\[slug\]\.fields/.test(PROMO));

  // The campaign PAGE is generic too: passports and the locked airline
  // come from the campaign's own CMS fields, not from code.
  const CAMPSCR = read('lib/features/marketing/campaign_screen.dart');
  check('passport slots follow the campaign switch, not a hardcoded true',
    /collectPassports: widget\.campaign\.showPassport,/.test(CAMPSCR));
  check("the form's locked airline comes from the CMS airline field",
    /lockedAirline: s\('airlineName'\)\.isEmpty/.test(CAMPSCR));
  check('a committed snapshot is the parachute, loudly',
    existsSync(`${ROOT}/tool/seo/promo-snapshot.json`) &&
    /LIVE FETCH FAILED/.test(PROMO),
    'a Firestore blip must not fail the build or regress the headline');
  check('an unpublished campaign gets no public page',
    /!== 'published'\) return null/.test(PROMO));
  check('the CMS noindex flag reaches the page',
    /noindex: ended \|\| seo\.noindex === true/.test(PROMO) &&
    /name="robots" content="noindex"/.test(PRE));
  check('and a noindex page stays out of the sitemap',
    /allRoutes\.filter\(\(r\) => !r\.noindex\)\.map/.test(PRE));
  check('admin campaign text is escaped before it becomes HTML',
    /\.replace\(\/&\/g, '&amp;'\)/.test(PROMO));
  check('the splash carries the fare and the window — what the ad promised',
    /bootExtra/.test(PROMO) && /route\.bootExtra/.test(PRE));
  // The D2 rule, on this renderer too: a free-text fare note whose
  // money-shaped numbers disagree with the structured pair is not
  // rendered. The first version of the emitter pasted the note verbatim
  // and put "135,000–145,000" back on a page whose fare is 115–140.
  check('a fare note that contradicts the structured fare is dropped',
    /noteContradictsFare\(c\.fareNote, c\.fareFrom, c\.fareTo\)/.test(PROMO));
  check('mirroring the money-shaped number rule, not a looser one',
    /\\d\{1,3\}\(\?:,\\d\{3\}\)\+\|\\d\{5,\}/.test(PROMO),
    'a four-digit year flagged as money teaches the admin to ignore warnings');
  {
    // Executed, not just matched: the exact live contradiction.
    const src = /const moneyIn =[\s\S]*?function noteContradictsFare[\s\S]*?\n\}/
      .exec(PROMO)[0];
    // eslint-disable-next-line no-new-func
    const fn = new Function(`${src}; return noteContradictsFare;`)();
    check('the live stale note ("from PKR 135,000–145,000*") is refused',
      fn('Promotional fares from PKR 135,000–145,000*', '115,000', '140,000'));
    check('a CONSISTENT note still renders',
      !fn('Promotional fares from PKR 115,000*', '115,000', '140,000'));
    check('a note with no numbers still renders',
      !fn('Subject to availability and fare class', '115,000', '140,000'));
    check('a year is not money',
      !fn('Saudi Promo 2026 special', '115,000', '140,000'));
  }
}

console.log('\n4. the site is B2C: the agent-portal surface is gone');

{
  // The accounts system itself lives at mavensflyagents.com (a separate
  // project). What this site carried was signage pointing at it.
  const dartFiles = [
    'lib/core/constants/app_constants.dart',
    'lib/core/widgets/footer.dart',
    'lib/features/contact/contact_screen.dart',
    'lib/features/about/about_screen.dart',
    'lib/features/home/home_sections.dart',
    'lib/features/home/home_screen.dart',
    'lib/features/home/marketplace_section.dart',
    'lib/features/home/premium_sections.dart',
  ];
  const all = dartFiles.map((f) => [f, read(f)]);
  for (const [f, s] of all) {
    check(`${f.split('/').pop()} has no agent-portal reference`,
      !/b2bPortalUrl|mavensflyagents|B2bBand|Partner Portal|travel agent/i
        .test(s),
      'the B2B signage is back');
  }
  check('the marketplace chip reads Support, not Support & B2B',
    /_Category\('support', 'Support', Icons\.support_agent_outlined\)/
      .test(read('lib/features/home/marketplace_section.dart')));
  check('llms.txt no longer advertises the portal',
    !/mavensflyagents/.test(read('web/llms.txt')));

  const DASH = read('lib/features/admin/admin_dashboard.dart');
  // The owner brought agent accounts back on 2026-12-14: Accounts
  // opens and maintains them under Finance. (This check used to
  // assert the entry was gone.)
  check('the accounting sidebar has a Travel Agents entry again',
    /'Travel Agents',\s*\n\s*\(\) => const FinPartiesScreen\(type: 'agent'\)/
      .test(DASH));
  check('and the decision is recorded where the entry is',
    /B2B agent accounts are back \(owner, 2026-12-14\)/.test(DASH),
    'an unexplained entry reads as an accident and gets removed');

  const INV = read('lib/features/admin/admin_invoices.dart');
  check('new invoices go straight to B2C — no chooser',
    /void _newDocument\(BuildContext context\) \{\s*showInvoiceEditor\(context,[^;]{0,80}partyType: 'b2c'\);/
      .test(INV));
  check('historical B2B documents still RENDER',
    /isB2b \? 'B2B — Travel Agent' : 'B2C — Customer'/.test(INV),
    'removing the workflow must not hide existing records');

  // Deliberately KEPT: campaign b2bTiers renders publicly as "Group
  // Booking Rewards" — a B2C group-volume section on the live SAUDIA
  // campaign. The field name is unfortunate; the feature is not B2B.
  check('the campaign group-rewards section survives',
    /b2bTiers/.test(read('lib/data/models/marketing_page.dart')));
}

console.log('\n5. the server stops paying for nothing');

{
  const CRON = read('server/crons.js');
  check('a pull that did nothing writes no audit doc',
    /worthRecording/.test(CRON) && /if \(worthRecording\) \{/.test(CRON),
    '~720 identical documents a day, forever');
  const FAN = read('functions/request-fanout.js');
  check('escalation reads the vendor list once per sweep, not per request',
    /vendorsOnce \?\?= await db\.collection\("vendors"\)/.test(FAN));
  const APP = read('server/app.js');
  check('campaign counters increment atomically when the sentinel exists',
    /if \(FieldValue\) \{[\s\S]{0,200}?FieldValue\.increment\(1\)/.test(APP));
  check('and the sentinel is injected from index.js',
    /createApp\(db, \{\s*\n\s*log, auth, FieldValue: admin\.firestore\.FieldValue,\s*\n\s*\}\);/.test(
      read('server/index.js')));
}

console.log('\n6. an invoice deletes WITH its ledger entries, or not at all');

{
  // "Where is the delete button??" — Invoices & Receipts had none. But
  // an invoice is not a lead: saving one auto-posts a sale voucher, and
  // an advance posts a receipt voucher under `number-ADV`. A delete
  // that removes only the document leaves those vouchers quietly
  // inflating receivables and revenue forever — worse books than the
  // junk document itself.
  const PROV2 = read('lib/features/admin/admin_providers.dart');
  // Since release 24 the delete takes a listener for what it has to say
  // (twins under one number), and runs as one transaction that reads the
  // invoice first instead of a batch: Paid moved by another desk in the
  // second before the delete asks for a fresh turn.
  const del = /Future<int> deleteInvoiceDoc\(InvoiceDoc doc,?[\s\S]*?\) async \{[\s\S]*?\n  \}/
    .exec(PROV2)?.[0] ?? '';
  check('deleteInvoiceDoc exists', del.length > 0);
  check('it sweeps the number AND its suffixed refs in one range query',
    /isGreaterThanOrEqualTo: doc\.number/.test(del) &&
    /isLessThan: '\$\{doc\.number\}\\uf8ff'/.test(del),
    'the -ADV advance voucher would be orphaned');
  // What the invoice posted for itself is told in one place, for the
  // cancel too: the stamp 'AUTO ·', and what the server posts, which has
  // none (test/cancel_and_delete_test.dart holds both against the books).
  const OWN = /bool isInvoicesOwnEntry\([\s\S]*?\n(?=\n)/
    .exec(read('lib/data/invoice_cancel.dart'))?.[0] ?? '';
  check('only the entries the invoice posted for itself are deleted',
    /if \(!isInvoicesOwnEntry\(t,[\s\S]{0,80}?\{\s*continue;/.test(del) &&
    /startsWith\('AUTO ·'\)/.test(OWN),
    "an accountant's hand-posted entry against the same ref must stay");
  check('document and vouchers go in ONE step, a transaction that reads the invoice first',
    /final ref = _db\.collection\('invoices'\)\.doc\(doc\.id\);/.test(del) &&
    /_inTransaction\(\(tx\) async \{[\s\S]*?tx\.delete\(d\.reference\);[\s\S]*?tx\.delete\(ref\);/.test(del) &&
    !/batch\.delete\(/.test(del),
    'a partial delete is corrupted books');

  const INV2 = read('lib/features/admin/admin_invoices.dart');
  // Same move: off _InvoiceTile, onto the screen, taking the document.
  check('every row carries the delete button',
    /tooltip: 'Delete',/.test(INV2) &&
    /_confirmDeleteDoc\(context, d\)/.test(INV2));
  check('the confirmation explains the ledger consequence',
    /receivables and revenue go back/.test(INV2));
  check('a PAID invoice names its separate receipt document',
    /(?:its|each) receipt is a separate/.test(INV2),
    'deleting the invoice does not delete the RCP row, and silence there reads as a bug');
  const INV2_FLAT = INV2.replace(/'\s*\n\s*'/g, '');
  check('a rules refusal names the Super Admin requirement',
    /needs the Super Admin account/.test(INV2_FLAT));
  check('and names WHICH account is signed in',
    /you are signed in as \$who/.test(INV2_FLAT));
  check('the page subtitle no longer advertises B2B billing',
    !/B2B agent billing/.test(INV2));
}

console.log('\n7. the promo form is second, and passports stay private');

{
  const CAMP = read('lib/features/marketing/campaign_screen.dart');
  // "ticket performa should be in second section" — the form block must
  // sit between the hero and the fare showcase in the build order.
  const formAt = CAMP.indexOf('02 · PLAN YOUR TRIP');
  const fareAt = CAMP.indexOf('03 · The promotional fare');
  check('the form is the second section, before the fare showcase',
    formAt !== -1 && fareAt !== -1 && formAt < fareAt,
    `form at ${formAt}, fare at ${fareAt}`);
  check('the campaign form collects passports (per the CMS switch)',
    /collectPassports: widget\.campaign\.showPassport,/.test(CAMP));
  // The form mounted is the one the campaign's SERVICE implies — every
  // page used to show the flight itinerary form whatever it sold. And
  // now the campaign's OWN questions when marketing has edited them:
  // `campaignForm` is the single resolver the public page, the admin
  // preview and the form builder all go through, so they cannot
  // disagree about which spec is in force.
  check('the form is chosen by the campaign service, not hardcoded',
    /child: _serviceForm\(\),/.test(CAMP) &&
    /campaignForm\(widget\.form, key\)/.test(CAMP));

  const FORM = read('lib/features/flights/flight_inquiry_section.dart');
  check('the ordinary flights form does NOT — the flag defaults off',
    /this\.collectPassports = false,/.test(FORM));
  check('slots follow the selected traveller count',
    /_adults \+ _children \+ _infants/.test(FORM) &&
    /for \(var i = 0; i < n; i\+\+\) _passportSlot\(i\)/.test(FORM));
  check('each slot carries the small gender heading',
    /Text\('Gender',/.test(FORM) &&
    /const \['Male', 'Female'\]/.test(FORM));
  check('every slot is optional — attaching never gates the submit',
    !/validator/.test(
      /Widget _passportSlot[\s\S]*?\n  \}/.exec(FORM)?.[0] ?? 'validator'));
  check('uploads ride AFTER the confirmation, never before',
    /_submitted = true;[\s\S]{0,700}unawaited\(_uploadPassports\(outcome\.docId\)\)/
      .test(FORM),
    'a failed scan upload must not un-confirm a saved request');
  check('scans land in the request documents subcollection',
    /collection\('hotelRequests'\)[\s\S]{0,80}collection\('documents'\)/
      .test(FORM));
  check('the desk-visible stamp is a COUNT, never image data',
    /'passports': \{\s*\n\s*'count': ok,/.test(FORM));
  check('an oversized image is refused BEFORE submit, with advice',
    /picked\.bytes > 900 \* 1024/.test(FORM),
    'a write bouncing off the 1MB document limit after confirmation helps nobody');

  const PICKER = read('lib/features/flights/passport_picker_web.dart');
  check('the picker downscales on the device',
    /maxSide = 1600/.test(PICKER) && /toDataUrl\('image\/jpeg'/.test(PICKER));

  const RULES = read('firestore.rules');
  check('rules: anyone may attach, ONLY staff may read a passport',
    /match \/hotelRequests\/\{id\}[\s\S]{0,900}match \/documents\/\{docId\} \{\s*\n\s*allow create: if true;\s*\n\s*allow read: if hasPerm\('procurement\.view'\);/
      .test(RULES),
    'a passport image must never be publicly readable');

  // The PII line that must hold: nothing passport-shaped may enter the
  // vendor row builder, which is the only road to a supplier's sheet.
  const VROW = read('functions/vendor-row.js');
  // "Documents ready?" is a legitimate visa column — a yes/no about
  // readiness, not the documents themselves. The tokens that would mean
  // an actual leak are the scan payload, the passport kind, the gender
  // field, and any read of the documents SUBCOLLECTION.
  check('the vendor row knows nothing about passport scans',
    !/passport|dataUri|\bgender\b/i.test(VROW) &&
    !/collection\(['"]documents['"]\)/.test(VROW),
    'a supplier must never receive identity documents');
}

console.log(`\nb2cspeed: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
