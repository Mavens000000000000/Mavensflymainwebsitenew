import '../../core/constants/brand_images.dart';
import 'content_models.dart';

/// Guide library — placeholder editorial content, admin-editable later.
const guides = <Guide>[
  Guide(
    slug: 'how-to-perform-umrah',
    imageUrl: BrandImages.haramAerial,
    title: 'How to Perform Umrah — Step by Step',
    tagline: 'The four pillars of Umrah explained simply',
    category: 'umrah',
    sections: [
      GuideSection('1. Ihram',
          'Before crossing the Miqat, perform ghusl, wear the two white '
          'garments (men) or regular modest dress (women), pray two rakats, '
          'and make the intention: "Labbayk Allahumma Umrah." From this '
          'moment the restrictions of Ihram apply — no perfume, no cutting '
          'hair or nails, and no arguing.'),
      GuideSection('2. Tawaf',
          'On reaching Masjid al-Haram, perform seven circuits of the Kaaba '
          'counter-clockwise, beginning and ending at the Black Stone. Men '
          'uncover the right shoulder (idtiba) and walk briskly in the '
          'first three circuits (raml). Recite freely — there are no fixed '
          'duas except between the Yemeni corner and Black Stone: "Rabbana '
          'atina fid-dunya hasanah…"'),
      GuideSection('3. Sa\'i',
          'Pray two rakats behind Maqam Ibrahim, drink Zamzam, then walk '
          'seven lengths between Safa and Marwah, remembering Hajar\'s '
          'search for water. Men jog gently between the green lights.'),
      GuideSection('4. Halq or Taqsir',
          'Complete your Umrah by shaving the head (halq — more rewarding '
          'for men) or trimming the hair (taqsir). Women trim a fingertip\'s '
          'length. The restrictions of Ihram are now lifted. May Allah '
          'accept your Umrah.'),
    ],
  ),
  Guide(
    slug: 'ihram-guide',
    imageUrl: BrandImages.ihramPilgrims,
    title: 'Ihram: Rules, Miqat Points & Common Mistakes',
    tagline: 'Enter the sacred state with confidence',
    category: 'umrah',
    sections: [
      GuideSection('What Ihram really is',
          'Ihram is a state of intention and restriction, not just the '
          'white garments. It begins with niyyah and talbiyah at the Miqat '
          '— for flights from Pakistan, usually announced over Yalamlam or '
          'Qarn al-Manazil; many pilgrims simply assume Ihram at the '
          'airport or on board before the announcement.'),
      GuideSection('What is not allowed',
          'Perfume or scented soap, cutting hair or nails, hunting, marriage '
          'proposals, intimacy, and for men: sewn fitted clothing and '
          'covering the head; for women: covering the face with a fitted '
          'niqab (a loose drape is used instead).'),
      GuideSection('Common mistakes to avoid',
          'Passing the Miqat without intention (requires a damm), using '
          'scented wipes, and treating Ihram as clothing only. Keep a small '
          'unscented toiletry kit and assume Ihram early — it is valid to '
          'do so before the Miqat.'),
    ],
  ),
  Guide(
    slug: 'ziyarat-makkah',
    imageUrl: BrandImages.haramAerial,
    title: 'Ziyarat in Makkah: Places to Visit',
    tagline: 'Walk where revelation began',
    category: 'umrah',
    sections: [
      GuideSection('Jabal al-Noor & Cave of Hira',
          'The mountain where the first verses of the Quran descended. The '
          'climb takes 45–90 minutes and is steep — go at dawn, carry '
          'water, and remember that visiting is history, not ritual.'),
      GuideSection('Jabal Thawr',
          'The cave that sheltered the Prophet ﷺ and Abu Bakr (RA) during '
          'the Hijrah, south of the city.'),
      GuideSection('Mina, Muzdalifah & Arafat',
          'The plains of Hajj are moving to see even outside the season — '
          'especially Masjid Nimrah and Jabal ar-Rahmah at Arafat.'),
      GuideSection('Other stops',
          'Masjid Aisha (Taneem) — the nearest Miqat for a repeat Umrah; '
          'Jannat al-Mualla cemetery; the Kiswah factory and the Two Holy '
          'Mosques Architecture Exhibition.'),
    ],
  ),
  Guide(
    slug: 'ziyarat-madinah',
    imageUrl: BrandImages.nabawiDome,
    title: 'Ziyarat in Madinah: Places to Visit',
    tagline: 'The city that loved the Prophet ﷺ',
    category: 'umrah',
    sections: [
      GuideSection('Masjid Quba',
          'The first mosque of Islam. The Prophet ﷺ said that whoever '
          'purifies at home and prays two rakats at Quba earns the reward '
          'of an Umrah.'),
      GuideSection('Uhud',
          'Stand before the mountain the Prophet ﷺ said "loves us and we '
          'love it," and give salam to Hamza (RA) and the martyrs.'),
      GuideSection('Masjid al-Qiblatain',
          'Where the qiblah turned from Jerusalem to Makkah in the middle '
          'of prayer.'),
      GuideSection('Jannat al-Baqi & the Seven Mosques',
          'The blessed cemetery beside the Prophet\'s Mosque, and the '
          'Trench battlefield sites. Our guided Ziyarat covers all of these '
          'with historical narration.'),
    ],
  ),
  Guide(
    slug: 'umrah-packing-checklist',
    imageUrl: BrandImages.packedSuitcase,
    title: 'Umrah Packing Checklist',
    tagline: 'Everything you need, nothing you don\'t',
    category: 'umrah',
    sections: [
      GuideSection('Documents',
          'Passport (6+ months), e-visa printout, vaccination certificates, '
          'hotel vouchers, emergency contacts, and photocopies stored '
          'separately. Save our WhatsApp before you fly.'),
      GuideSection('For Ihram & prayer',
          'Two Ihram sets (men), unscented soap and Vaseline, a money belt '
          'that works with Ihram, prayer mat, compact Quran or app, dua '
          'book, and comfortable sandals you can slip off for the mosque.'),
      GuideSection('Health & comfort',
          'Regular medicines with prescriptions, blister plasters, '
          'unscented sunscreen, folding umbrella for shade, electrolyte '
          'sachets, and a small backpack for the Haram.'),
      GuideSection('Leave behind',
          'Expensive jewellery, scented products, and heavy luggage — '
          'laundry is cheap in both cities and Zamzam takes up your '
          'baggage allowance on the way home.'),
    ],
  ),
  Guide(
    slug: 'umrah-with-family',
    imageUrl: BrandImages.haramAerial,
    title: 'Umrah with Family & Children',
    tagline: 'A calm pilgrimage with little ones in tow',
    category: 'umrah',
    sections: [
      GuideSection('Timing your Tawaf',
          'Take children for Tawaf after Isha crowds thin or between Fajr '
          'and sunrise. Strollers are allowed on the upper floors and '
          'dedicated paths; the mataf itself gets intense at peak times.'),
      GuideSection('Hotels that help',
          'Choose rooms within 500m of the Haram for midday naps — the '
          'difference between a stressful trip and a serene one. Our '
          'Executive and VIP packages are chosen with families in mind.'),
      GuideSection('Keeping children engaged',
          'Tell the stories behind each ritual before you go — Hajar and '
          'Zamzam, Ibrahim (AS) and the Kaaba. Children who know the story '
          'walk the Sa\'i differently.'),
    ],
  ),
  Guide(
    slug: 'best-time-for-umrah',
    imageUrl: BrandImages.tawafNight,
    title: 'Best Time for Umrah: Season by Season',
    tagline: 'Crowds, weather and prices through the year',
    category: 'umrah',
    sections: [
      GuideSection('Ramadan',
          'The reward of Hajj (hadith) and an atmosphere beyond words — '
          'but the highest prices and largest crowds of the year. Book '
          'months ahead; the last ten nights are the peak of the peak.'),
      GuideSection('Winter (November–February)',
          'The sweet spot: gentle weather (18–30°C), moderate crowds, '
          'and fair prices outside school holidays.'),
      GuideSection('Summer (May–September)',
          'Daytime heat above 40°C — but the lowest prices and thinnest '
          'crowds. Plan ibadah for nights and rest at midday.'),
      GuideSection('Between Hajj and Muharram',
          'Umrah visas pause around Hajj season; the weeks after reopening '
          'are quiet and pleasant.'),
    ],
  ),
  Guide(
    slug: 'first-international-trip',
    imageUrl: BrandImages.airportTerminal,
    title: 'Your First International Trip from Pakistan',
    tagline: 'Airport to arrival, without the anxiety',
    category: 'travel',
    sections: [
      GuideSection('Before the airport',
          'Check passport validity (6+ months), print visas and bookings, '
          'inform your bank about foreign transactions, and arrive 3 hours '
          'before international departures.'),
      GuideSection('Immigration & connections',
          'Keep return tickets and hotel bookings accessible — officers '
          'may ask. For connections, follow "Flight Connections" signs; '
          'your bags usually check through to the final destination.'),
      GuideSection('Money matters',
          'Carry a mix: some cash exchanged in Pakistan, a card enabled '
          'for international use, and small US dollars as backup. Avoid '
          'airport exchange rates for large amounts.'),
      GuideSection('Stay reachable',
          'Buy an eSIM or local SIM on arrival, share your live location '
          'with family, and keep our 24/7 travel assistant number saved.'),
    ],
  ),
  Guide(
    slug: 'halal-travel-tips',
    imageUrl: BrandImages.quranReading,
    title: 'Halal Travel: Eating & Praying Abroad',
    tagline: 'Keep your deen comfortable anywhere',
    category: 'travel',
    sections: [
      GuideSection('Finding halal food',
          'Muslim-owned districts exist in most world cities — Kampong '
          'Glam in Singapore, Edgware Road in London, Belleville in Paris. '
          'Apps and local mosque noticeboards fill the gaps; seafood and '
          'vegetarian menus are reliable fallbacks.'),
      GuideSection('Prayer on the road',
          'Download an offline qiblah/prayer app before departure. '
          'Airports increasingly have multi-faith rooms; malls in Muslim '
          'countries always have musallas. A pocket prayer mat earns its '
          'space.'),
      GuideSection('Ask us first',
          'Every MavensFly tour is planned halal-first: hotel breakfast '
          'checks, restaurant lists per city, and mosque locations in '
          'your itinerary documents.'),
    ],
  ),
  Guide(
    slug: 'travel-insurance-why',
    imageUrl: BrandImages.passportStamps,
    title: 'Travel Insurance: What It Covers & Why It Matters',
    tagline: 'The cheapest part of your trip is the safety net',
    category: 'travel',
    sections: [
      GuideSection('What a policy covers',
          'Emergency medical treatment abroad (the big one — a hospital '
          'night in Europe can cost more than your whole trip), trip '
          'cancellation, lost baggage, and flight delays.'),
      GuideSection('When it\'s mandatory',
          'Schengen visas require €30,000 medical coverage — no policy, '
          'no visa. The UK and others weigh it favorably in your file.'),
      GuideSection('How we handle it',
          'Every visa file we prepare includes correctly-specced insurance, '
          'and our tour packages bundle it — one less thing to research.'),
    ],
  ),
  // ── Second wave: the questions the desk answers by hand every week ──
  //
  // Written to be checkable. Where a rule is set by Saudi authorities or
  // an airline and can change, the guide says so and points at the
  // official source rather than freezing today's answer into copy that
  // quietly goes wrong.
  Guide(
    slug: 'nusuk-app-guide',
    imageUrl: BrandImages.phoneMap,
    title: 'The Nusuk App: What It Is and How to Use It',
    tagline: 'The official platform for permits, Rawdah and Haram entry',
    category: 'umrah',
    sections: [
      GuideSection('Why you need it',
          'Nusuk is the Saudi government platform that now sits between '
          'pilgrims and several things that used to be walk-up: the '
          'Rawdah permit in Madinah, some Haram entry slots in peak '
          'season, and a growing list of Ziyarat bookings. Install it '
          'before you fly and register while you still have reliable '
          'internet and time to fix a rejected document.'),
      GuideSection('Registering',
          'You register with your passport and the same details on your '
          'visa, then verify by email or SMS. The most common failure is '
          'a mismatch between the name on the passport and the name '
          'typed into the app — enter it exactly as printed, including '
          'middle names, and do not abbreviate.'),
      GuideSection('Booking a permit',
          'Permits open on a rolling window rather than all at once, and '
          'the popular Rawdah slots go within minutes of release. Check '
          'the app daily in the week before you travel and again on '
          'arrival. Slots are tied to your identity and are not '
          'transferable.'),
      GuideSection('If it will not work',
          'App problems are common enough that you should not treat Nusuk '
          'as your only plan. Our travelers can message us and we will '
          'walk through it, but note that no agent — including us — can '
          'issue a Rawdah permit outside the official system. Anyone who '
          'offers to sell you one is selling something they do not have.'),
    ],
  ),
  Guide(
    slug: 'rawdah-permit',
    imageUrl: BrandImages.nabawiDome,
    title: 'How to Get a Rawdah Permit in Madinah',
    tagline: 'The garden of Paradise, and the booking that gets you in',
    category: 'umrah',
    sections: [
      GuideSection('What the Rawdah is',
          'The Rawdah is the area between the Prophet\'s ﷺ pulpit and his '
          'blessed chamber in Masjid an-Nabawi, described in hadith as a '
          'garden from the gardens of Paradise. Praying there is one of '
          'the things pilgrims most want from a Madinah stay.'),
      GuideSection('Why a permit exists',
          'The space is small and the demand is enormous. Timed permits '
          'replaced the crush that used to form, and they are what makes '
          'it possible for women and elderly pilgrims to reach it at all. '
          'Entry without a valid permit is refused at the gate.'),
      GuideSection('Booking it',
          'Permits are issued through the Nusuk app, free of charge, on a '
          'rolling release. Book as early as your window opens and be '
          'ready to accept an awkward hour — 2am slots are common and are '
          'often the calmest. Bring your phone charged: the QR code is '
          'checked on entry.'),
      GuideSection('Practical notes',
          'Arrive at the gate stated on the permit, not the nearest one. '
          'Men and women enter through separate gates and at separate '
          'times. Keep the visit brief once inside — the reward is in the '
          'prayer, and every extra minute is a minute another pilgrim '
          'waits outside.'),
    ],
  ),
  Guide(
    slug: 'umrah-visa-requirements-pakistan',
    imageUrl: BrandImages.passportStamps,
    title: 'Umrah Visa Requirements for Pakistanis',
    tagline: 'What is actually needed, and what is not',
    category: 'umrah',
    sections: [
      GuideSection('The documents',
          'A machine-readable passport valid at least six months beyond '
          'travel, a recent white-background photograph, proof of the '
          'meningococcal ACWY vaccination and a polio vaccination certificate '
          '(required for travellers from Pakistan), and confirmed hotel and return '
          'flight bookings. Women no longer require a mahram under '
          'current Saudi rules, though some airlines and agents still ask '
          '— we confirm the position for your dates rather than quoting '
          'a rule that may have moved.'),
      GuideSection('There is no interview',
          'The Umrah visa is issued electronically. There is no consulate '
          'appointment to attend and no reason to travel to Islamabad or '
          'Karachi for it. If someone tells you an interview is required '
          'and offers to arrange it, treat that as a warning sign.'),
      GuideSection('How long it takes',
          'Straightforward files are usually issued within a few working '
          'days. Delays come from document mismatches — a name spelled '
          'differently on the passport and the vaccination card is the '
          'classic one — so send clear scans and let us check them before '
          'filing.'),
      GuideSection('What it does and does not allow',
          'An Umrah visa permits travel to Makkah and Madinah and, in '
          'practice, movement around the Kingdom. It is not a work '
          'permit and it is not a residence permit. Overstaying carries '
          'fines and a re-entry ban, so treat the return date as fixed '
          'unless you have formally extended.'),
    ],
  ),
  Guide(
    slug: 'umrah-health-and-vaccinations',
    title: 'Health and Vaccinations for Umrah',
    tagline: 'The two required jabs, and the things that actually go wrong',
    category: 'umrah',
    sections: [
      GuideSection('The required vaccinations',
          'Saudi Arabia requires proof of meningococcal ACWY vaccination '
          'for pilgrims, given at least ten days before arrival — a '
          'conjugate vaccine is valid for 5 years, a polysaccharide '
          'vaccine for 3 years, and the certificate must state the '
          'vaccine name and date. Travellers from Pakistan must also show '
          'a polio vaccination certificate: at least one dose of bOPV or '
          'IPV, ideally within the previous 12 months and at least four '
          'weeks before arrival. Get both jabs early: leaving them to '
          'the last week is the single most common reason a file is not '
          'ready in time. Keep both certificates with your passport.'),
      GuideSection('Heat is the real risk',
          'Makkah regularly exceeds 40°C from late spring to early autumn, '
          'and the marble around the Haram radiates it back. Most medical '
          'incidents during Umrah are heat exhaustion and dehydration, '
          'not exotic illness. Drink far more than you think you need, '
          'use an umbrella in open areas, and do Tawaf at night in summer.'),
      GuideSection('Bring your own medicines',
          'Carry regular medication in original packaging with the '
          'prescription, in hand luggage, in quantities that cover the '
          'whole trip plus a few days. Pharmacies are excellent in both '
          'cities, but matching a Pakistani brand name to a Saudi one '
          'while unwell and jet-lagged is not a task you want.'),
      GuideSection('Feet, chest and crowds',
          'Expect to walk far more than usual — blisters are the most '
          'common complaint we hear. Break in your shoes beforehand. '
          'Respiratory infections spread easily in dense crowds; a mask '
          'in the Haram during peak season is sensible, not excessive, '
          'particularly for elderly travelers.'),
    ],
  ),
  Guide(
    slug: 'haramain-train-makkah-madinah',
    title: 'The Haramain Train Between Makkah and Madinah',
    tagline: 'Two hours instead of five, if you book it right',
    category: 'umrah',
    sections: [
      GuideSection('What it is',
          'The Haramain High Speed Railway links Makkah and Madinah via '
          'Jeddah and King Abdulaziz International Airport, covering the '
          'route in roughly two hours against four to five by road. For '
          'most pilgrims it is the more comfortable way to move between '
          'the two cities.'),
      GuideSection('Booking',
          'Tickets are sold through the official Haramain site and app '
          'and open weeks ahead. Popular departures around Ramadan and '
          'school holidays sell out, so book as soon as your dates are '
          'fixed rather than on arrival.'),
      GuideSection('Getting to the stations',
          'The stations are not adjacent to the Harams — you need a taxi '
          'or transfer at both ends, and that leg is easy to underestimate '
          'in Makkah traffic. Allow a clear hour on top of the journey '
          'time, and more on a Friday.'),
      GuideSection('Train or road?',
          'The train wins on comfort and predictability. Road transfer '
          'wins when you are travelling with a lot of luggage, a large '
          'family group, or someone with limited mobility, because it is '
          'door to door. Our packages default to whichever suits the '
          'group, and we will change it on request.'),
    ],
  ),
  Guide(
    slug: 'makkah-hotel-distance-explained',
    imageUrl: BrandImages.haramAerial,
    title: 'What "500m from the Haram" Actually Means',
    tagline: 'How to read hotel distances before you book',
    category: 'umrah',
    sections: [
      GuideSection('Distance is measured in a straight line',
          'Hotel listings quote the shortest distance to the Haram '
          'boundary, not the walk you will actually do. The real walk is '
          'usually longer, because you follow roads, cross at pedestrian '
          'bridges, and enter through a specific gate. Treat the quoted '
          'figure as the floor.'),
      GuideSection('The gate matters more than the metres',
          'A hotel 300m from the nearest boundary point but on the far '
          'side of a ring road can be a longer walk than one at 600m with '
          'a direct approach. Ask which gate the hotel is nearest — King '
          'Abdulaziz, King Fahd, Ajyad — and check that against where you '
          'want to pray.'),
      GuideSection('Peak season changes everything',
          'In Ramadan the streets around the Haram close to traffic and '
          'fill with pilgrims hours before prayer. A ten-minute walk in '
          'Muharram can be forty minutes at Iftar. If you are travelling '
          'in peak season with elderly parents, distance is worth paying '
          'for in a way it simply is not the rest of the year.'),
      GuideSection('What we quote',
          'Every hotel on our packages carries its distance and, on '
          'request, the gate it is closest to. If a distance sounds too '
          'good for the price, ask — it is usually measured to a boundary '
          'you would not actually use.'),
    ],
  ),
  Guide(
    slug: 'best-time-for-tawaf',
    imageUrl: BrandImages.tawafNight,
    title: 'When to Perform Tawaf: Reading the Crowds',
    tagline: 'The same ritual is a different experience at 3am',
    category: 'umrah',
    sections: [
      GuideSection('The quiet windows',
          'The calmest hours in the mataf are generally after Isha has '
          'cleared and before Fajr — roughly 1am to 4am — and again in '
          'the mid-morning lull after the post-Fajr crowd disperses. The '
          'busiest are the hour around each prayer and all of Friday.'),
      GuideSection('Ground floor or upper?',
          'The ground-floor mataf is closest to the Kaaba and by far the '
          'most crowded. The first floor and the roof are calmer, at the '
          'cost of a much longer circuit — a roof-level tawaf can be '
          'three or four times the walking distance. For elderly pilgrims '
          'that trade is often still worth it.'),
      GuideSection('Travelling with family',
          'Agree a meeting point before you start, not after you are '
          'separated — the mataf is not a place where you can stand still '
          'and look around. The Zamzam coolers on a specific side, or a '
          'numbered gate, work better than "near the Kaaba".'),
      GuideSection('Do not rush the Sa\'i',
          'Many pilgrims finish Tawaf exhausted and push straight into '
          'Sa\'i. The Sa\'i corridor is air-conditioned and far less '
          'crowded than the mataf, so there is little to gain from '
          'hurrying and a lot to lose. Rest, drink Zamzam, then walk.'),
    ],
  ),
  Guide(
    slug: 'carrying-zamzam-home',
    title: 'Bringing Zamzam Water Home',
    tagline: 'What the airlines allow, and how not to lose it',
    category: 'umrah',
    sections: [
      GuideSection('The standard allowance',
          'Pilgrims departing Saudi airports are generally permitted one '
          'sealed five-litre container of Zamzam as checked baggage, '
          'outside the normal weight allowance. It is issued sealed at '
          'the airport — this is the version airlines accept.'),
      GuideSection('It cannot go in hand luggage',
          'Zamzam is a liquid like any other at security. A bottle in '
          'your cabin bag will be taken from you at the checkpoint, '
          'however it was obtained. Every container travels in the hold.'),
      GuideSection('Confirm with your airline',
          'The allowance is a courtesy that airlines set individually and '
          'occasionally change, and it can differ on codeshare or '
          'connecting itineraries. Check with the operating carrier for '
          'your specific flight before you buy extra — we will confirm it '
          'for travelers on our packages.'),
      GuideSection('Do not buy it in the city',
          'Containers bought from shops in Makkah are not the sealed '
          'airport-issue ones and are routinely refused at check-in. '
          'Collect yours at the airport, keep the seal intact, and do not '
          'repack it into bottles.'),
    ],
  ),
  Guide(
    slug: 'umrah-for-women',
    imageUrl: BrandImages.nabawiDome,
    title: 'Umrah for Women: Rules and Practicalities',
    tagline: 'What changed, what did not, and what to plan for',
    category: 'umrah',
    sections: [
      GuideSection('The mahram question',
          'Saudi rules were changed to allow women to perform Umrah '
          'without a mahram. In practice some airlines, agents and border '
          'officials have been slower to catch up than others, so we '
          'confirm the current position for your specific dates and '
          'routing rather than quoting a rule and hoping. Ask us before '
          'you book flights.'),
      GuideSection('Ihram for women',
          'There are no special garments. Women wear ordinary modest '
          'clothing, keep the face and hands uncovered in Ihram, and are '
          'not required to raise the voice in talbiyah. Comfortable, '
          'loose, breathable clothes matter more than anything else, '
          'given the walking and the heat.'),
      GuideSection('Menstruation',
          'A woman who begins menstruating cannot perform Tawaf until she '
          'is pure, though she remains in Ihram and can do everything '
          'else. This is worth planning around: if your cycle is '
          'predictable, tell us when booking and we will try to place '
          'your Makkah nights accordingly. Many scholars permit the use '
          'of medication to delay it — that is a decision to take with '
          'your own doctor and your own scholar, not a travel agent.'),
      GuideSection('Practical comfort',
          'The Sa\'i corridor and the upper floors of the Haram are far '
          'less crowded and much easier with children. Women\'s prayer '
          'areas in Masjid an-Nabawi have their own timed access to the '
          'Rawdah through Nusuk. Pack more than you think for a hotel '
          'without laundry.'),
    ],
  ),
  Guide(
    slug: 'umrah-budget-breakdown',
    imageUrl: BrandImages.banknotes,
    title: 'Where Your Umrah Money Actually Goes',
    tagline: 'Reading a quote line by line',
    category: 'umrah',
    sections: [
      GuideSection('The four real costs',
          'Almost every Umrah quote is airfare, hotels, visa and ground '
          'transport, in roughly that order of size. Airfare and Makkah '
          'hotel nights are the two that move most, and they are the two '
          'that explain nearly every price difference you will see '
          'between packages.'),
      GuideSection('Why hotel distance dominates',
          'A room 200m from the Haram can cost several times one at '
          '900m, for the same standard of room. This is the single '
          'biggest lever on your total, and the one most worth thinking '
          'about honestly: a longer walk in mild weather is very '
          'different from a longer walk in Ramadan with your parents.'),
      GuideSection('What "from" means',
          'A "from" price is the lowest occupancy, lowest season and '
          'lowest hotel tier in the package. That is normal in the trade, '
          'but it means the headline is a starting point, not your '
          'number. Ask for an itemised quote for your actual dates and '
          'room split before you compare two operators.'),
      GuideSection('The costs quotes leave out',
          'Food beyond any included breakfast, Ziyarat outside the '
          'listed ones, gifts, laundry, and personal spending in a '
          'currency stronger than yours. Budget separately for those '
          'rather than discovering them in week two.'),
    ],
  ),
  Guide(
    slug: 'money-and-payments-in-saudi',
    imageUrl: BrandImages.banknotes,
    title: 'Money, Cards and Payments in Saudi Arabia',
    tagline: 'How to carry it, where to change it, what actually works',
    category: 'travel',
    sections: [
      GuideSection('The currency',
          'The Saudi riyal is pegged to the US dollar, so the SAR rate '
          'moves only as much as the dollar does against the rupee. That '
          'means there is rarely anything to gain from timing your '
          'exchange, and no reason to carry more cash than you need.'),
      GuideSection('Cards work almost everywhere',
          'Card acceptance in Makkah, Madinah and Jeddah is excellent, '
          'including in small shops. Tell your Pakistani bank you are '
          'travelling so the first transaction is not blocked, and check '
          'the foreign-transaction fee before you rely on one card for '
          'everything.'),
      GuideSection('Where to change cash',
          'Exchange houses in the cities give better rates than airport '
          'counters, which is true almost everywhere in the world. Change '
          'a small amount on arrival for transport and the rest later. '
          'Declare currency above Pakistan\'s legal export limit when '
          'departing.'),
      GuideSection('Small notes matter',
          'Keep small denominations for taxis, porters and charity. '
          'Breaking a large note for a short ride is a needless friction '
          'when you are tired, and the Haram area is one of the few '
          'places where you will genuinely want cash on you.'),
    ],
  ),
  Guide(
    slug: 'staying-connected-in-saudi',
    imageUrl: BrandImages.phoneMap,
    title: 'Phones, SIMs and Internet in Saudi Arabia',
    tagline: 'Staying reachable without a shock on your bill',
    category: 'travel',
    sections: [
      GuideSection('Get a local SIM or eSIM',
          'Saudi operators sell tourist SIMs at the airports with '
          'generous data, and eSIMs let you keep your Pakistani number '
          'active alongside. Either beats roaming, which on most '
          'Pakistani plans is expensive enough to matter over a two-week '
          'trip.'),
      GuideSection('You need your passport',
          'SIM registration is tied to your passport, so buy it yourself '
          'rather than through an intermediary. Registration is quick at '
          'the airport counters and slower in city shops.'),
      GuideSection('Hotel wifi is not enough',
          'You will want data outside the hotel far more than inside it: '
          'Nusuk permits, prayer times, maps around the Haram, and '
          'messaging your group when you are separated. Hotel wifi covers '
          'none of that at the moment you need it.'),
      GuideSection('Keep WhatsApp working',
          'WhatsApp is how our travelers reach us while they are away, '
          'and how you will reach family at home. Make sure it is '
          'installed, verified and backed up before you leave — '
          're-verifying a number abroad on a new SIM is a bad time to '
          'discover you cannot receive the SMS.'),
    ],
  ),
  Guide(
    slug: 'forty-prayers-in-madinah',
    imageUrl: BrandImages.nabawiDome,
    title: 'The Forty Prayers in Madinah',
    tagline: 'What Arbaeen involves, and how to plan a stay around it',
    category: 'umrah',
    sections: [
      GuideSection('What it refers to',
          'Many pilgrims aim to pray forty consecutive congregational '
          'prayers in Masjid an-Nabawi, based on a narration promising '
          'freedom from hypocrisy and from the fire for one who does so. '
          'Scholars differ on the strength of that narration and on '
          'whether it is a recommendation or an established sunnah — it '
          'is worth asking someone you trust rather than treating it as '
          'obligatory.'),
      GuideSection('The arithmetic',
          'Forty consecutive prayers at five a day is eight full days, '
          'and in practice nine or ten once arrival and departure days '
          'are counted, since neither is complete. Any missed '
          'congregation restarts the count, which is what catches people '
          'out.'),
      GuideSection('Planning the stay',
          'If this is your intention, say so when you book. It changes '
          'the shape of the trip completely: most standard packages weight '
          'nights toward Makkah, and an Arbaeen stay needs them in '
          'Madinah. It also argues strongly for a hotel close enough to '
          'reach Fajr without a taxi.'),
      GuideSection('Do not make it a burden',
          'Pilgrims who miss one prayer on day six and give up entirely '
          'have lost more than they gained. The prayers in Masjid '
          'an-Nabawi are multiplied whether or not they are consecutive. '
          'Aim for it, and let it go gracefully if the count breaks.'),
    ],
  ),
  Guide(
    slug: 'umrah-in-ramadan',
    imageUrl: BrandImages.tawafNight,
    title: 'Umrah in Ramadan: What Is Different',
    tagline: 'The greatest reward, and the hardest logistics',
    category: 'umrah',
    sections: [
      GuideSection('Why everyone wants it',
          'Umrah in Ramadan is described in hadith as equivalent in '
          'reward to Hajj. That single narration is why prices double, '
          'hotels near the Haram sell out months ahead, and the last ten '
          'nights are the hardest travel window in the Islamic calendar.'),
      GuideSection('Book far earlier than you think',
          'Serious Ramadan planning starts six to nine months out, not '
          'six to nine weeks. Late bookings do exist, but they mean a '
          'hotel much further out, a worse flight, or both. If Ramadan is '
          'your intention, tell us the year before.'),
      GuideSection('The days invert',
          'Life shifts to the night. Tawaf after Taraweeh is dense until '
          'Suhoor, shops open late and close near Fajr, and sleeping in '
          'the afternoon stops being a luxury and becomes how you cope. '
          'Plan Ziyarat for the morning and expect to do less each day '
          'than you would outside Ramadan.'),
      GuideSection('Iftar in the Haram',
          'Being served dates and Zamzam on the marble at Maghrib is what '
          'most pilgrims remember longest. Arrive well before Asr for a '
          'place, take only what you need, and help clear the mats — the '
          'volunteers doing it have been there since dawn.'),
    ],
  ),
  Guide(
    slug: 'luggage-and-baggage-allowance',
    imageUrl: BrandImages.packedSuitcase,
    title: 'Luggage and Baggage Allowance for Umrah',
    tagline: 'Pack for the return, not the departure',
    category: 'travel',
    sections: [
      GuideSection('Check your actual allowance',
          'Allowances differ sharply between carriers and fare classes on '
          'the Pakistan–Saudi sectors, and the cheapest fare is often the '
          'one with the tightest baggage. Check the number on your own '
          'ticket rather than assuming the standard, and weigh at home.'),
      GuideSection('Leave room for the way back',
          'Almost everyone returns heavier — dates, prayer mats, gifts, '
          'Zamzam. Pack out at well under your limit, or budget for '
          'excess baggage, which is far more expensive bought at the '
          'airport than prepaid online.'),
      GuideSection('What belongs in hand luggage',
          'Passport, visa, vaccination certificate, medication, phone '
          'charger, and one change of clothes. If your checked bag is '
          'delayed you want to be able to pray, take your medicine and '
          'sleep without it.'),
      GuideSection('Ihram and the airport',
          'Many pilgrims from Pakistan change into Ihram at the departure '
          'airport rather than on board, where the space is poor. Keep '
          'the garments accessible at the top of your cabin bag, and '
          'remember unscented toiletries — a scented soap is the mistake '
          'we hear about most.'),
    ],
  ),
  Guide(
    slug: 'common-umrah-mistakes',
    imageUrl: BrandImages.ihramPilgrims,
    title: 'Common Umrah Mistakes and How to Avoid Them',
    tagline: 'The errors we see travelers make every season',
    category: 'umrah',
    sections: [
      GuideSection('Crossing the Miqat without Ihram',
          'The most consequential mistake, and an easy one on a flight '
          'that crosses the boundary while you are asleep. Know roughly '
          'when your route crosses Yalamlam or Qarn al-Manazil, and '
          'assume Ihram at the airport if you are unsure. Crossing '
          'without intention obliges a damm.'),
      GuideSection('Booking the vaccination too late',
          'The meningococcal ACWY vaccination must be given at least ten '
          'days before arrival, and the polio dose at least four weeks '
          'before arrival. Every season we have travelers who leave them '
          'to the final week and have to move their dates. Do them first, '
          'not last.'),
      GuideSection('Believing a permit can be bought',
          'Rawdah permits are free and issued only through Nusuk. Nobody '
          'can sell you one, prioritise you, or arrange it outside the '
          'system, and anybody claiming otherwise is taking your money '
          'for nothing. The same is true of "guaranteed" Haram entry in '
          'peak season.'),
      GuideSection('Underestimating the walking',
          'Pilgrims routinely walk 15,000 to 25,000 steps a day, much of '
          'it on marble in heat. New shoes, no rest days and an '
          'over-packed Ziyarat schedule are how a trip turns into an '
          'endurance event. Build in slack, especially with elderly '
          'travelers.'),
    ],
  ),
];

Guide? guideBySlug(String slug) {
  for (final g in guides) {
    if (g.slug == slug) return g;
  }
  return null;
}
