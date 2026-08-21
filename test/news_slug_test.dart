// The Dart half of the slug contract.
//
// The prerenderer (JavaScript) names the file `/news/{slug}/index.html`.
// The app (Dart) resolves an incoming path to a post. If those two
// disagree by one character the result is a 404 on a page that exists —
// and it is a 404 nobody notices in testing, because the app renders the
// post client-side from its own list while only the crawler gets the
// miss.
//
// tool/rules/newsslug.fixtures.json holds the fixtures and the slug each
// one must produce. tool/rules/newsslug.test.mjs asserts the JavaScript
// against it; this file asserts the Dart against the same rows. Neither
// runtime has to invoke the other, and either drifting fails its own
// test.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';

void main() {
  final raw = File('tool/rules/newsslug.fixtures.json').readAsStringSync();
  final fixtures = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();

  test('the contract file is present and populated', () {
    expect(fixtures, isNotEmpty);
    for (final f in fixtures) {
      expect(f.containsKey('id'), isTrue);
      expect(f.containsKey('title'), isTrue);
      expect(f.containsKey('slug'), isTrue);
    }
  });

  group('Dart produces the slug the prerenderer named the file with', () {
    for (final f in fixtures) {
      final title = f['title'] as String;
      final label = title.isEmpty
          ? '(empty title)'
          : title.length > 40
              ? '${title.substring(0, 40)}…'
              : title;
      test('$label  →  ${f['slug']}', () {
        final post = Post(
          id: f['id'] as String,
          title: title,
          body: '',
        );
        expect(post.slug, f['slug'],
            reason: 'JavaScript writes /news/${f['slug']}/index.html; '
                'Dart must resolve that exact path');
      });
    }
  });

  group('the properties the contract rests on', () {
    test('the same title with different ids gives different slugs', () {
      // The whole reason six characters of the document id are in the
      // slug: a title-only rule would need a collision policy identical
      // in two languages, including the ORDER the posts are read in.
      final a = Post(id: 'abc123def456', title: 'Umrah visa update',
          body: '');
      final b = Post(id: 'zzz999yyy888', title: 'Umrah visa update',
          body: '');
      expect(a.slug, isNot(b.slug));
    });

    test('the slug is stable — the same post always resolves the same',
        () {
      final p = Post(id: 'abc123def456', title: 'Umrah visa update',
          body: '');
      expect(p.slug, p.slug);
      expect(
          Post(id: 'abc123def456', title: 'Umrah visa update', body: '')
              .slug,
          p.slug);
    });

    test('every slug is URL-safe', () {
      for (final f in fixtures) {
        final post = Post(
            id: f['id'] as String, title: f['title'] as String, body: '');
        expect(post.slug, matches(RegExp(r'^[a-z0-9-]*$')),
            reason: post.slug);
        expect(post.slug, isNot(startsWith('-')));
        expect(post.slug, isNot(endsWith('-')));
        expect(post.slug.contains('--'), isFalse);
      }
    });

    test('slugifyTitle on its own drops the id', () {
      expect(slugifyTitle('Umrah visa update'), 'umrah-visa-update');
    });

    test('and is idempotent', () {
      const t = 'Ramadan 2026 — packages & prices';
      expect(slugifyTitle(slugifyTitle(t)), slugifyTitle(t));
    });
  });
}
