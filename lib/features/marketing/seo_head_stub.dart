/// Non-web build of the campaign SEO applier: nothing to do — there is
/// no document head outside the browser (this is what unit tests link).
void applyCampaignSeo({
  required String title,
  String description = '',
  String canonical = '',
  String ogTitle = '',
  String ogDescription = '',
  String ogImage = '',
  bool noindex = false,
}) {}
