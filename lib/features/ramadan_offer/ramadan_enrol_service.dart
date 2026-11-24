import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'ramadan_offer_models.dart';

/// The Apps Script web-app endpoint that receives Ramadan enrolments.
///
/// LIVE since 2026-11-18 ~04:12 PKT, verified end-to-end by Morphi
/// himself. It writes to the sheet "MavensFLY - Ramadan Umrah
/// Installment Enrolments" in the MavensFLY account.
///
/// The endpoint answers the POST with a 302 and then the JSON on the
/// redirect target. On Flutter web the underlying XHR/fetch layer
/// follows that redirect automatically and returns the final JSON, so
/// this client does a plain POST and reads the body — never a manual
/// redirect, never a second request.
const String kRamadanEnrolEndpoint =
    'https://script.google.com/macros/s/AKfycbyreesYKCWYuKD0Zda5oEoQq65KPFkrBBiQkFiuJnV67n7KXB60pNbJlFwAhadgw7tJgw/exec';

/// The result of an enrolment submission. On success [ref] is the
/// reference the endpoint returned (e.g. `MF-RAM-YYMMDD-XXXX`) — it is
/// never invented client-side. On failure [error] is a plain message
/// and the visitor's data stays in the form for a retry.
class RamadanEnrolResult {
  const RamadanEnrolResult({required this.ok, this.ref, this.error});

  final bool ok;
  final String? ref;
  final String? error;
}

/// The stages of an enrolment submission, reported through
/// [RamadanEnrolService.submit]'s `onProgress` so the form can show
/// honest staged status instead of a bare bar.
///
/// Honesty note: the endpoint takes ONE POST with all three files, so
/// there is no per-file network upload to report. The three
/// `preparing…` stages are the base64-encoding of each file (the work
/// the client does before the POST), and `sending` is the POST itself
/// — which is where the time actually goes (measured 2026-11-18: ~8s
/// server time plus the upload). The labels say "Preparing…", never
/// "Uploading…", because that is what is happening.
enum RamadanSubmitStage {
  preparingReceipt,
  preparingCnic,
  preparingPassport,
  sending,
}

/// Posts Ramadan enrolments to the Apps Script endpoint.
///
/// The POST goes out with `Content-Type: text/plain` on purpose: a
/// `application/json` content type triggers a CORS preflight (OPTIONS)
/// that Apps Script web apps do not answer, so the request would fail
/// before ever reaching `doPost`. The script reads
/// `e.postData.contents` regardless of content type, so the JSON body
/// arrives intact.
class RamadanEnrolService {
  RamadanEnrolService({http.Client? client, String? endpoint})
    : _client = client ?? http.Client(),
      _endpoint = endpoint ?? kRamadanEnrolEndpoint;

  final http.Client _client;

  /// The endpoint this instance posts to. Defaults to
  /// [kRamadanEnrolEndpoint]; tests pass a fake URL so the placeholder
  /// guard below does not short-circuit the POST logic.
  final String _endpoint;

  Future<RamadanEnrolResult> submit({
    required RamadanOfferPackage package,
    required String name,
    required String mobile,
    required String whatsapp,
    required String email,
    required RamadanUploadFile receipt,
    required RamadanUploadFile cnic,
    required RamadanUploadFile passport,
    void Function(RamadanSubmitStage stage)? onProgress,
  }) async {
    if (_endpoint.contains('REPLACE-WITH-DEPLOYED')) {
      return const RamadanEnrolResult(
        ok: false,
        error:
            'Enrolment is not set up yet — please contact us on '
            'WhatsApp and our team will enrol you directly.',
      );
    }
    onProgress?.call(RamadanSubmitStage.preparingReceipt);
    final receiptJson = receipt.toJson();
    onProgress?.call(RamadanSubmitStage.preparingCnic);
    final cnicJson = cnic.toJson();
    onProgress?.call(RamadanSubmitStage.preparingPassport);
    final passportJson = passport.toJson();
    final payload = <String, dynamic>{
      'package': package.id,
      'name': name.trim(),
      'mobile': normalizePakistaniMobile(mobile),
      'whatsapp': normalizePakistaniMobile(whatsapp),
      'email': email.trim(),
      'packagePrice': package.pricePkr,
      'advance': package.advancePkr,
      'monthly': package.monthlyPkr,
      'receipt': receiptJson,
      'cnic': cnicJson,
      'passport': passportJson,
    };
    try {
      onProgress?.call(RamadanSubmitStage.sending);
      final response = await _client
          .post(
            Uri.parse(_endpoint),
            headers: <String, String>{'Content-Type': 'text/plain'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 30));
      final body = jsonDecode(response.body);
      if (body is! Map<String, dynamic>) {
        return const RamadanEnrolResult(
          ok: false,
          error:
              'The enrolment service sent back something unexpected. '
              'Your details are still here — please try again.',
        );
      }
      if (body['ok'] == true) {
        final ref = body['ref'];
        return RamadanEnrolResult(
          ok: true,
          ref: ref is String && ref.isNotEmpty ? ref : null,
        );
      }
      final error = body['error'];
      return RamadanEnrolResult(
        ok: false,
        error: error is String && error.isNotEmpty
            ? error
            : 'The enrolment could not be saved. Your details are still '
                  'here — please try again.',
      );
    } on TimeoutException {
      return const RamadanEnrolResult(
        ok: false,
        error:
            'The enrolment took too long to send. Your details are '
            'still here — please try again.',
      );
    } on FormatException {
      return const RamadanEnrolResult(
        ok: false,
        error:
            'The enrolment service sent back something unexpected. '
            'Your details are still here — please try again.',
      );
    } catch (_) {
      return const RamadanEnrolResult(
        ok: false,
        error:
            'Something went wrong while sending your enrolment. Your '
            'details are still here — please try again.',
      );
    }
  }
}
