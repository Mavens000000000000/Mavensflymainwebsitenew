/// Verifiable business credentials.
///
/// ─────────────────────────────────────────────────────────────────────
/// WHY THIS FILE EXISTS
/// ─────────────────────────────────────────────────────────────────────
///
/// The site describes MavensFly as a "licensed Pakistani travel agency"
/// in roughly twenty places. That claim is either the company's single
/// strongest trust signal or a legal exposure, and which one depends on
/// a fact only the owner holds.
///
/// The relevant law, checked against primary sources (see
/// docs/COMPLIANCE.md for citations):
///
///  • Travel Agencies Act 1976, s.6(1) — "no person shall hold himself
///    out or act as a travel agency unless he holds a licence." In
///    Punjab this is the DTS licence.
///  • Punjab Consumer Protection Act 2005, s.21(h) — it is an offence to
///    represent that a provider has "any sponsorship, approval,
///    endorsement or affiliation" it does not have.
///  • Hajj and Umrah (Regulation) Act 2024, ss.2(xxvi), 10, 12 — Umrah
///    Group Organiser is a distinct licence from HGO, granted to private
///    limited companies by MoRA.
///
/// Competitor research found the market convention is to publish the
/// NUMBER, not the adjective: rivals display "Govt Licence #9883" and
/// "IATA Accredited since 2012" as persistent badges. An unverifiable
/// "licensed" is weaker than a checkable number — and riskier.
///
/// ─────────────────────────────────────────────────────────────────────
/// HOW TO USE IT
/// ─────────────────────────────────────────────────────────────────────
///
/// Every field below is empty on purpose. Nothing renders while a field
/// is blank, so the site today says exactly what it said before — no
/// claim has been added or removed by this file existing.
///
/// Fill in only what the company actually holds, and the number appears
/// site-wide wherever credentials are shown. Leave anything unheld
/// blank; a blank field is correct and safe, an invented one is an
/// offence under PCPA s.21.
abstract final class Credentials {
  /// SECP incorporation number (CUIN). Companies Act 2017 s.22 requires
  /// the company name and incorporation number to be displayed at the
  /// business premises and on official publications.
  static const String cuin = '';

  /// Department of Tourist Services licence number, and the province
  /// that issued it. Required to act as a travel agency at all.
  static const String dtsLicence = '';
  static const String dtsProvince = 'Punjab';

  /// MoRA Umrah Group Organiser registration, if the company is on the
  /// approved Umrah operator list in its own right.
  ///
  /// If Umrah is instead fulfilled through an approved partner, leave
  /// this blank and name the partner in [umrahPartner] — that is an
  /// accurate disclosure and satisfies PCPA s.16, whereas implying your
  /// own registration would not.
  static const String umrahRegistration = '';
  static const String umrahPartner = '';

  /// IATA accreditation. Commercial, not statutory — but only claimable
  /// if actually accredited rather than ticketing via a consolidator.
  static const String iataCode = '';

  /// National Tax Number / sales-tax registration, if displayed.
  static const String ntn = '';

  /// True once at least one verifiable credential exists, so callers can
  /// decide whether a credentials block is worth rendering at all.
  static bool get hasAny =>
      cuin.isNotEmpty ||
      dtsLicence.isNotEmpty ||
      umrahRegistration.isNotEmpty ||
      umrahPartner.isNotEmpty ||
      iataCode.isNotEmpty;

  /// Label/value pairs for whatever is actually set, in the order a
  /// sceptical customer would want them.
  static List<({String label, String value})> get all => [
        if (dtsLicence.isNotEmpty)
          (label: 'DTS Licence ($dtsProvince)', value: dtsLicence),
        if (umrahRegistration.isNotEmpty)
          (label: 'MoRA Umrah Registration', value: umrahRegistration),
        if (umrahPartner.isNotEmpty)
          (label: 'Umrah fulfilled via', value: umrahPartner),
        if (iataCode.isNotEmpty) (label: 'IATA', value: iataCode),
        if (cuin.isNotEmpty) (label: 'SECP Incorporation', value: cuin),
        if (ntn.isNotEmpty) (label: 'NTN', value: ntn),
      ];
}
