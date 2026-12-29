import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../compta/activity_dialog.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
import 'sell.dart';

/// What the section sold in a scout year, the sales paid or on credit in it: their total, by
/// article, and each of them, those waiting to become incomes first, which its treasurers validate.
class ResultsTab extends StatefulWidget {
  const ResultsTab({super.key, required this.shop, required this.onChanged});

  final Shop shop;
  final Future<void> Function() onChanged;

  @override
  State<ResultsTab> createState() => _ResultsTabState();
}

class _ResultsTabState extends State<ResultsTab> {
  late int? _yearId = widget.shop.years.where((y) => y.current).firstOrNull?.id;

  /// Among the sales to validate, those chosen; all of them until the treasurer unchecks one.
  final _unchecked = <int>{};

  Future<void> _validate(ScoutYear year, List<Sale> sales) async {
    final validated = await showDialog<bool>(
      context: context,
      builder: (_) =>
          ValidateDialog(shop: widget.shop, year: year, sales: sales),
    );
    if (validated == true) setState(_unchecked.clear);
    // An activity may have been added, even when no sale was validated.
    await widget.onChanged();
  }

  Future<void> _cancel(Sale sale) async {
    if (!await confirm(
      context,
      title: 'Supprimer la vente ${sale.number} ?',
      message:
          'Elle disparaîtra des ventes de la section, sans devenir une recette.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.cancelSale(sale);
    } catch (e) {
      if (mounted) showError(context, e);
    }
    await widget.onChanged();
  }

  Widget _sale(Sale s, {Widget? leading, Widget? trailing}) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: leading,
      title: Text(s.lines.map(lineText).join(', ')),
      subtitle: Text(
        [
          frDate(s.date),
          'Vente ${s.number}',
          ?s.seller,
          if (s.debtor case final debtor?)
            'À crédit : $debtor'
          else
            s.bankAccountId == null ? 'Espèces' : 'Virement',
          if (s.inBooks) 'Dans la comptabilité',
          if (s.waiting) 'En attente d’envoi',
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(euros(s.amount), style: theme.textTheme.titleSmall),
          ?trailing,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shop = widget.shop;
    final year = shop.years.where((y) => y.id == _yearId).firstOrNull;
    final sales = [
      for (final s in shop.sales)
        if (s.over && scoutYearOf(s.date) == year?.startYear) s,
    ];
    final waiting = [
      for (final s in sales)
        if (s.toValidate) s,
    ];
    final chosen = [
      for (final s in waiting)
        if (!_unchecked.contains(s.id)) s,
    ];
    final byArticle = <(String, int), int>{};
    for (final s in sales) {
      for (final l in s.lines) {
        byArticle.update(
          (l.name, l.price),
          (n) => n + l.quantity,
          ifAbsent: () => l.quantity,
        );
      }
    }
    final articles = byArticle.entries.toList()
      ..sort((a, b) => (b.key.$2 * b.value).compareTo(a.key.$2 * a.value));
    int total(Iterable<Sale> of) => of.fold(0, (sum, s) => sum + s.amount);
    int toValidate(Iterable<Sale> of) =>
        of.fold(0, (sum, s) => sum + s.amountToValidate);
    final cash = total(
      sales.where((s) => s.debtor == null && s.bankAccountId == null),
    );
    final credit = total(sales.where((s) => s.debtor != null));
    final apart = [
      if (cash > 0) '${euros(cash)} en espèces',
      if (credit > 0) '${euros(credit)} à crédit',
    ];
    return RefreshIndicator(
      onRefresh: widget.onChanged,
      child: PageBody(
        children: [
          if (year == null)
            const Text(
              'Aucune année scoute pour l’instant : un administrateur les ajoute dans Membres.',
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final y in shop.years)
                  ChoiceChip(
                    label: Text(y.label),
                    selected: y.id == year.id,
                    onSelected: (_) => setState(() => _yearId = y.id),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (sales.isEmpty)
              Text('Aucune vente payée ou à crédit en ${year.label}.')
            else ...[
              Text(euros(total(sales)), style: theme.textTheme.headlineMedium),
              Text(
                [
                  '${salesText(sales.length)} en ${year.label}',
                  if (apart.isNotEmpty) 'dont ${apart.join(' et ')}',
                ].join(', '),
              ),
              if (waiting.isNotEmpty)
                Text(
                  '${euros(toValidate(waiting))} à valider, pas encore dans la comptabilité',
                  style: TextStyle(color: theme.colorScheme.secondary),
                ),
              const SizedBox(height: 16),
              Text('Par article', style: theme.textTheme.titleSmall),
              for (final MapEntry(key: (name, price), value: quantity)
                  in articles)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const AppIcon(AppIcons.tag),
                  title: Text(name),
                  subtitle: Text('$quantity × ${euros(price)}'),
                  trailing: Text(
                    euros(quantity * price),
                    style: theme.textTheme.titleSmall,
                  ),
                ),
            ],
            if (waiting.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('À valider', style: theme.textTheme.titleSmall),
              Text(
                shop.canValidate
                    ? 'Chaque vente cochée devient une recette de la section par activité de ses articles, à sa date, sur le compte où elle a été payée ; à crédit, le membre la doit jusqu’à ce qu’un comptable note son paiement dans la Compta.'
                    : 'Un comptable de la section en fait des recettes de sa comptabilité.',
                style: theme.textTheme.bodySmall,
              ),
              for (final s in waiting)
                _sale(
                  s,
                  leading: shop.canValidate
                      ? Checkbox(
                          value: !_unchecked.contains(s.id),
                          onChanged: (on) => setState(
                            () => on!
                                ? _unchecked.remove(s.id)
                                : _unchecked.add(s.id),
                          ),
                        )
                      : null,
                  trailing: shop.canSell
                      ? IconButton(
                          tooltip: 'Supprimer la vente ${s.id}',
                          icon: const AppIcon(AppIcons.trash),
                          onPressed: () => _cancel(s),
                        )
                      : null,
                ),
              if (shop.canValidate)
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    icon: const Icon(LineIcons.check),
                    label: Text(
                      'Valider ${salesText(chosen.length)} · ${euros(toValidate(chosen))}',
                    ),
                    onPressed: chosen.isEmpty
                        ? null
                        : () => _validate(year, chosen),
                  ),
                ),
            ],
            if (sales.length > waiting.length) ...[
              const SizedBox(height: 16),
              Text('Validées', style: theme.textTheme.titleSmall),
              for (final s in sales)
                if (!s.toValidate) _sale(s),
            ],
          ],
        ],
      ),
    );
  }
}

