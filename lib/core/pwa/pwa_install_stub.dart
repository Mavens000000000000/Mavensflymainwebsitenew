/// Non-web stub: native apps install from the store, not a browser
/// prompt — the capability simply reports unavailable.
bool pwaCanInstall() => false;

Future<String> pwaInstall() async => 'unavailable';

/// Non-web stub: never a browser-installed app.
bool pwaStandalone() => false;
