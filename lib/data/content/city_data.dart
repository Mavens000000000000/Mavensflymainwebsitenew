/// Per-city facts behind the `/umrah-packages/<city>` and
/// `/travel-agency-in-<city>` landing pages.
///
/// These pages used to render the generic packages screen, which meant a
/// dozen URLs served byte-identical content under different titles. That
/// is the textbook definition of thin duplicate content: Google either
/// picks one and drops the rest, or discounts all of them. A city page
/// earns its URL only if it says something true that the others do not.
///
/// So every entry carries the airport that actually serves the city, the
/// carriers that operate the route, and the practical detail a traveler
/// from there would otherwise have to phone and ask.
///
/// Deliberately NOT here: prices, schedules and seat availability. Those
/// change weekly, and a landing page that states them goes stale into a
/// promise the office has to honor. Every page routes those questions to
/// a live quote instead.
library;

class CityInfo {
  const CityInfo({
    required this.slug,
    required this.name,
    required this.province,
    required this.airportName,
    required this.airportCode,
    required this.departsLocally,
    required this.airlines,
    required this.catchment,
    required this.note,
    required this.faqs,
    this.nearestHubCode,
    this.nearestHubName,
  });

  final String slug;
  final String name;
  final String province;

  /// The airport that serves this city — its own, or the hub it feeds.
  final String airportName;
  final String airportCode;

  /// Whether pilgrims from this city normally board here, or transfer to
  /// a larger airport first. Drives the whole tone of the page: "your
  /// flight leaves from here" versus "here is how you get to the one
  /// that does".
  final bool departsLocally;

  /// Carriers that operate scheduled services on the Saudi sectors from
  /// (or via) this airport. Named without frequencies or fares, because
  /// those move constantly and a stale timetable on a landing page is
  /// worse than none.
  final List<String> airlines;

  /// Districts and towns whose travelers normally book through this
  /// city — what makes a Gujranwala search worth a Gujranwala page.
  final List<String> catchment;

  /// The one thing a traveler from this city most often needs to know.
  final String note;

  final List<({String q, String a})> faqs;

  /// Set only when departsLocally is false.
  final String? nearestHubCode;
  final String? nearestHubName;
}

