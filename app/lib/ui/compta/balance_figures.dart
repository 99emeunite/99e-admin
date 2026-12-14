import 'package:flutter/material.dart';

import '../messages.dart';

/// A section's income, expenses and balance of a scout year, in cents.
class BalanceFigures extends StatelessWidget {
  const BalanceFigures({
    super.key,
    required this.income,
    required this.expenses,
  });

  final int income;
  final int expenses;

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
    final balance = income - expenses;
    return Row(
      children: [
        _figure(context, 'Recettes', income),
        _figure(context, 'Dépenses', expenses),
        _figure(
          context,
          'Solde',
          balance,
          color: balance < 0 ? Theme.of(context).colorScheme.error : null,
        ),
      ],
    );
  }
}
