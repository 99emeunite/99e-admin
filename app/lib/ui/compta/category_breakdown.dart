import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../messages.dart';
import 'entries.dart';

/// What one category has of the expenses or of the income, [total] cents in all.
typedef CategoryShare = ({String name, int amount, int total});

/// The largest first.
List<CategoryShare> categoryShares(
  SectionBooks books,
  Iterable<Entry> entries,
  CategoryKind kind,
) {
  final amounts = <int?, int>{};
  for (final e in entries) {
    if (e.kind != kind) continue;
    for (final l in e.fields.categories) {
      amounts[l.categoryId] = (amounts[l.categoryId] ?? 0) + l.amount;
    }
  }
  final total = amounts.values.fold(0, (sum, a) => sum + a);
  return [
    for (final MapEntry(:key, :value) in amounts.entries)
      (name: categoryName(books, key), amount: value, total: total),
  ]..sort((a, b) {
    final byAmount = b.amount.compareTo(a.amount);
    return byAmount != 0 ? byAmount : a.name.compareTo(b.name);
  });
}

/// « 42 % ».
String percentText(CategoryShare share) {
  final percent = (share.amount / share.total * 100).round();
  // A few euros of a camp's thousands round to nothing, which is not what they are.
  return percent == 0 ? '<\u00a01\u00a0%' : '$percent\u00a0%';
}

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
    final shares = categoryShares(books, entries, kind);
    if (shares.isEmpty) return [];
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
      for (final s in shares) _CategoryShareBar(s),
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

class _CategoryShareBar extends StatelessWidget {
  const _CategoryShareBar(this.share);

  final CategoryShare share;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: Text(share.name)),
              const SizedBox(width: 8),
              Text(euros(share.amount), style: theme.textTheme.titleSmall),
              SizedBox(
                width: 52,
                child: Text(
                  percentText(share),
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
              widthFactor: share.amount / share.total,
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
