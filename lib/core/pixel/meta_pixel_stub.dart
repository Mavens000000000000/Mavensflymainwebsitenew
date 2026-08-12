/// No-op Meta Pixel for non-web platforms and unit tests.
library;

void metaPixelInit(String pixelId) {}

void metaPixelTrack(String event, [Map<String, Object?>? params]) {}
