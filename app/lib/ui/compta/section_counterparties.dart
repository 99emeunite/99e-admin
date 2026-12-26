import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/search.dart';
import '../icons.dart';
import '../members/section_screen.dart';
import '../messages.dart';
import '../scope.dart';
import 'balance_figures.dart';
import 'reminder_dialog.dart';

String _tally(Tally t, CategoryKind kind) => switch (kind) {
  CategoryKind.income =>
    '${t.count} ${t.count == 1 ? 'recette' : 'recettes'} · ${euros(t.repaid)} reçus sur ${euros(t.total)}',
  CategoryKind.expense =>
    '${t.count} ${t.count == 1 ? 'dépense' : 'dépenses'} · ${euros(t.repaid)} payés sur ${euros(t.total)}',
};

/// Who owes a section income of a scout year, advanced it expenses or invoiced it, once each whether they owe
/// it, are owed or both, the most outstanding first: what they still owe less what they are owed,
/// which a treasurer sends them from here, and their page.
class SectionCounterparties extends StatefulWidget {
  const SectionCounterparties({super.key, required this.books});

  final SectionBooks books;

  @override
  State<SectionCounterparties> createState() => _SectionCounterpartiesState();
}

class _SectionCounterpartiesState extends State<SectionCounterparties> {
  var _query = '';

  Future<void> _remind(PartyBalance b) async {
    final books = widget.books;
    final messenger = ScaffoldMessenger.of(context);
    final Reminder reminder;
    try {
      reminder = await context.readApp.reminder(
        books.section.id,
        books.year.id,
        b.partyId,
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
      return;
    }
    if (!mounted) return;
    if (!reminder.mail || reminder.preview == null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            reminder.mail
                ? 'Tout est réglé avec ${b.name} : aucun récapitulatif à envoyer.'
                : 'Ce serveur n’envoie pas d’e-mails.',
          ),
        ),
      );
      return;
    }
    await remind(context, books, b.partyId, b.name, reminder);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final books = widget.books;
    final all = partyBalancesOf(books.entries);
    int owing(PartyBalance b) =>
        remainingOf(b.income) + remainingOf(b.expenses);
    final shown =
        [
          for (final b in all)
            if (matches(
              [b.name, ...?books.totems[b.personId]].join(' '),
              _query,
            ))
              b,
        ]..sort((a, b) {
          final byOwing = owing(b).compareTo(owing(a));
          return byOwing != 0
              ? byOwing
              : a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
    final (:due, :toRepay) = outstandingOf(books.entries);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Figures([
          (label: 'À recevoir', cents: due, negativeShown: false),
          (label: 'Non payé', cents: toRepay, negativeShown: false),
        ]),
        if (all.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'Aucune recette due ni dépense due à un tiers en ${books.year.label}.',
            ),
          )
        else ...[
          const SizedBox(height: 16),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Rechercher un tiers',
              prefixIcon: DuoIcon(DuoIcons.magnifyingGlass),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          if (shown.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('Aucun tiers ne correspond à cette recherche.'),
            ),
        ],
        for (final b in shown)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const DuoIcon(DuoIcons.user),
            title: NameWithTotem(b.name, books.totems[b.personId]?.join(' · ')),
            subtitle: Text(
              [
                if (b.income.count > 0) _tally(b.income, CategoryKind.income),
                if (b.expenses.count > 0)
                  _tally(b.expenses, CategoryKind.expense),
              ].join('\n'),
            ),
            isThreeLine: b.income.count > 0 && b.expenses.count > 0,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  owing(b) == 0
                      ? 'Réglé'
                      : euros(remainingOf(b.income) - remainingOf(b.expenses)),
                  style: theme.textTheme.titleSmall,
                ),
                if (books.canWrite && owing(b) > 0)
                  IconButton(
                    tooltip: 'Envoyer un récapitulatif',
                    icon: const DuoIcon(DuoIcons.paperPlaneTilt),
                    onPressed: () => _remind(b),
                  ),
                const Icon(LineIcons.caretRight),
              ],
            ),
            onTap: () => context.push(
              '/compta/sections/${books.section.id}/years/${books.year.id}/counterparties/${b.partyId}',
            ),
          ),
      ],
    );
  }
}
