// Platform-neutral facade for the Meta (Facebook) Pixel. Web builds get
// the real js-interop bridge; VM builds (tests) get the no-op stub.
//
// The pixel ID is NEVER hard-coded: it lives in settings/marketing and
// the bridge is only armed once the admin has entered one. No ID = the
// site loads no Meta script at all.
export 'meta_pixel_stub.dart'
    if (dart.library.js_interop) 'meta_pixel_web.dart';
