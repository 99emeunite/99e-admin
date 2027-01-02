import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import 'activity_dialog.dart';
import 'activity_order_dialog.dart';

/// A section's activities of a scout year, each with its income, expenses and balance (and its actual
/// one while some is due or to repay), which open on their page; its treasurers add its own, the unit
/// staff the common ones, and order them all, here as in the PDF.
class SectionActivities extends StatelessWidget {
  const SectionActivities({
    super.key,
    required this.books,
    required this.onChanged,
  });

  final SectionBooks books;
  final Future<void> Function() onChanged;

  Future<void> _add(BuildContext context) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ActivityDialog(
        title: 'Nouvelle activité de ${books.section.name}',
        year: books.year,
        save: (name, _) =>
            app.addActivity(books.section.id, books.year.id, name),
      ),
    );
    if (saved == true) await onChanged();
  }

  Future<void> _order(BuildContext context) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ActivityOrderDialog(
        activities: books.activities,
        hint:
            'Glisse les activités de ${books.section.name} dans l’ordre voulu. L’export en PDF le suit aussi.',
        save: (ids) =>
            app.orderActivities(books.section.id, books.year.id, ids),
      ),
    );
    if (saved == true) await onChanged();
  }

  Widget _tile(BuildContext context, Activity activity) {
    final theme = Theme.of(context);
    final entries = books.entries.where(
      (e) => e.fields.activityId == activity.id,
    );
    final (:income, :expenses) = balanceOf(entries);
    final (:due, :toRepay) = outstandingOf(entries);
    final solde = income - expenses;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: AppIcon(
        activity.common ? AppIcons.circlesThree : AppIcons.calendarBlank,
      ),
      title: Text(activity.name),
      subtitle: Text(
        [
          if (activity.closedIn(books.section.id)) 'Clôturée',
          '+${euros(income)} · −${euros(expenses)}',
          if (due != 0 || toRepay != 0)
            'Bilan actuel : ${euros(solde - due + toRepay)}, espéré : ${euros(solde)}',
        ].join('\n'),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            euros(solde),
            style: theme.textTheme.titleSmall?.copyWith(
              color: solde < 0 ? theme.colorScheme.error : null,
            ),
          ),
          const Icon(LineIcons.caretRight),
        ],
      ),
      onTap: () => context.push(
        '/compta/sections/${books.section.id}/years/${books.year.id}/activities/${activity.id}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = books.activities.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  switch (count) {
                    0 => 'Aucune activité',
                    1 => '1 activité',
                    _ => '$count activités',
                  },
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.secondary,
                  ),
                ),
              ),
              if (books.canWrite && count > 1)
                TextButton(
                  onPressed: () => _order(context),
                  child: const Text('Réordonner'),
                ),
            ],
          ),
        ),
        for (final a in books.activities) _tile(context, a),
        if (books.canWrite)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(LineIcons.plus),
              label: Text('Ajouter une activité à ${books.section.name}'),
              onPressed: () => _add(context),
            ),
          ),
      ],
    );
  }
}
