/// Website tools: the media library.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/site_runtime.dart';
import 'widgets/posting_ui.dart';

typedef SiteSave = Future<void> Function(Map<String, Object?> data, String done);

Widget _row(String a, String b, Widget trailing, {Key? key}) => Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(
            flex: 2,
            child: Text(a,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(color: cc.textPrimary)
                    .copyWith(fontWeight: FontWeight.w600))),
        const SizedBox(width: AppSpace.sm),
        Expanded(
            flex: 3,
            child: Text(b,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(color: cc.textSecondary))),
        trailing,
      ]),
    );

/// Named image links with the links each one replaced.
class MediaLibraryPanel extends StatefulWidget {
  const MediaLibraryPanel({super.key, required this.site, required this.save});
  final Map<String, dynamic>? site;
  final SiteSave save;

  @override
  State<MediaLibraryPanel> createState() => _MediaState();
}

class _MediaState extends State<MediaLibraryPanel> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  String _error = '';

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = cleanMedia(widget.site?['media']);
    Future<void> put(List<SiteMedia> next, String done) =>
        widget.save({'media': [for (final m in next) m.toMap()]}, done);
    return WorkPanel(
      key: const ValueKey('site-media'),
      title: 'Media library',
      subtitle: 'Image links by name. Saving a new link under the same name '
          'keeps the old one, so it can be put back.',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final m in media)
          _row(
              m.name,
              m.previous.isEmpty
                  ? m.url
                  : '${m.url}  (${m.previous.length} earlier)',
              key: ValueKey('media-${m.name}'),
              Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                    tooltip: 'Copy link',
                    icon: const Icon(Icons.copy, size: 17),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: m.url));
                      ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Link copied')));
                    }),
                if (m.previous.isNotEmpty)
                  IconButton(
                      key: ValueKey('media-restore-${m.name}'),
                      tooltip: 'Put the earlier link back',
                      icon: const Icon(Icons.history, size: 18),
                      onPressed: () => put([
                            for (final x in media)
                              x == m
                                  ? SiteMedia(m.name, m.previous.last, [
                                      ...m.previous
                                          .take(m.previous.length - 1),
                                      m.url
                                    ])
                                  : x
                          ], 'Earlier link restored')),
                IconButton(
                    tooltip: 'Remove',
                    icon: const Icon(Icons.delete_outline, size: 18),
                    onPressed: () => put(
                        [...media.where((x) => x != m)], 'Image removed')),
              ])),
        const SizedBox(height: AppSpace.sm),
        Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                  width: 220,
                  child: TextField(
                      key: const ValueKey('media-name'),
                      controller: _name,
                      decoration: const InputDecoration(labelText: 'Name'))),
              SizedBox(
                  width: 320,
                  child: TextField(
                      key: const ValueKey('media-url'),
                      controller: _url,
                      decoration: const InputDecoration(
                          labelText: 'Image link', hintText: 'https://'))),
              FilledButton(
                  key: const ValueKey('media-save'),
                  onPressed: () {
                    final name = _name.text.trim();
                    final url = _url.text.trim();
                    final bad = name.isEmpty
                        ? 'Give the image a name.'
                        : !url.startsWith('https://')
                            ? 'The link must start with https://'
                            : '';
                    setState(() => _error = bad);
                    if (bad.isNotEmpty) return;
                    final old =
                        media.where((x) => x.name == name).firstOrNull;
                    put([
                      for (final x in media)
                        if (x != old) x,
                      SiteMedia(name, url, [
                        ...?old?.previous,
                        if (old != null && old.url != url) old.url
                      ]),
                    ], old == null ? 'Image saved' : 'New version saved');
                    _name.clear();
                    _url.clear();
                  },
                  child: const Text('Save image')),
            ]),
        if (_error.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(top: AppSpace.sm),
              child: Text(_error,
                  key: const ValueKey('media-error'),
                  style: AppType.bodySmall(color: cc.error))),
      ]),
    );
  }
}
