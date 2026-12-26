import 'package:material_ui/material_ui.dart';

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

/// A section's or an activity's income, expenses and balance of a scout year, in cents. With
/// [outstanding] income or expenses, that balance is the one expected once every debtor has paid and
/// every creditor been repaid, beside the actual one.
class BalanceFigures extends StatelessWidget {
  const BalanceFigures(this.balance, {super.key, this.outstanding});

  final Balance balance;
  final Outstanding? outstanding;

  @override
  Widget build(BuildContext context) {
    final (:income, :expenses) = balance;
    final expected = income - expenses;
    final (:due, :toRepay) = outstanding ?? (due: 0, toRepay: 0);
    if (due == 0 && toRepay == 0) {
      return Figures([
        (label: 'Recettes', cents: income, negativeShown: false),
        (label: 'Dépenses', cents: expenses, negativeShown: false),
        (label: 'Solde', cents: expected, negativeShown: true),
      ]);
    }
    return Column(
      children: [
        Figures([
          (label: 'Recettes', cents: income, negativeShown: false),
          (label: 'Dépenses', cents: expenses, negativeShown: false),
          (label: 'Bilan espéré', cents: expected, negativeShown: true),
        ]),
        const SizedBox(height: 8),
        Figures([
          (label: 'À recevoir', cents: due, negativeShown: false),
          (label: 'Non payé', cents: toRepay, negativeShown: false),
          (
            label: 'Bilan actuel',
            cents: expected - due + toRepay,
            negativeShown: true,
          ),
        ]),
      ],
    );
  }
}
