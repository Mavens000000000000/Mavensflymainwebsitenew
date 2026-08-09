# Regulatory & compliance notes

Researched against primary sources on 2026-08-05. Evidence tiers:

- **(A)** official / government source, URL given
- **(B)** credible secondary source
- **(C)** could not verify — treat as an open question, do not rely on it

This file records what the law appears to require of the *website*. It is
not legal advice, and the open questions at the end genuinely need the
owner (or a Pakistani lawyer) to answer.

---

## What was changed, and what deliberately was not

**Changed — "certified Umrah experts" → "our Umrah desk"** (3 strings in
the Umrah customizer). This is a different kind of claim from #3 below
and does not wait on the owner: there is no certifying body named, and no
standard certification for the role that the owner could produce a number
for. Under PCPA s.21(h) it reads as a representation of approval or
endorsement. The replacement loses nothing factual — a human specialist
still handles the request — so there was no accurate marketing to
protect.

**Deliberately NOT changed — "Licensed Pvt Ltd"** (7 places) and
"licensed Pakistani travel agency". These are item #3 below, logged as
awaiting the owner's answer. The claim may well be accurate, in which
case it is the company's strongest trust signal, and removing accurate
marketing on a guess would be its own mistake. It is resolvable the
moment the owner supplies a DTS number — unlike "certified", which has
nothing to resolve to.

(Strictly, a private limited company is *registered* with SECP, not
*licensed*; the travel-agency licence is the separate DTS instrument. If
the owner turns out not to hold a DTS licence, "Registered Pvt Ltd" is
the accurate phrase and the badge keeps working.)

---

## The one thing that needs a decision

The site describes MavensFly as a **"licensed Pakistani travel agency"**
in roughly twenty places across the app and the prerendered SEO copy.

