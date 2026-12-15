import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../messages.dart';
import 'entries.dart';

/// How [entries] of [books] split among the categories, their expenses and their income apart: a
/// line for each category, the largest first, with its amount, its share and a bar as long as it.
class CategoryBreakdown extends StatelessWidget {
  const CategoryBreakdown({
    super.key,
    required this.books,
    required this.entries,
  });

  final SectionBooks books;
  final Iterable<Entry> entries;

  List<Widget> _kind(BuildContext context, CategoryKind kind, String title) {
    final amounts = <int?, int>{};
    for (final e in entries) {
      if (e.kind != kind) continue;
      for (final l in e.fields.categories) {
        amounts[l.categoryId] = (amounts[l.categoryId] ?? 0) + l.amount;
      }
    }
    if (amounts.isEmpty) return [];
    final total = amounts.values.fold(0, (sum, a) => sum + a);
    final parts =
        [
          for (final MapEntry(:key, :value) in amounts.entries)
            (name: categoryName(books, key), amount: value),
        ]..sort((a, b) {
          final byAmount = b.amount.compareTo(a.amount);
          return byAmount != 0 ? byAmount : a.name.compareTo(b.name);
        });
    final theme = Theme.of(context);
    return [
      Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 4),
        child: Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.secondary,
          ),
        ),
      ),
      for (final p in parts)
        _CategoryShare(name: p.name, amount: p.amount, total: total),
    ];
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ..._kind(context, CategoryKind.expense, 'Dépenses par catégorie'),
      ..._kind(context, CategoryKind.income, 'Recettes par catégorie'),
    ],
  );
}

class _CategoryShare extends StatelessWidget {
  const _CategoryShare({
    required this.name,
    required this.amount,
    required this.total,
  });

  final String name;
  final int amount;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final share = amount / total;
    final percent = (share * 100).round();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: Text(name)),
              const SizedBox(width: 8),
              Text(euros(amount), style: theme.textTheme.titleSmall),
              SizedBox(
                width: 52,
                child: Text(
                  // A few euros of a camp's thousands round to nothing, which is not what they are.
                  percent == 0 ? '<\u00a01\u00a0%' : '$percent\u00a0%',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Container(
            height: 8,
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(4),
            ),
            child: FractionallySizedBox(
              widthFactor: share,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondary,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
