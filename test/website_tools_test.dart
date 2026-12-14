import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/site_runtime.dart';

void main() {
  test('a media entry carries the links it replaced', () {
    final media = cleanMedia([
      {'name': 'Hero', 'url': 'https://a/2.jpg', 'previous': ['https://a/1.jpg']},
      {'name': 'Bad', 'url': 'ftp://x'},
    ]);
    expect(media, hasLength(1));
    expect(media.single.previous, ['https://a/1.jpg']);
    expect(media.single.toMap()['url'], 'https://a/2.jpg');
  });
}
