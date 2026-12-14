import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../messages.dart';

/// A section's or an activity's income, expenses and balance of a scout year, in cents.
class BalanceFigures extends StatelessWidget {
  const BalanceFigures(this.balance, {super.key});

  final Balance balance;

  Widget _figure(
    BuildContext context,
    String label,
    int cents, {
    Color? color,
  }) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Text(
          euros(cents),
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(color: color),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final (:income, :expenses) = balance;
    final solde = income - expenses;
    return Row(
      children: [
        _figure(context, 'Recettes', income),
        _figure(context, 'Dépenses', expenses),
        _figure(
          context,
          'Solde',
          solde,
          color: solde < 0 ? Theme.of(context).colorScheme.error : null,
        ),
      ],
    );
  }
}
