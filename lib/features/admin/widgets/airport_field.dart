/// A city or airport-code box that lists the matching airports as
/// staff type, and says so when a three-letter code is no airport.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';
import '../../../data/invoice_service_lines.dart';
import '../invoice_service_form.dart' show loadAirports;

class AirportField extends StatefulWidget {
  const AirportField(
      {super.key,
      required this.controller,
      required this.label,
      this.fieldKey = 'airport',
      this.airports,
      this.onChanged});
  final TextEditingController controller;
  final String label;
  final String fieldKey;

  /// The list to search; the bundled one when null.
  final List<Airport>? airports;
  final VoidCallback? onChanged;

  @override
  State<AirportField> createState() => _AirportFieldState();
}

class _AirportFieldState extends State<AirportField> {
  List<Airport> _all = const [];
  bool _open = false;

  @override
  void initState() {
    super.initState();
    if (widget.airports != null) {
      _all = widget.airports!;
    } else {
      loadAirports().then((a) {
        if (mounted) setState(() => _all = a);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final typed = widget.controller.text;
    final matches =
        _open ? matchingAirports(_all, typed, max: 6) : const <Airport>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: ValueKey(widget.fieldKey),
          controller: widget.controller,
          onChanged: (_) {
            setState(() => _open = true);
            widget.onChanged?.call();
          },
          decoration: InputDecoration(
              labelText: widget.label,
              isDense: true,
              hintText: 'City or code',
              errorText: airportProblem(_all, typed)),
        ),
        for (final a in matches)
          InkWell(
            key: ValueKey('${widget.fieldKey}-${a.code}'),
            onTap: () {
              setState(() {
                widget.controller.text = '${a.city} (${a.code})';
                _open = false;
              });
              widget.onChanged?.call();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Row(children: [
                SizedBox(
                    width: 44,
                    child: Text(a.code,
                        style: AppType.body(color: cc.textPrimary)
                            .copyWith(fontWeight: FontWeight.w700))),
                Expanded(
                  child: Text('${a.city}, ${a.country}',
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(color: cc.textSecondary)),
                ),
              ]),
            ),
          ),
      ],
    );
  }
}
