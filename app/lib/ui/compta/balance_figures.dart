import 'package:flutter/material.dart';

import '../messages.dart';

/// A section's expenses, income and balance of a scout year, in cents.
class BalanceFigures extends StatelessWidget {
  const BalanceFigures({
    super.key,
    required this.income,
    required this.expenses,
  });

  final int income;
  final int expenses;

  Widget _figure(BuildContext context, String label, int cents) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Text(euros(cents), style: Theme.of(context).textTheme.titleMedium),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Row(
    children: [
      _figure(context, 'Dépenses', expenses),
      _figure(context, 'Recettes', income),
      _figure(context, 'Solde', income - expenses),
    ],
  );
}
