/// A sale to a customer goes to the account with his telephone, else to
/// the one with his name ([partyOfSale]): the invoice has no place for a
/// customer's account. Where two accounts share a name or a telephone,
/// that is not always the one the box of the form names — so a person is
/// asked first.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/finance_providers.dart' show partiesProvider;
import '../../../data/invoice_allocation.dart' show partyOfSale;
import '../../../data/models/finance_models.dart' show Party;

/// Every account of the ledger; [known] for a login that may not read
/// them, or while they do not come.
Future<List<Party>> accountsForSale(
    ProviderContainer container, List<Party> known) async {
  final answer = Completer<List<Party>>();
  final asked = container.listen(partiesProvider, (_, now) {
    if (answer.isCompleted) return;
    if (now.hasValue) {
      answer.complete(now.requireValue);
    } else if (now.hasError) {
      answer.complete(const []);
    }
  }, fireImmediately: true);
  final all = await answer.future
      .timeout(const Duration(seconds: 5), onTimeout: () => const []);
  asked.close();
  return all.isEmpty ? known : all;
}

/// True when a sale to [name] with [phone] may be saved: it goes to the
/// [chosen] account, or opens a new one when none was chosen — or it goes
/// to another account of [parties], and the person has read which one and
/// said yes.
Future<bool> saleAccountIsRight(BuildContext context,
    {required List<Party> parties,
    required Party? chosen,
    required String name,
    required String phone}) async {
  final to = partyOfSale(parties, name: name, phone: phone);
  if (to == null || to.id == chosen?.id) return true;
  String say(Party p) => [
        p.code.isEmpty ? '' : p.code,
        p.name,
        p.code.isEmpty ? p.phone : '',
      ].where((x) => x.isNotEmpty).join(' · ');
  final by = Party.normalisePhone(phone).isNotEmpty &&
          to.phoneKey == Party.normalisePhone(phone)
      ? 'phone number'
      : 'name';
  final goes = 'The sale will be posted to ${say(to)}'
      '${to.type == 'vendor' ? ' (a vendor)' : ''}'
      '${to.enabled ? '' : ' (disabled)'}';
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const ValueKey('sale-account'),
          title: Text(chosen == null
              ? 'This name has an account already'
              : 'This sale goes to another account'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Text(
                  chosen == null
                      ? '$goes.\n\nFor a new account, go back and write the '
                          'name in another way, for example with the city.'
                      : 'You chose ${say(chosen)}. $goes, because it has the '
                          'same $by.\n\nTo keep them apart, '
                          '${chosen.code.isEmpty ? 'the account you chose' : chosen.code} '
                          'needs a phone number of its own. Accounts can add '
                          'it.',
                  key: const ValueKey('sale-account-why')),
            ),
          ),
          actions: [
            TextButton(
              key: const ValueKey('sale-account-save'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                  to.code.isEmpty ? 'Post it there' : 'Post to ${to.code}'),
            ),
            FilledButton(
              key: const ValueKey('sale-account-back'),
              autofocus: true,
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Go back'),
            ),
          ],
        ),
      ) ??
      false;
}
