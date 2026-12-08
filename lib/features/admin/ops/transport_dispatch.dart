/// Transport dispatch: the day's transfers on one board.
///
/// Stream A's stub, so the menu can name the section while the board is
/// built (design 7.2). Stream B replaces the body before the release; a
/// stub never reaches `main`.
library;

import 'package:flutter/widgets.dart';

class TransportDispatchSection extends StatelessWidget {
  const TransportDispatchSection({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
