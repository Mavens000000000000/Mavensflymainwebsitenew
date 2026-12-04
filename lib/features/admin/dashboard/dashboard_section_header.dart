/// Dashboard section group header — navy-gradient roundel icon + title.
///
/// Presentation only. Optional trailing action slot (e.g. "View all").
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';

class DashboardSectionHeader extends StatelessWidget {
  const DashboardSectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.ink800, AppColors.ink500],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 16, color: Colors.white),
        ),
        const SizedBox(width: AppSpace.sm2),
        Expanded(
          child: Text(
            title,
            // cc (redesign B3): the roundel above stays AppColors — a
            // brand disc, dark in both brightnesses with a white icon,
            // like the navigation rail. The title is body text and
            // must follow the brightness.
            style: AppType.h3(color: cc.textPrimary).copyWith(fontSize: 17),
          ),
        ),
        if (trailing case final Widget t) t,
      ],
    );
  }
}
