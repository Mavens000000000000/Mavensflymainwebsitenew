/// Where the backend lives — one place, not many.
///
/// The backend moved off Cloud Functions onto the agency's own server
/// (Coolify, api.mavensflytravel.com), so the app must never hardcode a
/// cloudfunctions.net hostname again. Every HTTP call to our own
/// backend builds its URL from this constant.
///
/// Override per environment without touching code:
///   flutter build web --dart-define=API_BASE=http://localhost:8080
library;

const String kApiBase = String.fromEnvironment(
  'API_BASE',
  defaultValue: 'https://api.mavensflytravel.com',
);
