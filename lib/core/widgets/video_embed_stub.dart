import 'package:flutter/material.dart';

import 'external_links.dart';

/// Non-web fallback: open the video in the platform browser/player.
Widget buildVideoEmbed(String url) => Center(
      child: FilledButton.icon(
        onPressed: () => openExternalWithFeedback(url),
        icon: const Icon(Icons.play_circle_outline),
        label: const Text('Play video'),
      ),
    );