- **(A) Travel Agencies Act 1976, s.6(1)**: *"no person shall hold
  himself out or act as a travel agency unless he holds a licence."*
  [Pakistan Code](https://pakistancode.gov.pk/pdffiles/administratorca62d882690244e6d85f1f85b8661276.pdf)
  In Punjab this is administered as the **DTS licence** (s.15 allows
  delegation to provinces).
- **(A) Punjab Consumer Protection Act 2005, s.21(h)**: it is an offence
  to represent that a provider has *"any sponsorship, approval,
  endorsement or affiliation"* it does not have.
  [Punjab Laws](http://punjablaws.gov.pk/laws/477.html)

So the claim is either the company's strongest trust signal or a legal
exposure, depending on a fact only the owner holds.

**Nothing has been changed in this particular copy.** (One adjacent
claim was changed — see "What was changed, and what deliberately was
not" above.) The claim may well be accurate,
and removing accurate marketing would be its own mistake. Instead
`lib/core/constants/credentials.dart` was added with every field blank:
fill in what is actually held and the numbers render site-wide; leave
blank and the site says exactly what it says today.

Competitor research points the same way commercially — rivals publish the
**number**, not the adjective ("Govt Licence #9883", "IATA Accredited
since 2012"). A checkable number is both stronger and safer than an
unverifiable "licensed".

---

## Licensing landscape

### Umrah — UGO is a real, separate licence

**(A) Hajj and Umrah (Regulation) Act, 2024 (Act XVII of 2024)**,
assented 29 Aug 2024 —
[MoRA PDF](https://www.mora.gov.pk/SiteImage/Misc/files/hajj%20and%20umrah%20act%20notified.pdf)

| Section | Effect |
|---|---|
| s.2(xxvi) | "Umrah group organizer" = provider **duly licenced/registered/enrolled** by the division |
| s.2(iv) | "company" = incorporated under Companies Act 2017 **and** registered under this Act |
| s.10 | Competent authority has exclusive power to grant/renew/suspend a UGO licence, **to private limited companies** |
| s.12 | Granted on deposit of security and prescribed conditions |
| s.13 | Organiser liable for acts/omissions causing pilgrim hardship |
| s.14 | 4-member Complaint Disposal Committee |
| s.16 | Penalties: blacklisting, cancellation, forfeiture of guarantee, compensation |

**UGO ≠ HGO.** HGO (ss.5–8) is tied to Hajj quota allocation; UGO
(ss.10–12) has no quota and sits under a separate Umrah policy (s.9).
**Not claiming HGO is correct** — the Hajj page already avoids it
deliberately.

**(C) Open:** the Act contains no explicit offence for selling Umrah
*without* a UGO licence — s.16 penalties read as applying *to* licensed
organisers. It could not be verified that the Umrah registration rules
under ss.10/12 have been formally notified and opened for application.

**(B)** MoRA has constituted an Umrah Policy Committee and published an
approved-operator list (113 operators for 1447H), stating that
**complaints will only be entertained against approved companies** —
[Radio Pakistan](https://www.radio.gov.pk/16-09-2025/mora-releases-list-of-113-approved-umrah-tour-operators).

**(A)** Historical MoRA operator lists record each operator's **DTS
licence number and IATA code**, i.e. DTS appears to be a de facto
prerequisite for Umrah attestation.

### Saudi side — Nusuk Masar

**(A)** The Ministry of Hajj & Umrah launched External Agents
Qualification and Final Contracting for **1448 AH** via Masar Nusuk,
with standardised electronic contracts and QR verification —
[SPA](https://www.spa.gov.sa/en/N2583281).

**(B)** From **10 June 2025** accommodation must be in
Ministry-of-Tourism-licensed hotels, contracted electronically on Nusuk
Masar **before visa issuance**.

Practical effect: a Pakistani agency cannot self-issue Umrah visas. It
must be a qualified external agent contracted to a licensed Saudi Umrah
company. **(C)** Exact qualification criteria and fees unverified.

### General travel agency

**(A) Punjab DTS** fees — [dts.punjab.gov.pk](https://dts.punjab.gov.pk/node/50):
ticketing only Rs 8,000 fee / Rs 200,000 guarantee; ticketing + group
tours + accommodation Rs 20,000 / Rs 400,000. Office ≥ 250 sq ft.

**(A)** Travel Agencies Act s.7 requires a business guarantee fund;
s.8(2) requires the approved **rate list posted conspicuously in the
office**; s.14 penalty is a fine up to Rs 25,000, on Federal Government
complaint only.

**(B)** IATA accreditation is commercial, not legal — voluntary, with DTS
as a prerequisite.

**(C) Do not claim PCAA regulation** — no evidence PCAA licenses travel
agencies; it regulates operators and airports, not ticket resellers.

---

## Website disclosure checklist

| # | Display / state | Tier | Status |
|---|---|---|---|
| 1 | Legal name + **SECP incorporation (CUIN)** | A (premises/publications); C for website specifically | ⬜ needs number |
| 2 | Registered office address, phone, email, website | **A** — Companies Act s.22 | ✅ in footer + schema |
| 3 | **DTS licence number + province** — or stop describing the company as licensed | **A** — Travel Agencies Act s.6 | ⬜ **needs decision** |
| 4 | Umrah status stated accurately: own MoRA registration **or** named approved partner | **A** — Act 2024 + PCPA s.21(h) | ⬜ **needs decision** |
| 5 | Explicit "we do not sell Hajj packages / hold no HGO licence" | A | ✅ Hajj page is intent-only, no price, no licence claim |
| 6 | Note that Umrah visas require Nusuk Masar hotel contracting | A/B | ⬜ could add to the visa guide |
| 7 | Written T&Cs and refund/cancellation policy shown before payment | A (PCPA s.20 for goods; prudent for services) | ✅ `/info/terms-and-conditions`, `/info/refund-policy` |
| 8 | Prices: currency, inclusions/exclusions, validity window; honour advertised prices | **A** — PCPA s.22 (bait advertising) | ⚠️ partial — see below |
| 9 | Complaint mechanism + escalation to MoRA CDC and Consumer Court | **A** — Act 2024 s.14; PCPA ss.23, 26 | ⬜ not stated |
| 10 | Payments to the company bank account; receipt + signed agreement issued | B — MoRA guidance | ✅ bank transfer + receipt upload |
| 11 | Disclose licence/qualification status | **A** — PCPA s.16 | ⬜ tied to #3/#4 |
| 12 | Visa assistance framed as assistance only, no guarantee of issuance | C — prudence | ✅ wording avoids guarantees |
| 13 | Staff described by role, not by unnamed certification | **A** — PCPA s.21(h) | ✅ "certified Umrah experts" → "our Umrah desk" (3 places) |

### On #8 — pricing

**(A) PCPA s.22** prohibits advertising a price you cannot reasonably
supply at. The site publishes "from" prices and states they are
indicative and confirmed before booking, which is the right shape.

Two gaps against market convention (from competitor research):

- **Occupancy basis is not stated.** Competitors publish per person on a
  named basis — "quad sharing", "Double 244,643 / Triple 208,003 /
  Quad 180,829". Ours says "per person" without saying on what basis,
  which is the ambiguity most likely to produce a disputed quote.
- **Seasonal pricing is not separated.** Ramadan is the market's peak and
  rivals price it explicitly. `/ramadan-umrah-packages-2027` exists but
  carries base-season prices.

Neither is unlawful; both are worth fixing for the same reason — a price
the customer misunderstood is a price the desk has to argue about later.

**(C) No Pakistan-specific rule on publishing Umrah/Hajj prices was
found.** No MoRA notification, no PEMRA code provision. General law
(PCPA ss.21–22, Travel Agencies Act s.8) is what applies.

---

## Questions only the owner can answer

1. Does MavensFly hold a current **DTS (Punjab) licence** — number,
   category, expiry?
2. Is it on MoRA's **approved Umrah company list** (1447/1448H)?
   Registration number and date?
3. If not registered itself, **which approved UGO fulfils its Umrah
   bookings**, and is there a written sub-agency agreement?
4. Is there a **Masar Nusuk external-agent contract** with a licensed
   Saudi Umrah company, or does it go through a third party?
5. **IATA accreditation** — held, or ticketing via a consolidator?
6. **SECP CUIN**, NTN, and PRA sales-tax registration numbers.
7. Bank guarantee lodged under Travel Agencies Act s.7 / DTS — amount and
   category?
8. What is the actual refund/cancellation policy, and who handles
   complaints?

**Biggest unresolved risk:** whether MoRA's Umrah registration rules
under ss.10/12 are notified and open for application. Worth confirming
directly with MoRA (info@mora.gov.pk, +92 51 9207161) before publishing
any claim of Umrah registration.

---

## Do not publish

- IATA / PCAA / MoRA logos or numbers not actually held
- "Government approved" wording without a number behind it
- Hajj packages or prices (no HGO licence claimed)
- Self-serving `aggregateRating` / `Review` schema on the company's own
  Organization node — prohibited by Google's structured-data policy and a
  manual-action risk
