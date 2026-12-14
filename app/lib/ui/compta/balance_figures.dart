import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../messages.dart';

/// Amounts in cents side by side, each under its label; one marked [negativeShown] is in the error
/// colour when below zero.
class Figures extends StatelessWidget {
  const Figures(this.figures, {super.key});

  final List<({String label, int cents, bool negativeShown})> figures;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        for (final f in figures)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(f.label, style: theme.textTheme.bodySmall),
                Text(
                  euros(f.cents),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: f.negativeShown && f.cents < 0
                        ? theme.colorScheme.error
                        : null,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A section's or an activity's income, expenses and balance of a scout year, in cents.
class BalanceFigures extends StatelessWidget {
  const BalanceFigures(this.balance, {super.key});

  final Balance balance;

  @override
  Widget build(BuildContext context) {
    final (:income, :expenses) = balance;
    return Figures([
      (label: 'Recettes', cents: income, negativeShown: false),
      (label: 'Dépenses', cents: expenses, negativeShown: false),
      (label: 'Solde', cents: income - expenses, negativeShown: true),
    ]);
  }
}
