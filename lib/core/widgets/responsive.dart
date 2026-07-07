import 'package:flutter/widgets.dart';

/// Breakpoints shared across the app.
abstract final class Breakpoints {
  static const mobile = 700.0;
  static const desktop = 1024.0;
}

extension ResponsiveContext on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;
  bool get isMobile => screenWidth < Breakpoints.mobile;
  bool get isDesktop => screenWidth >= Breakpoints.desktop;
}

/// Centers content with a max width, like a web container.
/// Horizontal padding scales with the viewport unless overridden, so
/// edges align consistently from phone to desktop.
class ContentContainer extends StatelessWidget {
  const ContentContainer({
    super.key,
    required this.child,
    this.maxWidth = 1140,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final pad = padding ??
        EdgeInsets.symmetric(
            horizontal: w >= Breakpoints.desktop
                ? 32
                : w >= Breakpoints.mobile
                    ? 26
                    : 18);
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: pad, child: child),
      ),
    );
  }
}
