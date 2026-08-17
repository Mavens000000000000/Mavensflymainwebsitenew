/// Web passport picker: file input → downscaled JPEG data URI.
///
/// ── WHY THE DOWNSCALE IS NOT OPTIONAL ──────────────────────────────────
///
/// A phone photo of a passport is 3–8 MB. The attachment is stored as a
/// base64 data URI inside a Firestore document (the same pattern the
/// booking documents already use), and a Firestore document holds one
/// megabyte TOTAL — so an un-downscaled photo does not "work slowly", it
/// fails the write outright, after the customer already saw their
/// confirmation. Drawing the image onto a canvas capped at 1600px and
/// re-encoding as JPEG q0.8 lands a typical passport page at 150–400 KB
/// with the MRZ line still comfortably legible.
///
/// Images only, deliberately: a PDF cannot go through a canvas, cannot
/// be downscaled, and a multi-page scan blows the document limit. The
/// input's `accept` says so instead of letting the write fail later.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'passport_picker_stub.dart' show PickedPassport;

export 'passport_picker_stub.dart' show PickedPassport;

Future<PickedPassport?> pickPassportImage() async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/*';
  final done = Completer<PickedPassport?>();

  input.onchange = ((web.Event _) {
    final files = input.files;
    if (files == null || files.length == 0) {
      done.complete(null);
      return;
    }
    final file = files.item(0)!;
    final reader = web.FileReader();
    reader.onload = ((web.Event _) {
      _downscale(reader.result as JSString?, file.name)
          .then(done.complete, onError: (_) => done.complete(null));
    }).toJS;
    reader.onerror = ((web.Event _) => done.complete(null)).toJS;
    reader.readAsDataURL(file);
  }).toJS;

  // A dismissed picker fires no event at all; without this the caller's
  // future never completes and the slot's button stays busy forever.
  web.window.addEventListener(
    'focus',
    ((web.Event _) {
      Timer(const Duration(seconds: 1), () {
        if (!done.isCompleted &&
            (input.files == null || input.files!.length == 0)) {
          done.complete(null);
        }
      });
    }).toJS,
    web.AddEventListenerOptions(once: true),
  );

  input.click();
  return done.future;
}

Future<PickedPassport?> _downscale(JSString? dataUrl, String name) {
  final done = Completer<PickedPassport?>();
  if (dataUrl == null) {
    done.complete(null);
    return done.future;
  }
  final img = web.HTMLImageElement();
  img.onload = ((web.Event _) {
    try {
      const maxSide = 1600;
      var w = img.naturalWidth;
      var h = img.naturalHeight;
      if (w > maxSide || h > maxSide) {
        final scale = maxSide / (w > h ? w : h);
        w = (w * scale).round();
        h = (h * scale).round();
      }
      final canvas = web.HTMLCanvasElement()
        ..width = w
        ..height = h;
      final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D;
      // A transparent PNG source composites onto black in a JPEG;
      // painting white first keeps a scanned page looking like paper.
      ctx.fillStyle = '#ffffff'.toJS;
      ctx.fillRect(0, 0, w.toDouble(), h.toDouble());
      ctx.drawImage(img, 0, 0, w.toDouble(), h.toDouble());
      final uri = canvas.toDataUrl('image/jpeg', 0.8);
      // The base64 payload is ~4/3 of the byte size; the guard the
      // caller applies compares real bytes.
      final b64 = uri.substring(uri.indexOf(',') + 1);
      final bytes = base64Decode(b64).length;
      done.complete(
          PickedPassport(name: name, dataUri: uri, bytes: bytes));
    } catch (_) {
      done.complete(null);
    }
  }).toJS;
  img.onerror = ((web.Event _) => done.complete(null)).toJS;
  img.src = dataUrl.toDart;
  return done.future;
}
