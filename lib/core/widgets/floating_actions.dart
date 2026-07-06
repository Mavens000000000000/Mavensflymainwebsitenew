import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../design/tokens.dart';
import '../design/typography.dart';
import '../i18n/app_lang.dart';
import 'external_links.dart';

/// Desktop: pulsing WhatsApp bubble bottom-right.
class WhatsAppBubble extends StatefulWidget {
  const WhatsAppBubble({super.key});

  @override
  State<WhatsAppBubble> createState() => _WhatsAppBubbleState();
}

class _WhatsAppBubbleState extends State<WhatsAppBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 84,
      height: 84,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) {
              final t = _pulse.value;
              return Container(
                width: 58 + 26 * t,
                height: 58 + 26 * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.whatsapp
                        .withValues(alpha: (1 - t) * 0.55),
                    width: 2,
                  ),
                ),
              );
            },
          ),
          Material(
            color: AppColors.whatsapp,
            shape: const CircleBorder(),
            elevation: 6,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => openWhatsApp(
                  message:
                      'Assalam o Alaikum! I\'m visiting your website and '
                      'need assistance.'),
              child: const SizedBox(
                width: 58,
                height: 58,
                child: Icon(Icons.chat, color: Colors.white, size: 26),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mobile: sticky bottom conversion bar — Call, WhatsApp, Book.
class MobileActionBar extends ConsumerWidget {
  const MobileActionBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    Widget action(IconData icon, String label, Color color,
        VoidCallback onTap,
        {Color foreground = Colors.white}) {
      return Expanded(
        child: Material(
          color: color,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 13),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: foreground, size: 20),
                  const SizedBox(height: 3),
                  Text(label,
                      style: AppType.button().copyWith(
                          fontSize: 11, color: foreground)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: AppColors.ink950.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: [
          action(Icons.call, L.t(lang, 'bar.call'), AppColors.ink800,
              openPhone),
          action(Icons.chat, 'WhatsApp', AppColors.whatsapp,
              () => openWhatsApp()),
          action(
              Icons.card_travel,
              L.t(lang, 'bar.packages'),
              AppColors.gold500,
              () => context.go('/umrah-packages'),
              foreground: AppColors.ink950),
        ],
      ),
    );
  }
}