const cities = <CityInfo>[
  CityInfo(
    slug: 'lahore',
    name: 'Lahore',
    province: 'Punjab',
    airportName: 'Allama Iqbal International Airport',
    airportCode: 'LHE',
    departsLocally: true,
    airlines: ['Saudia', 'PIA', 'Airblue', 'flynas', 'flydubai'],
    catchment: ['Kasur', 'Sheikhupura', 'Nankana Sahib', 'Okara'],
    note:
        'Our office is in Lahore, so this is the one city where you can '
        'sit down with us, hand over passports in person and collect '
        'documents the same day rather than couriering them.',
    faqs: [
      (
        q: 'Can I visit your office in Lahore?',
        a: 'Yes — we are at 3rd Floor, City Star Centre, 51-B Main Maulana '
            'Shaukat Ali Road, Township Block 1, Sector B1, Lahore 54770. '
            'Message us on WhatsApp first so the person handling your file '
            'is there when you arrive.'
      ),
      (
        q: 'Are there direct flights from Lahore to Jeddah?',
        a: 'Yes. Lahore is one of Pakistan\'s busiest Saudi sectors, with '
            'direct services to both Jeddah and Madinah. Which carrier and '
            'which day depends on the season — ask us for live options for '
            'your dates.'
      ),
      (
        q: 'Do I have to travel to Islamabad for my Umrah visa?',
        a: 'No. The Umrah visa is issued electronically against your '
            'passport and biometrics; there is no consulate interview to '
            'attend. We handle the filing.'
      ),
    ],
  ),
  CityInfo(
    slug: 'karachi',
    name: 'Karachi',
    province: 'Sindh',
    airportName: 'Jinnah International Airport',
    airportCode: 'KHI',
    departsLocally: true,
    airlines: ['Saudia', 'PIA', 'flynas', 'flydubai', 'Airblue'],
    catchment: ['Hyderabad', 'Thatta', 'Kotri', 'Gadap'],
    note:
        'Karachi has the widest choice of Saudi sectors in the country, '
        'which usually means more room to move your dates by a day or two '
        'and land a materially better fare.',
    faqs: [
      (
        q: 'Do you serve Karachi if your office is in Lahore?',
        a: 'Yes. Documents move by courier and everything else happens on '
            'WhatsApp and email. A large share of our travelers have never '
            'been to our office.'
      ),
      (
        q: 'Which airport do Hyderabad travelers use?',
        a: 'Karachi. It is roughly a three-hour road journey, and the '
            'transfer is easy to build into your departure day — tell us '
            'and we will time the flight so you are not travelling '
            'overnight before a long haul.'
      ),
      (
        q: 'Are there direct Karachi–Madinah flights?',
        a: 'Direct Madinah services do operate from Karachi, though they '
            'are seasonal and far more frequent around Ramadan. If you '
            'want to arrive in Madinah first, say so and we will price '
            'both routings.'
      ),
    ],
  ),
  CityInfo(
    slug: 'islamabad',
    name: 'Islamabad',
    province: 'Islamabad Capital Territory',
    airportName: 'Islamabad International Airport',
    airportCode: 'ISB',
    departsLocally: true,
    airlines: ['Saudia', 'PIA', 'flynas', 'Airblue', 'flydubai'],
    catchment: ['Rawalpindi', 'Taxila', 'Wah Cantt', 'Murree', 'Attock'],
    note:
        'Islamabad International also serves Rawalpindi and most of the '
        'Potohar region, so "flights from Rawalpindi" and "flights from '
        'Islamabad" are the same departures.',
    faqs: [
      (
        q: 'Is Rawalpindi served by the same airport?',
        a: 'Yes — Islamabad International (ISB) is the airport for both '
            'cities. There is no separate Rawalpindi airport for '
            'commercial international flights.'
      ),
      (
        q: 'Can travelers from Azad Kashmir book through you?',
        a: 'Yes, and Islamabad is normally the right departure point for '
            'Mirpur, Kotli and Muzaffarabad. Build in extra road time on '
            'the morning of departure.'
      ),
      (
        q: 'Do you arrange group departures from Islamabad?',
        a: 'Yes. Group fares need lead time to hold seats together — the '
            'earlier you tell us the headcount, the better the block we '
            'can secure.'
      ),
    ],
  ),
  CityInfo(
    slug: 'faisalabad',
    name: 'Faisalabad',
    province: 'Punjab',
    airportName: 'Faisalabad International Airport',
    airportCode: 'LYP',
    departsLocally: true,
    airlines: ['Saudia', 'PIA', 'flynas'],
    catchment: ['Jhang', 'Toba Tek Singh', 'Chiniot', 'Sammundri'],
    note:
        'Faisalabad has its own Saudi sectors, but they are thinner than '
        'Lahore\'s. It is worth pricing both: the Lahore fare plus a '
        'transfer sometimes beats the local departure, and sometimes it '
        'is the other way round.',
    faqs: [
      (
        q: 'Should I fly from Faisalabad or Lahore?',
        a: 'Whichever costs less in total once the road transfer is '
            'counted. We quote both by default rather than assuming the '
            'nearest airport is the cheaper one.'
      ),
      (
        q: 'How far is Lahore airport from Faisalabad?',
        a: 'Around two and a half hours by motorway. If we route you via '
            'Lahore we will factor that into your departure timing.'
      ),
      (
        q: 'Can documents be collected from Faisalabad?',
        a: 'Passports move by courier both ways and are tracked. You never '
            'need to travel to hand over a document.'
      ),
    ],
  ),
  CityInfo(
    slug: 'multan',
    name: 'Multan',
    province: 'Punjab',
    airportName: 'Multan International Airport',
    airportCode: 'MUX',
    departsLocally: true,
    airlines: ['Saudia', 'PIA', 'flynas'],
    catchment: ['Khanewal', 'Vehari', 'Lodhran', 'Muzaffargarh', 'Sahiwal'],
    note:
        'Multan is southern Punjab\'s Umrah gateway and runs direct Saudi '
        'services, which spares most of the region a long road trip north.',
    faqs: [
      (
        q: 'Are there direct Umrah flights from Multan?',
        a: 'Yes, direct Saudi sectors operate from Multan, with the widest '
            'choice around Ramadan. Frequencies vary by season, so we '
            'price your specific dates rather than quoting a timetable.'
      ),
      (
        q: 'Do you serve Bahawalpur and Dera Ghazi Khan?',
        a: 'Yes. Multan is usually the practical departure airport for '
            'both, and we build the road transfer into the plan.'
      ),
      (
        q: 'Can a family group depart together from Multan?',
        a: 'Yes — tell us the headcount early. Seats together on a '
            'smaller sector need to be blocked further ahead than they do '
            'from Lahore or Karachi.'
      ),
    ],
  ),
  CityInfo(
    slug: 'peshawar',
    name: 'Peshawar',
    province: 'Khyber Pakhtunkhwa',
    airportName: 'Bacha Khan International Airport',
    airportCode: 'PEW',
    departsLocally: true,
    airlines: ['Saudia', 'PIA', 'flynas'],
    catchment: ['Charsadda', 'Mardan', 'Nowshera', 'Swabi'],
    note:
        'Peshawar runs direct Saudi services, and we handle paperwork in '
        'Urdu or Pashto on request — worth saying up front if an elderly '
        'traveler will be the one on the call.',
    faqs: [
      (
        q: 'Can you help in Pashto?',
        a: 'Yes. Tell us when you first message and we will put someone '
            'who speaks it on your file, which matters most when an '
            'elderly parent is travelling.'
      ),
      (
        q: 'Are there direct flights from Peshawar to Jeddah?',
        a: 'Yes, direct Saudi sectors operate from Peshawar. Availability '
            'tightens sharply in Ramadan, so book early for that window.'
      ),
      (
        q: 'Do you arrange transport to the airport?',
        a: 'Airport transfers in Saudi Arabia are included in our '
            'packages. Domestic transfers to Peshawar airport can be '
            'added — just ask when you book.'
      ),
    ],
  ),
  CityInfo(
    slug: 'sialkot',
    name: 'Sialkot',
    province: 'Punjab',
    airportName: 'Sialkot International Airport',
    airportCode: 'SKT',
    departsLocally: true,
    airlines: ['Saudia', 'PIA', 'Airblue'],
    catchment: ['Daska', 'Pasrur', 'Narowal', 'Gujrat'],
    note:
        'Sialkot International is privately owned and unusually quick to '
        'clear, which is a real advantage when you are travelling with '
        'children or elderly parents.',
    faqs: [
      (
        q: 'Are there Umrah flights from Sialkot?',
        a: 'Sialkot operates Saudi sectors, though with fewer weekly '
            'departures than Lahore. We quote both so you can weigh the '
            'quieter airport against the wider choice.'
      ),
      (
        q: 'Is Sialkot better than Lahore for Gujrat travelers?',
        a: 'Usually yes on road time. Whether it wins on total cost '
            'depends on the fare that week, which is why we price both.'
      ),
      (
        q: 'How early should I arrive at Sialkot airport?',
        a: 'Three hours for an international departure. Sialkot clears '
            'faster than the larger airports, but the airline cut-off is '
            'the same everywhere.'
      ),
    ],
  ),
  CityInfo(
    slug: 'quetta',
    name: 'Quetta',
    province: 'Balochistan',
    airportName: 'Quetta International Airport',
    airportCode: 'UET',
    departsLocally: true,
    airlines: ['PIA', 'Saudia'],
    catchment: ['Pishin', 'Mastung', 'Chaman', 'Ziarat'],
    note:
        'Quetta\'s Saudi services are limited and seasonal. For many '
        'Balochistan travelers the practical answer is a domestic hop to '
        'Karachi and a wide-body onward — we will price both honestly '
        'rather than pushing the local departure.',
    faqs: [
      (
        q: 'Are there direct Umrah flights from Quetta?',
        a: 'Direct Saudi services from Quetta exist but are limited and '
            'seasonal. Connecting through Karachi is often faster overall '
            'and usually cheaper.'
      ),
      (
        q: 'Do you serve travelers from Balochistan?',
        a: 'Yes. Documents move by courier and everything else is handled '
            'on WhatsApp, so distance from Lahore changes nothing about '
            'the service.'
      ),
      (
        q: 'Can you book the domestic leg too?',
        a: 'Yes — we will ticket Quetta–Karachi and the international '
            'sector together so a delay on the first leg is the airline\'s '
            'problem to solve, not yours.'
      ),
    ],
  ),
  CityInfo(
    slug: 'rawalpindi',
    name: 'Rawalpindi',
    province: 'Punjab',
    airportName: 'Islamabad International Airport',
    airportCode: 'ISB',
    departsLocally: false,
    nearestHubCode: 'ISB',
    nearestHubName: 'Islamabad International Airport',
    airlines: ['Saudia', 'PIA', 'flynas', 'Airblue'],
    catchment: ['Gujar Khan', 'Kahuta', 'Kallar Syedan', 'Murree'],
    note:
        'Rawalpindi has no separate international airport — every '
        'departure listed as "from Rawalpindi" leaves from Islamabad '
        'International, roughly 30 to 45 minutes away depending on '
        'traffic.',
    faqs: [
      (
        q: 'Is there an airport in Rawalpindi?',
        a: 'Not for commercial international flights. The old Chaklala '
            'airport no longer serves them; Islamabad International (ISB) '
            'handles all departures for both cities.'
      ),
      (
        q: 'How long does it take to reach the airport?',
        a: 'Thirty to forty-five minutes from most of Rawalpindi, longer '
            'in peak traffic. Allow three hours at the airport on top of '
            'that for an international flight.'
      ),
      (
        q: 'Are fares different from Islamabad?',
        a: 'No — it is the same airport, so the same fares apply.'
      ),
    ],
  ),
  CityInfo(
    slug: 'gujranwala',
    name: 'Gujranwala',
    province: 'Punjab',
    airportName: 'Sialkot International Airport',
    airportCode: 'SKT',
    departsLocally: false,
    nearestHubCode: 'SKT',
    nearestHubName: 'Sialkot International Airport',
    airlines: ['Saudia', 'PIA', 'Airblue'],
    catchment: ['Wazirabad', 'Kamoke', 'Nowshera Virkan', 'Hafizabad'],
    note:
        'Gujranwala sits between two usable airports: Sialkot is closer, '
        'Lahore has more departures. We quote both, because the shorter '
        'drive is not always the cheaper trip.',
    faqs: [
      (
        q: 'Which airport should I use from Gujranwala?',
        a: 'Sialkot is about an hour away, Lahore about two. Sialkot wins '
            'on convenience; Lahore often wins on fare and choice of '
            'dates. Ask us to price both for your dates.'
      ),
      (
        q: 'Do you serve Hafizabad and Wazirabad?',
        a: 'Yes — the whole Gujranwala division. Documents move by '
            'tracked courier.'
      ),
      (
        q: 'Can we depart as a family group?',
        a: 'Yes. On the smaller Sialkot sectors, seats together need '
            'blocking earlier than on Lahore departures.'
      ),
    ],
  ),
  CityInfo(
    slug: 'bahawalpur',
    name: 'Bahawalpur',
    province: 'Punjab',
    airportName: 'Multan International Airport',
    airportCode: 'MUX',
    departsLocally: false,
    nearestHubCode: 'MUX',
    nearestHubName: 'Multan International Airport',
    airlines: ['Saudia', 'PIA', 'flynas'],
    catchment: ['Ahmadpur East', 'Hasilpur', 'Yazman', 'Lodhran'],
    note:
        'Bahawalpur airport handles domestic traffic; Umrah travelers '
        'normally depart from Multan, roughly two hours by road.',
    faqs: [
      (
        q: 'Can I fly to Jeddah from Bahawalpur?',
        a: 'Not directly. Multan is the nearest airport with Saudi '
            'sectors, about two hours away, and is the departure point we '
            'plan around.'
      ),
      (
        q: 'Do you arrange the road transfer to Multan?',
        a: 'We can add it to your plan. Tell us the headcount and luggage '
            'and we will size the vehicle properly.'
      ),
      (
        q: 'Do you serve Rahim Yar Khan?',
        a: 'Yes. Depending on the fare, Multan or Karachi may be the '
            'better departure — we price both.'
      ),
    ],
  ),
  CityInfo(
    slug: 'sargodha',
    name: 'Sargodha',
    province: 'Punjab',
    airportName: 'Islamabad International Airport',
    airportCode: 'ISB',
    departsLocally: false,
    nearestHubCode: 'ISB',
    nearestHubName: 'Islamabad International Airport',
    airlines: ['Saudia', 'PIA', 'flynas', 'Airblue'],
    catchment: ['Bhalwal', 'Shahpur', 'Khushab', 'Mianwali'],
    note:
        'Sargodha has no commercial international airport. Islamabad and '
        'Lahore are both about three hours away, so the choice usually '
        'comes down to which fare is better that week.',
    faqs: [
      (
        q: 'Which airport is best from Sargodha?',
        a: 'Islamabad and Lahore are roughly equidistant. We quote both '
            'and let the fare decide rather than defaulting to one.'
      ),
      (
        q: 'Do you serve Khushab and Mianwali?',
        a: 'Yes. Everything is handled remotely — courier for documents, '
            'WhatsApp for the rest.'
      ),
      (
        q: 'Can you plan the departure around a long drive?',
        a: 'Yes, and you should ask us to. We avoid pairing a three-hour '
            'road trip with a pre-dawn check-in when a later departure '
            'exists.'
      ),
    ],
  ),
];

CityInfo? cityBySlug(String slug) {
  for (final c in cities) {
    if (c.slug == slug) return c;
  }
  return null;
}
