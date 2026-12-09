/// The saved drivers (design 1.6, 5.4.3): the owner's list that staff
/// pick from when they assign a trip, and the form that adds or edits
/// one driver.
///
/// Only an owner login sees `Manage drivers` (C7); the rules refuse
/// anyone else's write, and such a refusal reads `Only the owner can
/// change the saved drivers.` (S21). Every change is one transaction
/// that reads the list first (3.9.4).
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../widgets/admin_ui.dart';
import 'ops_model.dart';
import 'ops_press.dart';
import 'ops_sources.dart';
import 'ops_time.dart';
import 'ops_writer.dart';

/// The words of a refused saved-drivers write (S21): the
/// `bookings.update` sentence would name the wrong permission here.
const kDriversDeniedText = 'Only the owner can change the saved drivers.';

/// Runs one change to the saved drivers with the board's feedback.
Future<bool> _pressDrivers(
        BuildContext context, OpsWriter writer, DriversEdit edit) =>
    runBoardPress(
      context,
      () => writer.editDrivers(edit),
      success: 'Driver list saved',
      denied: kDriversDeniedText,
    );

/// Opens the saved drivers list (owners only; ideal width 560).
Future<void> showManageDriversDialog(BuildContext context) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ManageDriversDialog(),
    );

/// The saved drivers: each with an active switch, edit and delete, and
/// `Add a driver` under them.
class ManageDriversDialog extends ConsumerWidget {
  const ManageDriversDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drivers =
        ref.watch(transportDriversProvider).value ?? const <SavedDriver>[];
    return AlertDialog(
      title: const Text('Saved drivers'),
      content: SizedBox(
        width: dialogWidth(context, 560),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Staff pick from this list when they assign a trip. Only the '
                'owner can change it.',
                style: AppType.bodySmall(),
              ),
              const SizedBox(height: AppSpace.smd),
              if (drivers.isEmpty)
                Text('No saved drivers yet.',
                    style: AppType.bodySmall(color: cc.textTertiary))
              else
                for (final d in drivers) _row(context, ref, d, drivers),
              const SizedBox(height: AppSpace.smd),
              OutlinedButton.icon(
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Add a driver'),
                onPressed: () => showDriverFormDialog(context, drivers: drivers),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, WidgetRef ref, SavedDriver d,
      List<SavedDriver> all) {
    final writer = ref.read(opsWriterProvider);
    return Padding(
      key: ValueKey('saved-driver-${d.id}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: d.name,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (!d.active)
                      TextSpan(
                          text: ' · inactive',
                          style: TextStyle(color: cc.textTertiary)),
                  ]),
                  style: AppType.bodySmall(color: cc.textPrimary),
                ),
                Text(
                  [d.phone, if (d.vehicle.isNotEmpty) d.vehicle].join(' · '),
                  style: AppType.bodySmall(color: cc.textTertiary)
                      .copyWith(fontSize: 12.5),
                ),
              ],
            ),
          ),
          Semantics(
            label: 'Active, ${d.name}',
            child: Switch(
              value: d.active,
              onChanged: (v) =>
                  _pressDrivers(context, writer, SetDriverActive(d.id, v)),
            ),
          ),
          IconButton(
            tooltip: 'Edit ${d.name}',
            icon: const Icon(Icons.edit_outlined, size: 18),
            onPressed: () =>
                showDriverFormDialog(context, drivers: all, editing: d),
          ),
          IconButton(
            tooltip: 'Delete ${d.name}',
            icon: const Icon(Icons.delete_outline, size: 18),
            onPressed: () async {
              final ok = await confirmDialog(
                context,
                title: 'Delete ${d.name}?',
                message: 'Trips already assigned keep the name and phone they '
                    'were given.',
                confirmLabel: 'Delete',
              );
              if (!ok || !context.mounted) return;
              await _pressDrivers(context, writer, DeleteDriver(d.id));
            },
          ),
        ],
      ),
    );
  }
}

/// Opens the driver form: `Add a driver`, or `Edit <name>` for
/// [editing]. [drivers] is the list as shown, for the duplicate check.
Future<void> showDriverFormDialog(BuildContext context,
        {required List<SavedDriver> drivers, SavedDriver? editing}) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DriverFormDialog(drivers: drivers, editing: editing),
    );

/// One saved driver's name, phone and usual vehicle.
class DriverFormDialog extends ConsumerStatefulWidget {
  const DriverFormDialog({super.key, required this.drivers, this.editing});

  final List<SavedDriver> drivers;
  final SavedDriver? editing;

  @override
  ConsumerState<DriverFormDialog> createState() => _DriverFormDialogState();
}

class _DriverFormDialogState extends ConsumerState<DriverFormDialog> {
  late final _name = TextEditingController(text: widget.editing?.name ?? '');
  late final _phone =
      TextEditingController(text: widget.editing?.phone ?? '');
  late final _vehicle =
      TextEditingController(text: widget.editing?.vehicle ?? '');
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _vehicle.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final vehicle = _vehicle.text.trim();
    final editing = widget.editing;
    String? error;
    if (!isDriverName(name)) {
      error = "Write the driver's name.";
    } else if (!hasDriverPhone(phone)) {
      error = 'Write a phone number with at least 7 digits.';
    } else if (widget.drivers.any((d) =>
        d.id != editing?.id &&
        normName(d.name) == normName(name) &&
        phoneDigits(d.phone) == phoneDigits(phone))) {
      error = 'A driver with this name and phone is already saved.';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final DriversEdit edit = editing == null
        ? AddDriver(
            SavedDriver(id: '', name: name, phone: phone, vehicle: vehicle))
        : UpdateDriver(
            editing.copyWith(name: name, phone: phone, vehicle: vehicle));
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await _pressDrivers(context, ref.read(opsWriterProvider), edit);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.editing;
    void clear(String _) {
      if (_error != null) setState(() => _error = null);
    }

    return AlertDialog(
      title: Text(editing == null ? 'Add a driver' : 'Edit ${editing.name}'),
      content: SizedBox(
        width: dialogWidth(context, 440),
        // Scrolls when a phone's keyboard leaves it less room than it
        // needs, as the other driver dialogs do.
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Name *'),
                onChanged: clear,
              ),
              const SizedBox(height: AppSpace.sm),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-() ]')),
                ],
                decoration: const InputDecoration(labelText: 'Phone *'),
                onChanged: clear,
              ),
              const SizedBox(height: AppSpace.sm),
              TextField(
                controller: _vehicle,
                decoration: const InputDecoration(labelText: 'Usual vehicle'),
                onChanged: clear,
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpace.xs),
                Text(_error!, style: AppType.bodySmall(color: cc.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Go back'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save driver'),
        ),
      ],
    );
  }
}
