import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import 'external_links.dart';

final Set<String> _registered = {};

/// Convert common YouTube URL shapes to their embeddable form.
String? _youtubeEmbed(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return null;
  final host = uri.host.replaceFirst('www.', '');
  String? id;
  if (host == 'youtu.be') {
    id = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
  } else if (host.endsWith('youtube.com')) {
    if (uri.pathSegments.isNotEmpty && uri.pathSegments.first == 'watch') {
      id = uri.queryParameters['v'];
    } else if (uri.pathSegments.length >= 2 &&
        (uri.pathSegments.first == 'shorts' ||
            uri.pathSegments.first == 'embed')) {
      id = uri.pathSegments[1];
    }
  }
  if (id == null || id.isEmpty) return null;
  return 'https://www.youtube.com/embed/$id';
}

/// Inline video player: YouTube iframe, HTML5 <video> for direct files,
/// external-open button otherwise.
Widget buildVideoEmbed(String url) {
  final embed = _youtubeEmbed(url);
  final isFile = url.toLowerCase().split('?').first.endsWith('.mp4') ||
      url.toLowerCase().split('?').first.endsWith('.webm');
  if (embed == null && !isFile) {
    return Center(
      child: FilledButton.icon(
        onPressed: () => openExternalWithFeedback(url),
        icon: const Icon(Icons.play_circle_outline),
        label: const Text('Play video'),
      ),
    );
  }
  final viewType = 'mf-video-${url.hashCode}';
  if (!_registered.contains(viewType)) {
    _registered.add(viewType);
    ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) {
      if (embed != null) {
        final iframe = web.HTMLIFrameElement()
          ..src = embed
          ..style.border = 'none'
          ..style.width = '100%'
          ..style.height = '100%'
          ..allow =
              'accelerometer; autoplay; clipboard-write; encrypted-media; '
                  'gyroscope; picture-in-picture'
          ..allowFullscreen = true;
        return iframe;
      }
      final video = web.HTMLVideoElement()
        ..src = url
        ..controls = true
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.objectFit = 'contain'
        ..style.background = '#05101F';
      return video;
    });
  }
  return HtmlElementView(viewType: viewType);
}
