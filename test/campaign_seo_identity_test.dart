// The Dart half of one rule with two implementations.
//
// The build's meta check fails the WHOLE deploy when two routes share
// a title or a description — and the Duplicate action copies a
// campaign's `seo` map verbatim, so duplicate-then-publish guarantees
// exactly that collision. The admin therefore refuses such a publish
// before it can happen, which means it has to derive the same two
// strings the prerenderer will.
//
// The prerenderer is JavaScript (tool/seo/promo.mjs). Two
// implementations of one rule drift, so both assert against the same
// committed fixture. The mirror is tool/rules/campaignseo.test.mjs.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/marketing_page.dart';

void main() {
  final fixture = jsonDecode(
      File('tool/seo/campaign-seo-fixture.json').readAsStringSync())
      as Map<String, dynamic>;
  final cases = (fixture['cases'] as List).cast<Map<String, dynamic>>();

  test('the fixture is not empty — a vacuous guard proves nothing', () {
    expect(cases.length, greaterThanOrEqualTo(6));
  });

  for (final c in cases) {
    test('seo identity: ${c['name']}', () {
      final m = Map<String, dynamic>.from(c['page'] as Map);
      final page = MarketingPage(
        slug: 'x',
        internalName: m['internalName'] as String? ?? '',
        campaign: m['campaign'] is Map
            ? CampaignConfig.fromMap(
                Map<String, dynamic>.from(m['campaign'] as Map))
            : null,
        seo: Map<String, dynamic>.from(m['seo'] as Map? ?? const {}),
      );
      expect(page.seoTitleEffective, c['title']);
      expect(page.seoDescriptionEffective, c['desc']);
    });
  }

  group('indexable', () {
    test('a campaign with noindex on is not indexable', () {
      expect(
          const MarketingPage(
                  slug: 'x', internalName: 'x', seo: {'noindex': true})
              .indexable,
          isFalse);
    });

    test('and everything else IS — including a page with no seo map', () {
      // The default matters: an indexable campaign page that nothing
      // links to fails the build's orphan rule, so this is the value
      // the publish guard reads.
      expect(const MarketingPage(slug: 'x', internalName: 'x').indexable,
          isTrue);
    });
  });
}
