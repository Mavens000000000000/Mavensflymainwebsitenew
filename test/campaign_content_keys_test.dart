// Every box in the campaign editor must change something on the page.
//
// Eleven of the twenty-one content fields had stopped doing anything.
// fareCardTitle, fareBand, urgencyLine, deadline, primaryCtaLabel,
// secondaryCtaLabel, whyTitle, finalCtaLine, originalPrice, promoPrice,
// discountLabel — every one superseded by the structured
// `CampaignConfig` block, every one still sitting in the editor.
//
// An operator could type a promo price into a box, press Save, watch
// the success snackbar, open the live page and find it unchanged. The
// only feedback was the page itself, and the page said nothing. That
// is the worst kind of broken: it looks like it works.
//
// This is the guard, in BOTH directions, because both failures are
// real: a key nothing renders is a lie to the operator, and a key the
// renderer reads but the editor does not offer is content nobody can
// set.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/marketing_page.dart';

void main() {
  final screen =
      File('lib/features/marketing/campaign_screen.dart').readAsStringSync();

  /// Every `s('…')` lookup the renderer performs — the STRING content
  /// map, which is what `contentKeys` describes. The list-valued ones
  /// (`l('trust')`, `l('faqs')`) have their own multi-line boxes and
  /// are checked separately below.
  final rendered = {
    for (final m in RegExp(r"\bs\('([a-zA-Z]+)'\)").allMatches(screen))
      m.group(1)!,
  };
  final declared = {for (final (k, _) in contentKeys) k};

  test('the renderer actually reads something — a vacuous set here '
      'would make both assertions below pass on nothing', () {
    expect(rendered.length, greaterThanOrEqualTo(8));
    expect(declared.length, greaterThanOrEqualTo(8));
  });

  test('every editable key changes something on the page', () {
    final dead = declared.difference(rendered).toList()..sort();
    expect(dead, isEmpty,
        reason: 'these boxes are in the campaign editor and the page '
            'never reads them, so filling one in does nothing and says '
            'nothing: ${dead.join(', ')}');
  });

  test('every key the page reads can be edited', () {
    // The other direction: content the renderer wants and the editor
    // does not offer is content that can only be set by hand in
    // Firestore.
    final unreachable = rendered.difference(declared).toList()..sort();
    expect(unreachable, isEmpty,
        reason: 'the page renders these and the editor has no field '
            'for them: ${unreachable.join(', ')}');
  });

  test('the list ones are covered too', () {
    // `trust` and `faqs` are Lists, edited by their own multi-line
    // boxes rather than through contentKeys, so they are exempt from
    // the two rules above — but they must still be RENDERED, which is
    // what put whyBullets on this list in the first place.
    for (final key in ['trust', 'faqs']) {
      expect(screen.contains("l('$key')"), isTrue,
          reason: '$key has an editor box and no renderer');
    }
  });

  test('the editor no longer offers the why-us bullets box', () {
    // Superseded by the campaign block's own sections. Its stored
    // value is untouched; it is simply not asked for.
    final admin = File('lib/features/admin/admin_marketing.dart')
        .readAsStringSync();
    expect(admin.contains('Why-us bullets'), isFalse);
    expect(screen.contains('whyBullets'), isFalse);
  });

  test('a save MERGES over the existing draft, never rebuilds it', () {
    // Removing a key from `contentKeys` used to wipe its stored value
    // on the next save, because the draft map was rebuilt from that
    // list. Nothing in this system erases what someone typed.
    final admin = File('lib/features/admin/admin_marketing.dart')
        .readAsStringSync();
    final at = admin.indexOf('final draft = <String, dynamic>{');
    expect(at, greaterThan(-1));
    expect(admin.substring(at, at + 700).contains(
        '...(widget.existing?.draft ?? const {})'), isTrue);
  });

  test('the removed countdown copy is carried forward, not blanked', () {
    final admin = File('lib/features/admin/admin_marketing.dart')
        .readAsStringSync();
    expect(admin.contains('countdownTitle: _cfg.countdownTitle'), isTrue);
    expect(admin.contains('_campCountdownTitle'), isFalse,
        reason: 'the input is gone; the value is not');
  });
}
