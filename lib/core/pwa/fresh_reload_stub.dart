/// Non-web stub: there is no browser cache to refresh and no page to
/// reload, so no reload is ever started.
Future<bool> startFreshReload(
  List<String> extraUrls, {
  bool force = false,
}) async =>
    false;

/// Non-web stub: there is no page script to tell.
void markFreshReloadGuard() {}

/// Non-web stub: no automatic retry.
bool takeAutoRetry() => false;
