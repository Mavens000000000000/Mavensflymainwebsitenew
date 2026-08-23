// The JS half of one rule with two implementations.
//
// campaignSeoIdentity() decides the <title> and meta description the
// build publishes for every campaign page — and check_meta fails the
// WHOLE deploy when two routes share either string. The admin refuses
// to publish a colliding campaign before that happens, which means the
// admin needs the same derivation, in Dart.
//
// Neither side may drift, so both assert against the same committed
// fixture. The mirror is test/campaign_seo_identity_test.dart.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { campaignSeoIdentity } from '../seo/promo.mjs';

const fixture = JSON.parse(
  readFileSync(new URL('../seo/campaign-seo-fixture.json', import.meta.url),
    'utf8'));

test('the fixture is not empty — a vacuous guard proves nothing', () => {
  assert.ok(fixture.cases.length >= 6);
});

for (const c of fixture.cases) {
  test(`seo identity: ${c.name}`, () => {
    const got = campaignSeoIdentity(c.page);
    assert.equal(got.title, c.title);
    assert.equal(got.desc, c.desc);
  });
}
