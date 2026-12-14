/// Airport codes and the city each one serves, as printed on a ticket
/// invoice: `Islamabad (ISB)`.
library;

const kAirportCities = <String, String>{
  // Pakistan
  'LHE': 'Lahore', 'ISB': 'Islamabad', 'KHI': 'Karachi', 'MUX': 'Multan',
  'SKT': 'Sialkot', 'PEW': 'Peshawar', 'LYP': 'Faisalabad', 'UET': 'Quetta',
  'RYK': 'Rahim Yar Khan', 'BHV': 'Bahawalpur', 'SKZ': 'Sukkur',
  'GWD': 'Gwadar', 'KDU': 'Skardu', 'GIL': 'Gilgit', 'DEA': 'Dera Ghazi Khan',
  'TUK': 'Turbat', 'HDD': 'Hyderabad',
  // Saudi Arabia
  'JED': 'Jeddah', 'MED': 'Madinah', 'RUH': 'Riyadh', 'DMM': 'Dammam',
  'TIF': 'Taif', 'YNB': 'Yanbu', 'AHB': 'Abha', 'ELQ': 'Qassim',
  'TUU': 'Tabuk', 'GIZ': 'Jazan', 'HAS': 'Hail', 'NUM': 'Neom',
  // Gulf
  'DXB': 'Dubai', 'DWC': 'Dubai World Central', 'SHJ': 'Sharjah',
  'AUH': 'Abu Dhabi', 'RKT': 'Ras Al Khaimah', 'AAN': 'Al Ain',
  'DOH': 'Doha', 'MCT': 'Muscat', 'SLL': 'Salalah', 'BAH': 'Bahrain',
  'KWI': 'Kuwait',
  // Middle East and Turkey
  'IST': 'Istanbul', 'SAW': 'Istanbul Sabiha', 'ESB': 'Ankara',
  'AYT': 'Antalya', 'AMM': 'Amman', 'BEY': 'Beirut', 'CAI': 'Cairo',
  'BGW': 'Baghdad', 'NJF': 'Najaf', 'BSR': 'Basra', 'EBL': 'Erbil',
  'IKA': 'Tehran', 'MHD': 'Mashhad', 'DAM': 'Damascus', 'GYD': 'Baku',
  'TAS': 'Tashkent', 'KBL': 'Kabul',
  // South and East Asia
  'DEL': 'Delhi', 'BOM': 'Mumbai', 'DAC': 'Dhaka', 'CMB': 'Colombo',
  'MLE': 'Male', 'KTM': 'Kathmandu', 'BKK': 'Bangkok', 'HKT': 'Phuket',
  'KUL': 'Kuala Lumpur', 'SIN': 'Singapore', 'CGK': 'Jakarta',
  'DPS': 'Bali', 'HKG': 'Hong Kong', 'PEK': 'Beijing', 'PKX': 'Beijing',
  'PVG': 'Shanghai', 'CAN': 'Guangzhou', 'URC': 'Urumqi', 'NRT': 'Tokyo',
  'HND': 'Tokyo', 'ICN': 'Seoul', 'MNL': 'Manila',
  // Europe
  'LHR': 'London', 'LGW': 'London Gatwick', 'MAN': 'Manchester',
  'BHX': 'Birmingham', 'CDG': 'Paris', 'FRA': 'Frankfurt', 'MUC': 'Munich',
  'AMS': 'Amsterdam', 'MXP': 'Milan', 'FCO': 'Rome', 'BCN': 'Barcelona',
  'MAD': 'Madrid', 'CPH': 'Copenhagen', 'OSL': 'Oslo', 'ARN': 'Stockholm',
  'ATH': 'Athens', 'VIE': 'Vienna', 'ZRH': 'Zurich', 'BRU': 'Brussels',
  'DUB': 'Dublin',
  // Americas, Africa, Oceania
  'JFK': 'New York', 'EWR': 'Newark', 'IAD': 'Washington', 'ORD': 'Chicago',
  'IAH': 'Houston', 'DFW': 'Dallas', 'LAX': 'Los Angeles',
  'SFO': 'San Francisco', 'YYZ': 'Toronto', 'YVR': 'Vancouver',
  'YUL': 'Montreal', 'JNB': 'Johannesburg', 'NBO': 'Nairobi',
  'ADD': 'Addis Ababa', 'CMN': 'Casablanca', 'SYD': 'Sydney',
  'MEL': 'Melbourne', 'PER': 'Perth', 'AKL': 'Auckland',
};

/// `ISB` as `Islamabad (ISB)`; anything else as it was typed.
/// A picked airport, `LHE Lahore`, as `Lahore (LHE)` too.
String airportLabel(String typed) {
  final t = typed.trim();
  final city = kAirportCities[t.toUpperCase()];
  if (city != null) return '$city (${t.toUpperCase()})';
  final picked = _picked.firstMatch(t);
  return picked == null ? t : '${picked[2]} (${picked[1]})';
}

final _picked = RegExp(r"^([A-Z]{3}) ([A-Z][A-Za-z .'\-]*)$");

final _sector = RegExp(r'(?<![A-Za-z(])([A-Z]{3}) › ([A-Z]{3})(?![A-Za-z)])');

/// Every bare `ISB › BAH` in [text] with its cities named. A sector
/// already written with names is left alone.
String withCityNames(String text) => text.replaceAllMapped(
    _sector, (m) => '${airportLabel(m[1]!)} › ${airportLabel(m[2]!)}');