// A dropdown cannot select null: 0 stands for « Autre », sent as null.
const _other = 0;

/// Makes each of [sales] incomes of the section, one per activity of [year]: its lines still to
/// validate go, by article, into the activity and the category chosen, at first the article's;
/// pops true once done.
class ValidateDialog extends StatefulWidget {
  const ValidateDialog({
    super.key,
    required this.shop,
    required this.year,
    required this.sales,
  });

  final Shop shop;
  final ScoutYear year;
  final List<Sale> sales;

  @override
  State<ValidateDialog> createState() => _ValidateDialogState();
}

class _ValidateDialogState extends State<ValidateDialog> {
  late final _activities = [
    for (final a in widget.shop.activities)
      if (a.yearId == widget.year.id && !a.closed) (id: a.id, name: a.name),
  ];

  /// The lines of one article that have the same activity and category by default, chosen at once.
  late final _groups = () {
    final groups =
        <({String name, int? activityId, int? categoryId}), List<SaleLine>>{};
    for (final s in widget.sales) {
      for (final l in s.lines) {
        if (l.entryId != null) continue;
        groups
            .putIfAbsent((
              name: l.name,
              activityId: l.activityId,
              categoryId: l.categoryId,
            ), () => [])
            .add(l);
      }
    }
    return groups.entries.toList();
  }();
  late final _activityIds = [
    for (final g in _groups)
      _activities.any((a) => a.id == g.key.activityId)
          ? g.key.activityId
          : _activities.length == 1
          ? _activities.single.id
          : null,
  ];
  late final _categoryIds = [
    for (final g in _groups) g.key.categoryId ?? _other,
  ];
  var _busy = false;
  String? _error;

