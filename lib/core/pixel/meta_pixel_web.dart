/// Meta (Facebook) Pixel bridge — web implementation.
///
/// Injects the standard fbq bootstrap the first time [metaPixelInit] is
/// called with a non-empty ID, then forwards events. Everything is
/// wrapped so an ad-blocker (which WILL null out fbq for a good slice
/// of visitors) can never throw into the storefront.
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

bool _injected = false;

/// Loads the pixel and fires the first PageView. Safe to call more than
/// once — only the first non-empty ID wins.
void metaPixelInit(String pixelId) {
  final id = pixelId.trim();
  if (id.isEmpty || _injected) return;
  // The ID lands inside a script element; only digits are plausible and
  // anything else is refused rather than interpolated.
  if (!RegExp(r'^[0-9]{5,20}$').hasMatch(id)) return;
  _injected = true;
  try {
    final script = web.document.createElement('script')
        as web.HTMLScriptElement;
    // The official fbq snippet, verbatim apart from the interpolated
    // (digits-only, validated above) pixel id.
    script.text = '''
!function(f,b,e,v,n,t,s){if(f.fbq)return;n=f.fbq=function(){n.callMethod?
n.callMethod.apply(n,arguments):n.queue.push(arguments)};
if(!f._fbq)f._fbq=n;n.push=n;n.loaded=!0;n.version='2.0';
n.queue=[];t=b.createElement(e);t.async=!0;
t.src=v;s=b.getElementsByTagName(e)[0];
s.parentNode.insertBefore(t,s)}(window,document,'script',
'https://connect.facebook.net/en_US/fbevents.js');
fbq('init', '$id');
fbq('track', 'PageView');
''';
    web.document.head?.appendChild(script);
  } catch (_) {
    // Blocked script, CSP, ad-blocker — the storefront must not care.
  }
}

/// Forwards a standard or custom event (Lead, Contact, PageView…) to
/// fbq when the pixel is armed and survived the ad-blockers.
void metaPixelTrack(String event, [Map<String, Object?>? params]) {
  if (!_injected) return;
  try {
    final w = web.window as JSObject;
    if (!w.has('fbq')) return;
    final args = <JSAny?>['track'.toJS, event.toJS];
    if (params != null && params.isNotEmpty) {
      final obj = JSObject();
      params.forEach((k, v) {
        obj.setProperty(
            k.toJS,
            switch (v) {
              null => null,
              num n => n.toJS,
              bool b => b.toJS,
              _ => v.toString().toJS,
            });
      });
      args.add(obj);
    }
    w.callMethodVarArgs('fbq'.toJS, args);
  } catch (_) {
    // Never throw into the UI for analytics.
  }
}
