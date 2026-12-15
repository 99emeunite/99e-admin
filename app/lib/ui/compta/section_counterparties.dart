import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';

/// What [balance]'s debtor still owes the section, or what it still owes their creditor.
int remainingOf(CounterpartyBalance balance) => balance.total - balance.repaid;

/// The debtors of a section's income of a scout year and the creditors of its expenses, each with
/// what they owe or are owed, which open on their page.
class SectionCounterparties extends StatelessWidget {
  const SectionCounterparties({super.key, required this.books});

  final SectionBooks books;

  Widget _group(BuildContext context, CategoryKind kind) {
    final theme = Theme.of(context);
    final income = kind == CategoryKind.income;
    final balances =
        counterpartyBalancesOf(books.entries.where((e) => e.kind == kind))
          ..sort((a, b) {
            final byRemaining = remainingOf(b).compareTo(remainingOf(a));
            return byRemaining != 0
                ? byRemaining
                : a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });
    final remaining = balances.fold(0, (sum, b) => sum + remainingOf(b));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(
            '${income ? 'Débiteurs' : 'Créditeurs'} · ${euros(remaining)} ${income ? 'à recevoir' : 'à rembourser'}',
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.secondary,
            ),
          ),
        ),
        if (balances.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              income
                  ? 'Aucune recette due par un débiteur en ${books.year.label}.'
                  : 'Aucune dépense avancée par un créditeur en ${books.year.label}.',
            ),
          ),
        for (final b in balances)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const DuoIcon(DuoIcons.user),
            title: Text(b.name),
            subtitle: Text(
              '${b.count} ${income ? (b.count == 1 ? 'recette' : 'recettes') : (b.count == 1 ? 'dépense' : 'dépenses')} · ${euros(b.repaid)} ${income ? 'reçus' : 'remboursés'} sur ${euros(b.total)}',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  remainingOf(b) == 0 ? 'Réglé' : euros(remainingOf(b)),
                  style: theme.textTheme.titleSmall,
                ),
                const Icon(LineIcons.caretRight),
              ],
            ),
            onTap: () => context.push(
              '/compta/sections/${books.section.id}/years/${books.year.id}/counterparties/${b.counterpartyId}',
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _group(context, CategoryKind.income),
      _group(context, CategoryKind.expense),
    ],
  );
}