  Future<void> _addActivity() async {
    final section = widget.shop.section;
    final year = widget.year;
    final app = context.readApp;
    await showDialog<bool>(
      context: context,
      builder: (_) => ActivityDialog(
        title: 'Nouvelle activité de ${section.name}',
        year: year,
        save: (name, _) async {
          final id = await app.addActivity(section.id, year.id, name);
          if (!mounted) return;
          setState(() {
            _activities.add((id: id, name: name));
            for (final (i, chosen) in _activityIds.indexed) {
              if (chosen == null) _activityIds[i] = id;
            }
          });
        },
      ),
    );
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.readApp.validateSales(widget.shop.section.id, {
        for (final (i, MapEntry(value: lines)) in _groups.indexed)
          for (final l in lines)
            l.id: (
              activityId: _activityIds[i]!,
              categoryId: _categoryIds[i] == _other ? null : _categoryIds[i],
            ),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final section = widget.shop.section;
    final n = widget.sales.length;
    final total = widget.sales.fold(0, (sum, s) => sum + s.amountToValidate);
    final onCredit = widget.sales.any((s) => s.debtor != null);
    return AlertDialog(
      title: Text('Valider ${salesText(n)}'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            n > 1
                ? '$n ventes de ${section.name}, ${euros(total)} en tout : chacune devient une recette par activité, à la date de la vente et sur le compte où elle a été payée.'
                : onCredit
                ? 'Une vente à crédit de ${section.name} de ${euros(total)} : elle devient une recette par activité, à sa date.'
                : 'Une vente de ${section.name} de ${euros(total)} : elle devient une recette par activité, à sa date et sur le compte où elle a été payée.',
          ),
          for (final s in widget.sales)
            if (s.debtor case final debtor?)
              Text(
                'Vente ${s.number} : $debtor doit ${euros(s.amountToValidate)}, jusqu’à ce que son paiement soit noté dans la Compta.',
              ),
          const SizedBox(height: 8),
          if (_activities.isEmpty)
            Text(
              '${section.name} n’a encore aucune activité ouverte en ${widget.year.label} : chaque recette est celle d’une activité.',
            )
          else
            Text(
              'Chaque article va dans l’activité et la catégorie choisies, d’office les siennes.',
              style: theme.textTheme.bodySmall,
            ),
          for (final (i, MapEntry(key: g, value: lines))
              in _groups.indexed) ...[
            const SizedBox(height: 16),
            Text(
              '${lines.fold(0, (sum, l) => sum + l.quantity)} × ${g.name} · ${euros(lines.fold(0, (sum, l) => sum + l.price * l.quantity))}',
              style: theme.textTheme.titleSmall,
            ),
            if (_activities.isNotEmpty)
              DropdownButtonFormField<int>(
                // Built again to select the activity just added.
                key: ValueKey((i, _activities.length)),
                initialValue: _activityIds[i],
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Activité'),
                items: [
                  for (final a in _activities)
                    DropdownMenuItem(value: a.id, child: Text(a.name)),
                ],
                onChanged: (id) => setState(() => _activityIds[i] = id),
              ),
            DropdownButtonFormField<int>(
              initialValue: _categoryIds[i],
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Catégorie'),
              items: [
                const DropdownMenuItem(value: _other, child: Text('Autre')),
                for (final c in widget.shop.categories)
                  DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: (id) => setState(() => _categoryIds[i] = id!),
            ),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(LineIcons.plus),
              label: const Text('Nouvelle activité'),
              onPressed: _busy ? null : _addActivity,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _busy || _activityIds.contains(null) ? null : _save,
          child: const Text('Valider'),
        ),
      ],
    );
  }
}
