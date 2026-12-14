/// The agent of a B2B quotation, chosen from Agent Management. What is
/// kept is the agent account's id; the name is shown, never typed.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/quotation_agents.dart';
import 'new_agent_dialog.dart';

class QuotationAgentPicker extends StatefulWidget {
  const QuotationAgentPicker(
      {super.key,
      required this.agentId,
      required this.agentName,
      required this.agentCode,
      required this.onPicked,
      required this.onCleared,
      this.loadAgents = fetchQuotationAgents});

  /// '' when no account is chosen. [agentName] with no id is an agency
  /// typed on an older quotation.
  final String agentId, agentName, agentCode;
  final ValueChanged<QuotationAgent> onPicked;
  final VoidCallback onCleared;
  final Future<List<QuotationAgent>> Function() loadAgents;

  @override
  State<QuotationAgentPicker> createState() => _AgentPickerState();
}

class _AgentPickerState extends State<QuotationAgentPicker> {
  List<QuotationAgent>? _agents;
  String _error = '';
  String _typed = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = '');
    try {
      final agents = await widget.loadAgents();
      if (mounted) setState(() => _agents = agents);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'The agent accounts could not be loaded. '
            '${e is StateError ? e.message : ''}'.trim());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final agents = _agents;
    final chosen = widget.agentId.isEmpty
        ? null
        : agents?.where((a) => a.id == widget.agentId).firstOrNull;
    if (widget.agentId.isNotEmpty) {
      return Container(
        key: const ValueKey('quotation-agent-chosen'),
        padding: const EdgeInsets.all(AppSpace.smd),
        decoration: BoxDecoration(
            color: cc.mist,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.line)),
        child: Row(children: [
          Icon(Icons.storefront_outlined, size: 20, color: cc.ink700),
          const SizedBox(width: AppSpace.smd),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(chosen?.name ?? widget.agentName,
                  style: AppType.body(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700)),
              Text(
                  [
                    'Agent account',
                    if ((chosen?.identity ?? widget.agentCode).isNotEmpty)
                      chosen?.identity ?? widget.agentCode,
                    if (chosen != null && chosen.history.isNotEmpty)
                      chosen.history,
                    if (agents != null && chosen == null)
                      'no longer in Agent Management: choose again',
                  ].join('  ·  '),
                  style: AppType.bodySmall(
                      color: agents != null && chosen == null
                          ? cc.error
                          : cc.textTertiary)),
            ]),
          ),
          TextButton(
              key: const ValueKey('quotation-agent-change'),
              onPressed: widget.onCleared,
              child: const Text('Change')),
        ]),
      );
    }
    if (_error.isNotEmpty) {
      return Row(children: [
        Expanded(
            child: Text(_error, style: AppType.bodySmall(color: cc.error))),
        TextButton(onPressed: _load, child: const Text('Try again')),
      ]);
    }
    if (agents == null) {
      return Text('Loading agent accounts…',
          style: AppType.bodySmall(color: cc.textTertiary));
    }
    void made(QuotationAgent a) {
      setState(() => _agents = [...agents, a]);
      widget.onPicked(a);
    }

    if (agents.isEmpty) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('There is no agent account yet.',
            style: AppType.bodySmall(color: cc.textSecondary)),
        NewAgentButton(typed: '', onMade: made),
      ]);
    }
    final q = _typed.trim().toLowerCase();
    final matches = [
      for (final a in agents)
        if ('${a.name} ${a.code} ${a.company} ${a.city} ${a.phone}'
            .toLowerCase()
            .contains(q))
          a,
    ].take(8).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        key: const ValueKey('quotation-agent-search'),
        onChanged: (v) => setState(() => _typed = v),
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search, size: 18),
          hintText: 'Search ${agents.length} agent accounts by name, code, '
              'phone or city',
        ),
      ),
      if (widget.agentName.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
              'This quotation was saved with the typed agency '
              '"${widget.agentName}". Choose its account to link it.',
              style: AppType.bodySmall(color: cc.textTertiary)),
        ),
      const SizedBox(height: 6),
      if (_typed.trim().isNotEmpty && matches.isEmpty)
        Text('No agent account matches "$_typed".',
            style: AppType.bodySmall(color: cc.textTertiary)),
      for (final a in _typed.trim().isEmpty ? agents.take(6) : matches)
        InkWell(
          key: ValueKey('quotation-agent-${a.id}'),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          onTap: () => widget.onPicked(a),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            child: Row(children: [
              Icon(Icons.storefront_outlined, size: 16, color: cc.ink700),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                  child: Text(a.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body(color: cc.textPrimary)
                          .copyWith(fontWeight: FontWeight.w600))),
              Text(
                  [
                    if (a.identity.isNotEmpty) a.identity,
                    if (a.phone.isNotEmpty) a.phone,
                  ].join('  ·  '),
                  style: AppType.bodySmall(color: cc.textTertiary)),
            ]),
          ),
        ),
      NewAgentButton(typed: _typed, onMade: made),
      if (_typed.trim().isEmpty && agents.length > 6)
        Text('Type to search all ${agents.length}.',
            style: AppType.bodySmall(color: cc.textTertiary)),
    ]);
  }
}
