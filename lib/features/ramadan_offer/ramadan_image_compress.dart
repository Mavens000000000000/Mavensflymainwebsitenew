import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// On-device photo compression for the Ramadan enrolment form (S5,
/// 2026-11-23 — also the enrolment-latency fix: phone photos are
/// 2–5 MB each and the form used to upload them untouched, so a submit
/// took 30–60s+ on mobile data against ~8s of server time).
///
/// A picked photo is downscaled to at most 1600px on its long edge and
/// re-encoded as JPEG quality 80. A 4 MB phone photo typically lands
/// at 300–500 KB. The 5 MB per-file cap stays as a guard; compression
/// never raises it.
///
/// Pure Dart (`package:image`, already a transitive dependency via
/// `pdf`) — no platform channels, so it runs identically on web, where
/// this form lives. Synchronous on purpose: the decode + resize +
/// encode of one phone photo is well under a second, and the caller
/// runs it right after the pick, before the file is shown.
class CompressedUpload {
  const CompressedUpload({
    required this.bytes,
    required this.mime,
    required this.name,
  });

  /// The bytes to upload.
  final Uint8List bytes;

  /// The mime to send with them.
  final String mime;

  /// The file name to send.
  final String name;
}

/// Compresses one picked file for upload, or returns the original
/// unchanged when compression does not apply:
///
/// * PDFs are never touched (a receipt PDF is already compressed).
/// * Files already under 800 KB are left alone — nothing to gain.
///   With a [limit] that figure counts instead: the quality goes down
///   step by step, then the size, until the picture fits it.
/// * An undecodable image (corrupt or truncated bytes) is returned
///   as-is, so a bad pick fails at the endpoint's validation, not here.
/// * When the JPEG re-encode comes out larger than the original
///   (small PNGs, mostly), the original wins.
///
/// A compressed image is always sent as JPEG (`.jpg` name,
/// `image/jpeg` mime): the endpoint accepts JPEG, and re-encoding a
/// PNG screenshot as JPEG is what makes the upload small. Photos are
/// opaque documents — nothing here needs PNG transparency.
CompressedUpload compressForUpload({
  required Uint8List bytes,
  required String mime,
  required String name,
  int? limit,
}) {
  CompressedUpload asIs() =>
      CompressedUpload(bytes: bytes, mime: mime, name: name);
  if (mime == 'application/pdf') return asIs();
  if (bytes.lengthInBytes <= (limit ?? 800 * 1024)) return asIs();
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return asIs();
  var resized = decoded;
  if (decoded.width > 1600 || decoded.height > 1600) {
    resized = decoded.width >= decoded.height
        ? img.copyResize(decoded, width: 1600)
        : img.copyResize(decoded, height: 1600);
  }
  var encoded = img.encodeJpg(resized, quality: 80);
  if (limit != null) {
    for (var q = 65; encoded.lengthInBytes > limit && q >= 35; q -= 15) {
      encoded = img.encodeJpg(resized, quality: q);
    }
    // A photo full of fine detail does not fit by its quality alone.
    while (encoded.lengthInBytes > limit && resized.width > 800) {
      resized = img.copyResize(resized, width: resized.width * 3 ~/ 4);
      encoded = img.encodeJpg(resized, quality: 50);
    }
  }
  if (encoded.lengthInBytes >= bytes.lengthInBytes) return asIs();
  final base = name.contains('.')
      ? name.substring(0, name.lastIndexOf('.'))
      : name;
  return CompressedUpload(
    bytes: Uint8List.fromList(encoded),
    mime: 'image/jpeg',
    name: '$base.jpg',
  );
}

/// Human size for the picked-file preview row: '3 B', '480 KB',
/// '1.2 MB'.
String formatUploadSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    final kb = bytes / 1024;
    return '${kb < 10 ? kb.toStringAsFixed(1) : kb.round()} KB';
  }
  final mb = bytes / (1024 * 1024);
  return '${mb.toStringAsFixed(1)} MB';
}
