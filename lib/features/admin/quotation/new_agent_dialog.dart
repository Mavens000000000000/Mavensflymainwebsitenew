/// Opens a new travel agent account from where the agent is chosen.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/quotation_agents.dart';

typedef AgentCreate = Future<QuotationAgent> Function(
    {required String name,
    String phone,
    String email,
    String city,
    String company});

/// The new account, or null when the form was closed.
Future<QuotationAgent?> showNewAgentDialog(BuildContext context,
        {String prefillName = '',
        bool customer = false,
        AgentCreate? create}) =>
    showDialog<QuotationAgent>(
        context: context,
        builder: (_) => _NewAgentDialog(
            prefillName,
            create ??
                (customer ? createQuickCustomer : createQuotationAgent),
            customer));

class _NewAgentDialog extends StatefulWidget {
  const _NewAgentDialog(this.prefillName, this.create, this.customer);
  final bool customer;
  final String prefillName;
  final AgentCreate create;

  @override
  State<_NewAgentDialog> createState() => _State();
}

class _State extends State<_NewAgentDialog> {
  late final _name = TextEditingController(text: widget.prefillName);
  final _company = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _city = TextEditingController();
  bool _saving = false;
  String _error = '';

  @override
  void dispose() {
    for (final c in [_name, _company, _phone, _email, _city]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().length < 2) {
      setState(() => _error =
          "Write the ${widget.customer ? 'customer' : 'agent'}'s name.");
      return;
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final agent = await widget.create(
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          email: _email.text.trim(),
          city: _city.text.trim(),
          company: _company.text.trim());
      if (mounted) Navigator.pop(context, agent);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e is StateError ? e.message : 'The account was not opened.';
      });
    }
  }

  Widget _box(String label, TextEditingController c, String key,
          {TextInputType? type}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.smd),
        child: TextField(
            key: ValueKey('new-agent-$key'),
            controller: c,
            keyboardType: type,
            decoration: InputDecoration(labelText: label)),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.customer
            ? 'New customer account'
            : 'New travel agent account'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _box(widget.customer ? 'Customer name *' : 'Agent name *',
                  _name, 'name'),
              _box(widget.customer ? 'CNIC / passport no.' : 'Agency / company',
                  _company, 'company'),
              _box('Phone / WhatsApp', _phone, 'phone',
                  type: TextInputType.phone),
              _box('Email', _email, 'email',
                  type: TextInputType.emailAddress),
              _box('City', _city, 'city'),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                    'The account opens with a zero balance. Accounts sets '
                    'any opening balance.',
                    style: AppType.bodySmall(color: cc.textSecondary)),
              ),
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(_error,
                        key: const ValueKey('new-agent-error'),
                        style: AppType.bodySmall(color: cc.error)),
                  ),
                ),
            ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              key: const ValueKey('new-agent-save'),
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Opening…' : 'Open account')),
        ],
      );
}

/// The "+ New agent account" button shown under an agent search.
class NewAgentButton extends StatelessWidget {
  const NewAgentButton(
      {super.key,
      required this.typed,
      required this.onMade,
      this.customer = false});
  final bool customer;
  final String typed;
  final ValueChanged<QuotationAgent> onMade;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: ValueKey(customer ? 'new-customer-open' : 'new-agent-open'),
          icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
          label: Text(typed.trim().length >= 2
              ? 'New ${customer ? 'customer' : 'agent'} account for '
                  '"${typed.trim()}"'
              : 'New ${customer ? 'customer' : 'agent'} account'),
          onPressed: () async {
            final a =
                await showNewAgentDialog(context,
                    prefillName: typed.trim(), customer: customer);
            if (a != null) onMade(a);
          },
        ),
      );
}
