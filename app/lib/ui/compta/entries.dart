import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../scope.dart';
import 'entry_dialog.dart';

/// Lets a treasurer enter an expense or an income in [books], [activity]'s if given, or change or
/// delete [entry]; true once done.
Future<bool> editEntry(
  BuildContext context,
  SectionBooks books,
  CategoryKind kind, {
  Entry? entry,
  Activity? activity,
}) async {
  final app = context.readApp;
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => EntryDialog(
      kind: kind,
      entry: entry,
      activities: activity == null ? books.activities : [activity],
      categories: books.categories,
      bankAccounts: books.bankAccounts,
      counterparties: books.counterparties,
      members: books.members,
      save: (fields) => entry == null
          ? app.addEntry(books.section.id, kind, fields)
          : app.updateEntry(entry.id, fields),
      saveForMembers: entry == null && kind == CategoryKind.income
          ? (fields, personIds) =>
                app.addMemberIncomes(books.section.id, fields, personIds)
          : null,
      delete: entry == null ? null : () => app.deleteEntry(entry.id),
    ),
  );
  return saved == true;
}

/// A treasurer's buttons to enter an expense or an income, unless [enter] is null, and a deposit,
/// a withdrawal or a transfer, if [transfer] is given.
class EntryButtons extends StatelessWidget {
  const EntryButtons({super.key, required this.enter, this.transfer});

  final void Function(CategoryKind kind)? enter;
  final VoidCallback? transfer;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      if (enter case final enter?) ...[
        FilledButton.tonalIcon(
          icon: const Icon(Icons.remove),
          label: const Text('Nouvelle dépense'),
          onPressed: () => enter(CategoryKind.expense),
        ),
        FilledButton.tonalIcon(
          icon: const Icon(Icons.add),
          label: const Text('Nouvelle recette'),
          onPressed: () => enter(CategoryKind.income),
        ),
      ],
      if (transfer case final transfer?)
        FilledButton.tonalIcon(
          icon: const Icon(Icons.swap_horiz),
          label: const Text('Dépôt ou retrait'),
          onPressed: transfer,
        ),
    ],
  );
}

String _categoriesText(SectionBooks books, List<EntryLine> lines) {
  String name(int? id) => id == null
      ? 'Autre'
      : books.categories.firstWhere((c) => c.id == id).name;
  return lines.length == 1
      ? name(lines.single.categoryId)
      : lines
            .map((l) => '${name(l.categoryId)} ${euros(l.amount)}')
            .join(' · ');
}

/// « en espèces », « sur Compte courant ».
String _where(SectionBooks books, int? bankAccountId) => bankAccountId == null
    ? 'en espèces'
    : 'sur ${books.bankAccounts.firstWhere((a) => a.id == bankAccountId).name}';

/// « à rembourser », « remboursée le 05/12/2026 sur Compte courant ».
String _repayment(SectionBooks books, EntryFields f) => f.repaidOn == null
    ? 'à rembourser'
    : 'remboursée le ${frDate(f.repaidOn!)} ${_where(books, f.bankAccountId)}';

/// The date, the activity unless [withActivity] is false, and the categories of [f].
List<String> _whenAndWhat(
  SectionBooks books,
  EntryFields f, {
  required bool withActivity,
}) => withActivity
    ? [
        '${frDate(f.date)} · ${books.activities.firstWhere((a) => a.id == f.activityId).name}',
        _categoriesText(books, f.categories),
      ]
    : ['${frDate(f.date)} · ${_categoriesText(books, f.categories)}'];

/// An expense or an income of [books]: its date, its activity unless [withActivity] is false, its
/// categories and how it was paid.
class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.books,
    required this.entry,
    required this.withActivity,
    required this.onTap,
  });

  final SectionBooks books;
  final Entry entry;
  final bool withActivity;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final f = entry.fields;
    final expense = entry.kind == CategoryKind.expense;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        expense ? Icons.remove_circle_outline : Icons.add_circle_outline,
      ),
      title: Text(f.description),
      subtitle: Text(
        [
          ..._whenAndWhat(books, f, withActivity: withActivity),
          if (entry.counterpartyName case final counterparty?)
            '${expense ? 'Avancée' : 'Due'} par $counterparty · ${_repayment(books, f)}'
          else
            '${expense ? 'Payée' : 'Reçue'} ${_where(books, f.bankAccountId)}',
        ].join('\n'),
      ),
      isThreeLine: true,
      trailing: Text(
        expense ? euros(-f.amount) : '+${euros(f.amount)}',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      onTap: onTap,
    );
  }
}
