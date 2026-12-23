/// The console's own look, for a test that draws its screens or windows:
///
///     MaterialApp(
///       theme: AppTheme.console,
///       builder: consoleLookBuilder,
///
/// It is the Theme the console itself puts over every screen
/// (admin_dashboard.dart, build), so a window stands where it really
/// stands: on a phone 10 px from the sides, not Flutter's 40.
library;

import 'package:flutter/material.dart';
import 'package:mavensfly/features/admin/widgets/admin_responsive.dart'
    show consoleLook;

Widget consoleLookBuilder(BuildContext context, Widget? child) =>
    Theme(data: consoleLook(context), child: child!);
